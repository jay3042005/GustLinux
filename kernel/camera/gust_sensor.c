// SPDX-License-Identifier: GPL-2.0-only
/*
 * The three cameras of the POCO C65: S5KJNS (main), OV8856 (front), SC202CS (macro).
 * Register lists come from the stock kernel source (gust_sensor_tables.h, made by
 * mk-tables.py).
 */
#include <linux/clk.h>
#include <linux/delay.h>
#include <linux/gpio/consumer.h>
#include <linux/i2c.h>
#include <linux/math64.h>
#include <linux/module.h>
#include <linux/of.h>
#include <linux/pm_runtime.h>
#include <linux/regulator/consumer.h>
#include <media/v4l2-ctrls.h>
#include <media/v4l2-device.h>
#include <media/v4l2-fwnode.h>
#include <media/v4l2-subdev.h>

struct reg { u16 a, v; };
#define DELAY	0xffff	/* a = DELAY: wait v ms */
#include "gust_sensor_tables.h"

struct mode {
	u32 width, height;
	struct v4l2_rect crop;	/* part of the pixel array */
	u32 hts, vts;		/* line and frame length */
	u32 rate;		/* pixels/s that go with hts */
	u8 link;		/* index in link_freqs */
	const struct reg *regs;
	u32 nregs;
};

struct sensor;
struct model {
	const char *name;
	u16 id_reg, id;
	bool wide;		/* 16-bit values */
	bool lens;		/* has a focus motor */
	u8 lanes;
	u32 code, awidth, aheight;
	const s64 *link_freqs;
	u8 nlinks;
	const struct mode *modes;
	u8 nmodes;
	const struct reg *init;
	u32 ninit;
	u32 margin, exp_min, vts_max, gain_min, gain_max;
	int (*set_vts)(struct sensor *s, u32 v);
	int (*set_exp)(struct sensor *s, u32 v);
	int (*set_gain)(struct sensor *s, u32 v);
};

struct sensor {
	struct i2c_client *c;
	const struct model *m;
	const struct mode *mode;
	struct v4l2_subdev sd;
	struct media_pad pad;
	struct v4l2_ctrl_handler h;
	struct v4l2_ctrl *link, *rate, *hblank, *vblank, *exp, *focus;
	struct clk *clk;
	struct gpio_desc *rst, *core;
	struct regulator_bulk_data v[4];
	int nv;
};

static inline struct sensor *to_s(struct v4l2_subdev *sd) { return container_of(sd, struct sensor, sd); }

static int wr(struct sensor *s, u16 a, u16 v, int n)
{
	u8 b[4] = { a >> 8, a, n == 2 ? v >> 8 : v, v };
	int ret = i2c_master_send(s->c, b, 2 + n);

	return ret == 2 + n ? 0 : ret < 0 ? ret : -EIO;
}
static int wr8(struct sensor *s, u16 a, u8 v) { return wr(s, a, v, 1); }
static int wr16(struct sensor *s, u16 a, u16 v) { return wr(s, a, v, 2); }

static int rd16(struct sensor *s, u16 a)
{
	u8 r[2] = { a >> 8, a }, b[2];
	struct i2c_msg m[] = {
		{ .addr = s->c->addr, .len = 2, .buf = r },
		{ .addr = s->c->addr, .flags = I2C_M_RD, .len = 2, .buf = b },
	};
	int ret = i2c_transfer(s->c->adapter, m, 2);

	return ret == 2 ? b[0] << 8 | b[1] : ret < 0 ? ret : -EIO;
}

static int wrs(struct sensor *s, const struct reg *r, u32 n)
{
	int ret = 0;

	for (; n-- && !ret; r++)
		if (r->a == DELAY)
			fsleep(r->v * 1000);
		else
			ret = wr(s, r->a, r->v, s->m->wide ? 2 : 1);
	return ret;
}

/* GT9764 focus motor of the main camera, on the same supplies. 0 = far, 1023 = near. */
#define LENS_REST	400	/* below this it does not hit the stop when the power goes */

