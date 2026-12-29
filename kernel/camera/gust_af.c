// SPDX-License-Identifier: GPL-2.0-only
/*
 * Autofocus for the main camera of the POCO C65. libcamera has none for raw cameras, so it
 * lives here and works for every app: measure how much detail the middle of each 8-bit frame
 * has, move the lens with the sensor's V4L2_CID_FOCUS_ABSOLUTE, rough search, fine search, hold,
 * search again when the scene has changed.
 */
#include <linux/math64.h>
#include <linux/module.h>
#include <linux/slab.h>
#include <media/v4l2-ctrls.h>
#include "mtk_camsv.h"

static bool af = true;
module_param(af, bool, 0644);
static bool af_log;
module_param(af_log, bool, 0644);
/* Search range. The calibration chip of this phone (i2c 0x51, 0x2b) says 479 for 10 m and 694 for 10 cm. */
static int af_far = 400, af_near = 780;
module_param(af_far, int, 0644);
module_param(af_near, int, 0644);
/* Where to look, in thousandths of the sensor's picture, and an order to search now (tap to focus). */
static int af_x = 500, af_y = 500;
module_param(af_x, int, 0644);
module_param(af_y, int, 0644);
static bool af_again;
module_param(af_again, bool, 0644);

/* A photo follows its preview in another mode: it starts with the last focus that was found. */
#define KEEP	(8 * HZ)
#define GUESS	(af_far + (af_near - af_far) / (STEPS - 1) * 3)	/* far away */
static int kept_pos;
static unsigned long kept_at;

#define STEPS	12
#define ROWS	96
#define NOISE	10	/* a difference of two pixel pairs below this is noise */

enum { WAIT, ROUGH, FINE, HOLD };

static int measure(struct gust_af *a, const u8 *p, u32 bpl, u32 w, u32 h, u32 *luma)
{
	u32 n = min(w / 3, (u32)sizeof(a->row)) & ~7, dy = h / 3 / ROWS;
	u32 x0 = clamp((int)(w * clamp(af_x, 0, 1000) / 1000 - n / 2), 0, (int)(w - n)) & ~1;
	u32 y0 = clamp((int)(h * clamp(af_y, 0, 1000) / 1000 - h / 6), 0, (int)(h - h / 3)) & ~1;
	u64 sum = 0, e = 0;
	u32 x, y, l;

	for (y = 0; y < ROWS; y++) {
		memcpy(a->row, p + (y0 + y * dy) * bpl + x0, n);	/* the buffer is not cached */
		for (x = 0; x + 6 < n; x++) {
			int s = a->row[x] + a->row[x + 2], d = abs(s - a->row[x + 4] - a->row[x + 6]) - NOISE;

			sum += s;
			if (d > 0)
				e += d * d;
		}
	}
	l = div_u64(sum * 8, ROWS * (n - 6));	/* 16 per grey level */
	*luma = max(l, 272U) - 256;		/* black is 16 */
	/* detail against brightness, so that exposure changes do not count */
	return min_t(u64, div64_u64(e * 256 * 1000, (u64)ROWS * (n - 6) * *luma * *luma / 256), INT_MAX);
}

static bool near_to(int a, int b, int percent)
{
	return abs(a - b) * 100LL <= (s64)max(max(a, b), 20) * percent;
}

static void go(struct gust_af *a, int pos)
{
	a->pos = clamp(pos, af_far, af_near);
	a->skip = 2;	/* the frame being exposed now and the one with the moving lens */
	v4l2_ctrl_s_ctrl(a->lens, a->pos);
}

static void search(struct gust_af *a, int state, int from, int step, int left)
{
	a->state = state;
	a->step = step;
	a->left = left;
	a->best = -1;
	a->min = INT_MAX;
	go(a, from);
}