static int lens_wr(struct sensor *s, u8 a, u8 v)
{
	u8 b[2] = { a, v };
	struct i2c_msg m = { .addr = 0x0c, .len = 2, .buf = b };
	int ret = i2c_transfer(s->c->adapter, &m, 1);

	return ret == 1 ? 0 : ret < 0 ? ret : -EIO;
}
static int lens_go(struct sensor *s, u16 pos) { return lens_wr(s, 0x03, pos >> 8) ?: lens_wr(s, 0x04, pos); }
static int lens_on(struct sensor *s)
{
	return lens_wr(s, 0x02, 0) ?: lens_wr(s, 0x02, 2) ?: lens_wr(s, 0x06, 0x40) ?: lens_wr(s, 0x07, 0x78);
}

/* S5KJNS */
static int s5k_vts(struct sensor *s, u32 v) { return wr16(s, 0x0340, v); }
static int s5k_exp(struct sensor *s, u32 v) { return wr16(s, 0x0202, v); }
static int s5k_gain(struct sensor *s, u32 v) { return wr16(s, 0x0204, v); }	/* 32 = 1x */

/* OV8856 */
static int ov_vts(struct sensor *s, u32 v) { return wr8(s, 0x380e, v >> 8) ?: wr8(s, 0x380f, v); }
static int ov_exp(struct sensor *s, u32 v)
{
	return wr8(s, 0x3500, v >> 12 & 0xf) ?: wr8(s, 0x3501, v >> 4) ?: wr8(s, 0x3502, v << 4);
}
static int ov_gain(struct sensor *s, u32 v) { return wr8(s, 0x3508, v >> 8) ?: wr8(s, 0x3509, v); }	/* 128 = 1x */

/* SC202CS */
static int sc_vts(struct sensor *s, u32 v) { return wr8(s, 0x320e, v >> 8) ?: wr8(s, 0x320f, v); }
static int sc_exp(struct sensor *s, u32 v)
{
	return wr8(s, 0x3e00, v >> 12 & 0xf) ?: wr8(s, 0x3e01, v >> 4) ?: wr8(s, 0x3e02, v << 4);
}
static int sc_gain(struct sensor *s, u32 v)	/* 128 = 1x: coarse steps of 2, rest fine */
{
	int n = fls(v >> 7) - 1;

	return wr8(s, 0x3e09, BIT(n) - 1) ?: wr8(s, 0x3e07, v >> n);
}

#define R(t) .regs = t, .nregs = ARRAY_SIZE(t)
static const s64 s5k_links[] = { 684000000, 630000000 };
static const struct mode s5k_modes[] = {
	{ 4080, 3072, { 0, 0, 4080, 3072 }, 5888, 3168, 560000000, 0, R(s5k_full) },
	/* own mode; with lines as short as in the next one the sensor reads faster than it can send: blocks of garbage */
	{ 2040, 1536, { 0, 0, 4080, 3072 }, 5888, 3396, 600000000, 1, R(s5k_half) },
	/* stock runs this one at 60 frames/s; at 30 it can expose twice as long */
	{ 1920, 1080, { 120, 456, 3840, 2160 }, 3024, 6613, 600000000, 1, R(s5k_1080) },
};
static const s64 ov_links[] = { 360000000 };
static const struct mode ov_modes[] = {
	{ 3264, 2448, { 0, 0, 3264, 2448 }, 3864, 2482, 288000000, 0, R(ov_full) },
	{ 1632, 1224, { 0, 0, 3264, 2448 }, 3864, 2482, 288000000, 0, R(ov_half) },
};
static const s64 sc_links[] = { 360000000 };
static const struct mode sc_modes[] = {
	{ 1600, 1200, { 0, 0, 1600, 1200 }, 1920, 1250, 72000000, 0, NULL, 0 },
};

#define T(l, md, in) .link_freqs = l, .nlinks = ARRAY_SIZE(l), .modes = md, .nmodes = ARRAY_SIZE(md), .init = in, .ninit = ARRAY_SIZE(in)
static const struct model s5kjns = {
	.name = "s5kjns", .id_reg = 0x0000, .id = 0x38ee, .wide = true, .lens = true, .lanes = 4, .code = MEDIA_BUS_FMT_SGBRG10_1X10,
	.awidth = 4080, .aheight = 3072, T(s5k_links, s5k_modes, s5k_init), .margin = 5, .exp_min = 5, .vts_max = 0xffff,
	.gain_min = 32, .gain_max = 2048, .set_vts = s5k_vts, .set_exp = s5k_exp, .set_gain = s5k_gain,
};
static const struct model ov8856 = {
	.name = "ov8856", .id_reg = 0x300b, .id = 0x885a, .lanes = 4, .code = MEDIA_BUS_FMT_SBGGR10_1X10,
	.awidth = 3264, .aheight = 2448, T(ov_links, ov_modes, ov_init), .margin = 6, .exp_min = 6, .vts_max = 0x90f7,
	.gain_min = 128, .gain_max = 1920, .set_vts = ov_vts, .set_exp = ov_exp, .set_gain = ov_gain,
};
static const struct model sc202cs = {
	.name = "sc202cs", .id_reg = 0x3107, .id = 0xeb52, .lanes = 1, .code = MEDIA_BUS_FMT_SBGGR10_1X10,
	.awidth = 1600, .aheight = 1200, T(sc_links, sc_modes, sc_init), .margin = 6, .exp_min = 2, .vts_max = 0xffff,
	.gain_min = 128, .gain_max = 2047, .set_vts = sc_vts, .set_exp = sc_exp, .set_gain = sc_gain,
};

static int power_on(struct device *dev)
{
	struct sensor *s = to_s(dev_get_drvdata(dev));
	int ret = regulator_bulk_enable(s->nv, s->v);

	if (ret)
		return ret;
	gpiod_set_value_cansleep(s->core, 1);
	fsleep(3000);
	ret = clk_prepare_enable(s->clk);
	if (ret) {
		gpiod_set_value_cansleep(s->core, 0);
		regulator_bulk_disable(s->nv, s->v);
		return ret;
	}
	fsleep(2000);
	gpiod_set_value_cansleep(s->rst, 1);
	fsleep(12000);
	return 0;
}

static int power_off(struct device *dev)
{
	struct sensor *s = to_s(dev_get_drvdata(dev));

	gpiod_set_value_cansleep(s->rst, 0);
	clk_disable_unprepare(s->clk);
	gpiod_set_value_cansleep(s->core, 0);
	regulator_bulk_disable(s->nv, s->v);
	return 0;
}
static DEFINE_RUNTIME_DEV_PM_OPS(pm, power_off, power_on, NULL);

static int s_ctrl(struct v4l2_ctrl *ctrl)
{
	struct sensor *s = container_of(ctrl->handler, struct sensor, h);
	int ret = 0;

	if (ctrl->id == V4L2_CID_VBLANK) {
		s64 max = s->mode->height + ctrl->val - s->m->margin;

		ret = __v4l2_ctrl_modify_range(s->exp, s->m->exp_min, max, 1, min(max, s->exp->default_value));
		if (ret)
			return ret;
	}
	if (!pm_runtime_get_if_in_use(&s->c->dev))
		return 0;
	switch (ctrl->id) {
	case V4L2_CID_VBLANK: ret = s->m->set_vts(s, s->mode->height + ctrl->val); break;
	case V4L2_CID_EXPOSURE: ret = s->m->set_exp(s, ctrl->val); break;
	case V4L2_CID_ANALOGUE_GAIN: ret = s->m->set_gain(s, ctrl->val); break;
	case V4L2_CID_FOCUS_ABSOLUTE: ret = lens_go(s, ctrl->val); break;
	}
	pm_runtime_put(&s->c->dev);
	return ret;
}
static const struct v4l2_ctrl_ops ctrl_ops = { .s_ctrl = s_ctrl };

static int enable(struct v4l2_subdev *sd, struct v4l2_subdev_state *st, u32 pad, u64 mask)
{
	struct sensor *s = to_s(sd);
	int ret = pm_runtime_resume_and_get(&s->c->dev);

	if (ret)
		return ret;
	ret = wrs(s, s->m->init, s->m->ninit);
	if (!ret)
		ret = wrs(s, s->mode->regs, s->mode->nregs);
	if (!ret && s->m == &s5kjns)
		ret = wr8(s, 0x0101, 3);	/* the stock image is turned by 180 degrees */
	if (!ret && s->focus && lens_on(s))
		dev_warn(&s->c->dev, "focus motor does not answer\n");
	if (!ret)
		ret = __v4l2_ctrl_handler_setup(&s->h);
	if (!ret)
		ret = wr8(s, 0x0100, 1);
	if (ret) {
		dev_err(&s->c->dev, "start: %d\n", ret);
		pm_runtime_put(&s->c->dev);
	}
	return ret;
}