static void af_work(struct work_struct *w)
{
	struct gust_af *a = container_of(w, struct gust_af, work);
	const u8 *p = vb2_plane_vaddr(a->vb, 0);
	int s, rough = (af_near - af_far) / (STEPS - 1);
	bool calm;
	u32 l;

	if (!p || !af)
		return;
	if (af_again) {
		af_again = false;
		a->state = WAIT;
		a->wait = 45;
		a->n = 0;
	}
	if (a->skip) {
		a->skip--;
		return;
	}
	s = measure(a, p, a->bpl, a->w, a->h, &l);
	calm = near_to(s, a->last, 12) && near_to(l, a->last_luma, 6);
	a->last = s;
	a->last_luma = l;
	a->n = calm ? a->n + 1 : 0;

	switch (a->state) {
	case WAIT:	/* until the exposure has settled and the phone is still */
		if (a->n >= 4 || ++a->wait > 45)
			search(a, ROUGH, af_far, rough, STEPS);
		return;
	case ROUGH:
	case FINE:
		if (af_log)
			pr_info("gust_af: %s %4d detail %6d luma %d\n", a->state == ROUGH ? "rough" : " fine", a->pos, s, l / 16);
		a->min = min(a->min, s);
		if (s > a->best) {
			a->best = s;
			a->best_pos = a->pos;
			a->down = 0;
		} else if (s < a->best / 10 * 7) {
			a->down++;
		}
		if (--a->left && a->down < 3) {
			go(a, a->pos + a->step);
			return;
		}
		if (a->state == ROUGH) {
			if (l < 64 || a->best < a->min / 10 * 11 + 10)	/* dark or blank: far away is the best guess */
				a->best_pos = GUESS;
			else {
				search(a, FINE, a->best_pos - rough * 2 / 3, rough / 3, 5);
				return;
			}
		}
		if (af_log)
			pr_info("gust_af: focus at %d, detail %d\n", a->best_pos, a->best);
		go(a, a->best_pos);
		a->found = a->pos;
		a->state = HOLD;
		a->ref = 0;
		a->off = 0;
		return;
	case HOLD:
		if (!a->ref) {
			a->ref = max(s, 1);
			a->ref_luma = l;
		} else if (near_to(s, a->ref, 35) && near_to(l, a->ref_luma, 35)) {
			a->off = 0;
		} else if (++a->off > 12) {	/* the scene is another one */
			a->state = WAIT;
			a->wait = 0;
			a->n = 0;
		}
		return;
	}
}

/* called in the interrupt of each finished frame; the buffer comes round again only some frames later */
void gust_af_frame(struct mtk_cam_dev *cam, struct vb2_buffer *vb)
{
	struct gust_af *a = cam->af;

	if (!a || work_busy(&a->work))
		return;
	a->vb = vb;
	queue_work(system_highpri_wq, &a->work);
}

void gust_af_start(struct mtk_cam_dev *cam, u32 w, u32 h, u32 bpl, bool raw8)
{
	struct media_entity *isp = cam->seninf->entity;
	struct v4l2_ctrl *lens = NULL;
	struct gust_af *a;
	int i;

	for (i = 0; i < isp->num_pads && !lens; i++) {
		struct media_pad *pad = isp->pads[i].flags & MEDIA_PAD_FL_SINK ? media_pad_remote_pad_first(&isp->pads[i]) : NULL;

		if (pad && is_media_entity_v4l2_subdev(pad->entity))
			lens = v4l2_ctrl_find(media_entity_to_v4l2_subdev(pad->entity)->ctrl_handler, V4L2_CID_FOCUS_ABSOLUTE);
	}
	if (!lens || !raw8)
		return;
	a = kzalloc(sizeof(*a), GFP_KERNEL);
	if (!a)
		return;
	INIT_WORK(&a->work, af_work);
	a->lens = lens;
	a->w = w;
	a->h = h;
	a->bpl = bpl;
	if (kept_pos && time_before(jiffies, kept_at + KEEP)) {
		a->state = HOLD;
		a->found = kept_pos;
	}
	go(a, a->found ?: GUESS);
	a->skip = 5;
	cam->af = a;
}

void gust_af_stop(struct mtk_cam_dev *cam)
{
	struct gust_af *a = cam->af;

	if (!a)
		return;
	WRITE_ONCE(cam->af, NULL);
	synchronize_irq(cam->irq);
	cancel_work_sync(&a->work);
	kept_pos = a->found;
	kept_at = jiffies;
	kfree(a);
}