static int disable(struct v4l2_subdev *sd, struct v4l2_subdev_state *st, u32 pad, u64 mask)
{
	struct sensor *s = to_s(sd);
	int ret = wr8(s, 0x0100, 0);

	if (s->focus && s->focus->val > LENS_REST) {
		__v4l2_ctrl_s_ctrl(s->focus, LENS_REST);
		msleep(20);
	}
	pm_runtime_put(&s->c->dev);
	return ret;
}

static void fill(struct sensor *s, const struct mode *m, struct v4l2_mbus_framefmt *f)
{
	f->width = m->width;
	f->height = m->height;
	f->code = s->m->code;
	f->field = V4L2_FIELD_NONE;
	f->colorspace = V4L2_COLORSPACE_RAW;
	f->ycbcr_enc = V4L2_YCBCR_ENC_601;
	f->quantization = V4L2_QUANTIZATION_FULL_RANGE;
	f->xfer_func = V4L2_XFER_FUNC_NONE;
}

static int set_fmt(struct v4l2_subdev *sd, const struct v4l2_subdev_client_info *ci, struct v4l2_subdev_state *st, struct v4l2_subdev_format *f)
{
	struct sensor *s = to_s(sd);
	const struct mode *m;

	if (f->which == V4L2_SUBDEV_FORMAT_ACTIVE && v4l2_subdev_is_streaming(sd))
		return -EBUSY;
	m = v4l2_find_nearest_size(s->m->modes, s->m->nmodes, width, height, f->format.width, f->format.height);
	fill(s, m, &f->format);
	*v4l2_subdev_state_get_format(st, 0) = f->format;
	*v4l2_subdev_state_get_crop(st, 0) = m->crop;
	if (f->which == V4L2_SUBDEV_FORMAT_ACTIVE && s->mode != m) {
		/* The same time in lines of the new mode, so that a photo starts as bright as its preview. */
		u64 exp = div64_u64((u64)s->exp->val * s->mode->hts * (m->rate / 1000), (u64)m->hts * (s->mode->rate / 1000));

		s->mode = m;
		__v4l2_ctrl_s_ctrl(s->link, m->link);
		__v4l2_ctrl_modify_range(s->rate, m->rate, m->rate, 1, m->rate);
		__v4l2_ctrl_modify_range(s->hblank, m->hts - m->width, m->hts - m->width, 1, m->hts - m->width);
		__v4l2_ctrl_modify_range(s->vblank, m->vts - m->height, s->m->vts_max - m->height, 1, m->vts - m->height);
		__v4l2_ctrl_s_ctrl(s->vblank, m->vts - m->height);
		__v4l2_ctrl_s_ctrl(s->exp, clamp_t(u64, exp, s->exp->minimum, s->exp->maximum));
	}
	return 0;
}

static int enum_code(struct v4l2_subdev *sd, struct v4l2_subdev_state *st, struct v4l2_subdev_mbus_code_enum *c)
{
	if (c->index)
		return -EINVAL;
	c->code = to_s(sd)->m->code;
	return 0;
}

static int enum_size(struct v4l2_subdev *sd, struct v4l2_subdev_state *st, struct v4l2_subdev_frame_size_enum *f)
{
	const struct model *m = to_s(sd)->m;

	if (f->index >= m->nmodes || f->code != m->code)
		return -EINVAL;
	f->min_width = f->max_width = m->modes[f->index].width;
	f->min_height = f->max_height = m->modes[f->index].height;
	return 0;
}

static int get_sel(struct v4l2_subdev *sd, const struct v4l2_subdev_client_info *ci, struct v4l2_subdev_state *st, struct v4l2_subdev_selection *sel)
{
	const struct model *m = to_s(sd)->m;

	switch (sel->target) {
	case V4L2_SEL_TGT_CROP:
		sel->r = *v4l2_subdev_state_get_crop(st, 0);
		return 0;
	case V4L2_SEL_TGT_NATIVE_SIZE:
	case V4L2_SEL_TGT_CROP_BOUNDS:
	case V4L2_SEL_TGT_CROP_DEFAULT:
		sel->r = (struct v4l2_rect){ 0, 0, m->awidth, m->aheight };
		return 0;
	}
	return -EINVAL;
}

static int init_state(struct v4l2_subdev *sd, struct v4l2_subdev_state *st)
{
	struct sensor *s = to_s(sd);

	fill(s, &s->m->modes[0], v4l2_subdev_state_get_format(st, 0));
	*v4l2_subdev_state_get_crop(st, 0) = s->m->modes[0].crop;
	return 0;
}

static const struct v4l2_subdev_video_ops video_ops = { .s_stream = v4l2_subdev_s_stream_helper };
static const struct v4l2_subdev_pad_ops pad_ops = {
	.enum_mbus_code = enum_code, .enum_frame_size = enum_size, .get_fmt = v4l2_subdev_get_fmt, .set_fmt = set_fmt,
	.get_selection = get_sel, .enable_streams = enable, .disable_streams = disable,
};
static const struct v4l2_subdev_ops sd_ops = { .video = &video_ops, .pad = &pad_ops };
static const struct v4l2_subdev_internal_ops int_ops = { .init_state = init_state };
static const struct media_entity_operations ent_ops = { .link_validate = v4l2_subdev_link_validate };

static int controls(struct sensor *s)
{
	const struct mode *m = s->mode;
	struct v4l2_fwnode_device_properties props;
	struct v4l2_ctrl_handler *h = &s->h;
	u32 hb = m->hts - m->width, vb = m->vts - m->height;
	int ret;

	v4l2_ctrl_handler_init(h, 10);
	s->link = v4l2_ctrl_new_int_menu(h, &ctrl_ops, V4L2_CID_LINK_FREQ, s->m->nlinks - 1, 0, s->m->link_freqs);
	s->rate = v4l2_ctrl_new_std(h, &ctrl_ops, V4L2_CID_PIXEL_RATE, m->rate, m->rate, 1, m->rate);
	s->hblank = v4l2_ctrl_new_std(h, &ctrl_ops, V4L2_CID_HBLANK, hb, hb, 1, hb);
	s->exp = v4l2_ctrl_new_std(h, &ctrl_ops, V4L2_CID_EXPOSURE, s->m->exp_min, m->vts - s->m->margin, 1, m->vts - s->m->margin);
	s->vblank = v4l2_ctrl_new_std(h, &ctrl_ops, V4L2_CID_VBLANK, vb, s->m->vts_max - m->height, 1, vb);
	v4l2_ctrl_new_std(h, &ctrl_ops, V4L2_CID_ANALOGUE_GAIN, s->m->gain_min, s->m->gain_max, 1, s->m->gain_min);
	if (s->m->lens)
		s->focus = v4l2_ctrl_new_std(h, &ctrl_ops, V4L2_CID_FOCUS_ABSOLUTE, 0, 1023, 1, 300);
	ret = v4l2_fwnode_device_parse(&s->c->dev, &props);
	if (!ret)
		ret = v4l2_ctrl_new_fwnode_properties(h, &ctrl_ops, &props);
	if (!ret)
		ret = h->error;
	if (ret) {
		v4l2_ctrl_handler_free(h);
		return ret;
	}
	s->link->flags |= V4L2_CTRL_FLAG_READ_ONLY;
	s->hblank->flags |= V4L2_CTRL_FLAG_READ_ONLY;
	s->sd.ctrl_handler = h;
	return 0;
}

static int probe(struct i2c_client *c)
{
	static const char * const names[] = { "dovdd", "avdd", "dvdd", "afvdd" };
	struct device *dev = &c->dev;
	struct sensor *s = devm_kzalloc(dev, sizeof(*s), GFP_KERNEL);
	int i, ret;

	if (!s)
		return -ENOMEM;
	s->c = c;
	s->m = i2c_get_match_data(c);
	s->mode = s->m->modes;
	s->rst = devm_gpiod_get(dev, "reset", GPIOD_OUT_LOW);
	s->core = devm_gpiod_get_optional(dev, "core", GPIOD_OUT_LOW);
	s->clk = devm_clk_get(dev, NULL);
	if (IS_ERR(s->rst) || IS_ERR(s->core) || IS_ERR(s->clk))
		return dev_err_probe(dev, PTR_ERR(IS_ERR(s->rst) ? (void *)s->rst : IS_ERR(s->core) ? (void *)s->core : (void *)s->clk), "pins\n");
	for (i = 0; i < ARRAY_SIZE(names); i++) {
		char prop[16];

		snprintf(prop, sizeof(prop), "%s-supply", names[i]);
		if (of_property_present(dev->of_node, prop))
			s->v[s->nv++].supply = names[i];
	}
	ret = devm_regulator_bulk_get(dev, s->nv, s->v);
	if (ret)
		return dev_err_probe(dev, ret, "supplies\n");
	for (i = 0; i < s->nv; i++)
		if (!strcmp(s->v[i].supply, "dvdd") && (ret = regulator_set_voltage(s->v[i].consumer, 1100000, 1100000)))
			return dev_err_probe(dev, ret, "dvdd\n");

	v4l2_i2c_subdev_init(&s->sd, c, &sd_ops);
	v4l2_i2c_subdev_set_name(&s->sd, c, s->m->name, NULL);
	s->sd.internal_ops = &int_ops;
	ret = power_on(dev);
	if (ret)
		return ret;
	ret = rd16(s, s->m->id_reg);
	if (ret != s->m->id) {
		dev_err(dev, "%s: ID %x\n", s->m->name, ret);
		ret = ret < 0 ? ret : -ENODEV;
		goto off;
	}
	ret = controls(s);
	if (ret)
		goto off;
	s->sd.state_lock = s->h.lock;
	s->sd.flags |= V4L2_SUBDEV_FL_HAS_DEVNODE;
	s->sd.entity.ops = &ent_ops;
	s->sd.entity.function = MEDIA_ENT_F_CAM_SENSOR;
	s->pad.flags = MEDIA_PAD_FL_SOURCE;
	ret = media_entity_pads_init(&s->sd.entity, 1, &s->pad);
	if (ret)
		goto ctrl;
	ret = v4l2_subdev_init_finalize(&s->sd);
	if (ret)
		goto ent;
	pm_runtime_set_active(dev);
	pm_runtime_enable(dev);
	ret = v4l2_async_register_subdev_sensor(&s->sd);
	if (ret)
		goto pm;
	pm_runtime_idle(dev);
	return 0;
pm:
	pm_runtime_disable(dev);
	pm_runtime_set_suspended(dev);
	v4l2_subdev_cleanup(&s->sd);
ent:
	media_entity_cleanup(&s->sd.entity);
ctrl:
	v4l2_ctrl_handler_free(&s->h);
off:
	power_off(dev);
	return ret;
}

static void remove(struct i2c_client *c)
{
	struct sensor *s = to_s(i2c_get_clientdata(c));

	v4l2_async_unregister_subdev(&s->sd);
	v4l2_subdev_cleanup(&s->sd);
	media_entity_cleanup(&s->sd.entity);
	v4l2_ctrl_handler_free(&s->h);
	pm_runtime_disable(&c->dev);
	if (!pm_runtime_status_suspended(&c->dev))
		power_off(&c->dev);
	pm_runtime_set_suspended(&c->dev);
}

static const struct of_device_id ids[] = {
	{ .compatible = "gust,s5kjns", .data = &s5kjns },
	{ .compatible = "gust,ov8856", .data = &ov8856 },
	{ .compatible = "gust,sc202cs", .data = &sc202cs },
	{}
};
MODULE_DEVICE_TABLE(of, ids);
static struct i2c_driver drv = {
	.probe = probe, .remove = remove,
	.driver = { .name = "gust_sensor", .of_match_table = ids, .pm = pm_ptr(&pm) },
};
module_i2c_driver(drv);
MODULE_DESCRIPTION("Cameras of the POCO C65");
MODULE_LICENSE("GPL");
