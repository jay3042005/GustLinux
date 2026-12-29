// SPDX-License-Identifier: GPL-2.0-only
/*
 * Modem of the POCO C65 (MT6768, LR12A "gen 6293").
 *
 * The bootloader has already checked the stock modem image and put it in memory. This driver
 * powers the modem, does the two handshakes and carries packets through the doorbell unit
 * (CCIF) and the ring buffers in shared memory. Everything above packets (files, remote
 * calls, AT commands) is done by the phone-modem daemon through /dev/gust-modem, see
 * cldma.c for internet traffic:
 * one read or write is one packet, 16 byte header included.
 *
 * Registers and order follow Xiaomi's 4.19 kernel (drivers/misc/mediatek/eccci).
 */
#include <linux/clk.h>
#include <linux/debugfs.h>
#include <linux/delay.h>
#include <linux/interrupt.h>
#include <linux/io.h>
#include <linux/iopoll.h>
#include <linux/miscdevice.h>
#include <linux/module.h>
#include <linux/platform_device.h>
#include <linux/poll.h>
#include <linux/random.h>
#include <linux/regulator/consumer.h>
#include <linux/skbuff.h>
#include <linux/timekeeping.h>
#include <linux/uaccess.h>
#include <linux/vmalloc.h>
#include "cldma.h"

/* memory given to the modem by the bootloader (checked against its tags on this phone) */
#define NC_PHYS		0x78000000UL
#define NC_SIZE		0x900000
#define NC_VIEW		0x40000000	/* the same memory as the modem sees it */
#define C_PHYS		0x76000000UL
#define C_SIZE		0x1600000
#define C_VIEW		0x46000000
#define IMG_PHYS	0xa2000000	/* the modem's program, loaded by the bootloader */
#define IMG_SIZE	0x01886900
#define VMODEM_UV	750000		/* what the bootloader leaves; the modem changes it while it runs */

#define SM_MDSS		(2 * SZ_1K)
#define SM_MDSS_SIZE	(10 * SZ_1K)
#define SM_RUNTIME	(58 * SZ_1K)
#define SM_DBM		(64 * SZ_1K - 176)
#define SM_SCP		(64 * SZ_1K)
#define SM_CCB_CTRL	(96 * SZ_1K)
#define SM_NETD		(100 * SZ_1K)
#define SM_USB		(104 * SZ_1K)
#define SM_AUDIO	(108 * SZ_1K)
#define SM_RING		(160 * SZ_1K)
#define SM_RING_EXP	(881 * SZ_1K)
#define CCB_DATA_SIZE	0x178000

/* doorbell unit */
#define CCIF_BUSY	0x04
#define CCIF_TCHNUM	0x0c
#define CCIF_RCHNUM	0x10
#define CCIF_ACK	0x14
#define CCIF_SRAM	0x100
#define CCIF_SRAM_SIZE	512
#define DB_SRAM		15
#define DB_EXCEPTION	16	/* from the modem */
#define DB_INIT_DONE	17
#define DB_CLEARQ_DONE	18
#define DB_ALLQ_RESET	19
#define DB_SEQ_ERROR	21
#define DB_WATCHDOG	31	/* not a bell: its watchdog interrupt */
#define DB_EXC_ACK	16	/* to the modem */
#define DB_CLEARQ_ACK	17
#define DB_FORCE_CRASH	18

#define HS_ID		0x5555ffff
#define NQ		8
#define RING_CTL	40
#define PKT_HEAD	0xaabbaabb
#define PKT_TAIL	0xccddeeff
#define MAX_PKT		SZ_16K
#define MAX_RXQ		1024

struct ccci_header {
	u32 data[2];
	u16 channel;
	u16 seq;	/* bit 15: check the number */
	u32 reserved;
};

struct ring_ctl {
	u32 read, write, length;
};

struct ring {
	struct ring_ctl *rx, *tx;
	u8 *rxb, *txb;
	struct mutex lock;
};

enum { ST_OFF, ST_HS1, ST_HS2, ST_READY, ST_EXCEPTION, ST_FAILED };
static const char * const state_names[] = { "off", "waiting-hs1", "waiting-hs2", "ready", "exception", "failed" };

struct modem {
	struct device *dev;
	void __iomem *ap, *md, *infra, *spm, *top, *apmixed;
	void __iomem *pll, *clksw, *rgu, *boot;
	void *nc;
	struct clk_bulk_data *clks;
	int nclks;
	struct regulator *supply;
	struct cldma *data;
	int irq[3];
	struct workqueue_struct *wq;
	struct work_struct work, volt;
	unsigned long bells;
	spinlock_t lock;		/* bells and tx sequence numbers */
	struct ring q[2][NQ];
	struct ring *cur;
	u16 seq[256];
	struct sk_buff_head rxq;
	wait_queue_head_t wait;
	struct mutex power;
	int state;
	bool multi_mpu;
	struct miscdevice misc;
	struct dentry *dbg;
	struct debugfs_blob_wrapper blob;
};

/* ---------------------------------------------------------------- shared memory rings */

static const u32 rx_size[2][NQ] = {
	{ 80, 80, 40, 80, 20, 20, 64, 0 }, { 12, 32, 8, 0, 0, 0, 8, 0 } };
static const u32 tx_size[2][NQ] = {
	{ 128, 40, 8, 40, 20, 20, 64, 0 }, { 12, 32, 8, 0, 0, 0, 8, 0 } };

static u32 rings_init(struct modem *m, int set, u32 off)
{
	u8 *start = m->nc + off, *p = start;
	int i;

	for (i = 0; i < NQ; i++) {
		struct ring *r = &m->q[set][i];
		u32 rx = rx_size[set][i] * SZ_1K, tx = tx_size[set][i] * SZ_1K, *w = (u32 *)p;

		w[0] = w[1] = 0xee0000ee;
		r->rx = (struct ring_ctl *)(p + 8);
		r->tx = r->rx + 1;
		r->rxb = p + 8 + 2 * sizeof(struct ring_ctl);
		r->txb = r->rxb + rx;
		*r->rx = (struct ring_ctl){ 0, 0, rx };
		*r->tx = (struct ring_ctl){ 0, 0, tx };
		w = (u32 *)(r->txb + tx);
		w[0] = w[1] = 0xff0000ff;
		p += RING_CTL + rx + tx;
	}
	return p - start;
}

static void ring_get(const u8 *buf, u32 len, u32 pos, void *out, u32 n)
{
	u32 first = min(n, len - pos);

	memcpy(out, buf + pos, first);
	memcpy(out + first, buf, n - first);
}

static void ring_put(u8 *buf, u32 len, u32 pos, const void *in, u32 n)
{
	u32 first = min(n, len - pos);

	memcpy(buf + pos, in, first);
	memcpy(buf, in + first, n - first);
}

/* next packet, NULL when there is none (or the ring is damaged) */
static struct sk_buff *ring_read(struct modem *m, int qno)
{
	struct ring *r = &m->cur[qno];
	u32 len = r->rx->length, rd = r->rx->read, wr = READ_ONCE(r->rx->write), h[2], f[2], total, have;
	struct sk_buff *skb;

	if (!len || rd >= len || wr >= len)
		return NULL;
	have = wr >= rd ? wr - rd : wr + len - rd;
	if (have < 16 + sizeof(struct ccci_header))
		return NULL;
	dma_rmb();
	ring_get(r->rxb, len, rd, h, 8);
	total = 16 + ALIGN(h[1], 8);
	if (h[0] != PKT_HEAD || h[1] < sizeof(struct ccci_header) || total > have) {
		dev_err_ratelimited(m->dev, "q%d: bad packet %08x len %u of %u\n", qno, h[0], h[1], have);
		return NULL;
	}
	ring_get(r->rxb, len, (rd + total - 8) % len, f, 8);
	if (f[0] != PKT_TAIL || f[1] != PKT_TAIL) {
		dev_err_ratelimited(m->dev, "q%d: bad packet end %08x\n", qno, f[0]);
		return NULL;
	}
	skb = alloc_skb(h[1], GFP_KERNEL);
	if (!skb)
		return NULL;
	ring_get(r->rxb, len, (rd + 8) % len, skb_put(skb, h[1]), h[1]);
	mb();	/* the copy is finished before the modem may reuse the space */
	WRITE_ONCE(r->rx->read, (rd + total) % len);
	return skb;
}

static void doorbell(struct modem *m, int ch)
{
	unsigned long flags;

	wmb();	/* memory first, then the bell */
	spin_lock_irqsave(&m->lock, flags);
	if (!(readl(m->ap + CCIF_BUSY) & BIT(ch))) {
		writel(BIT(ch), m->ap + CCIF_BUSY);
		writel(ch, m->ap + CCIF_TCHNUM);
	}
	spin_unlock_irqrestore(&m->lock, flags);
}

static int ring_write(struct modem *m, int qno, const void *data, u32 n)
{
	struct ring *r = &m->cur[qno];
	u32 len = r->tx->length, wr = r->tx->write, rd = READ_ONCE(r->tx->read), total = 16 + ALIGN(n, 8), room;
	u32 h[2] = { PKT_HEAD, n }, f[2] = { PKT_TAIL, PKT_TAIL };

	if (!len || wr >= len || rd >= len)
		return -EIO;
	room = (rd > wr ? rd - wr : len - wr + rd) - 1;
	if (total >= room)
		return -EAGAIN;
	ring_put(r->txb, len, wr, h, 8);
	ring_put(r->txb, len, (wr + 8) % len, data, n);
	ring_put(r->txb, len, (wr + total - 8) % len, f, 8);
	mb();	/* packet before pointer */
	WRITE_ONCE(r->tx->write, (wr + total) % len);
	doorbell(m, qno);
	return 0;
}

/* queue of a channel towards the modem, -1 for the ones we do not use */
static int tx_queue(struct modem *m, u16 ch)
{
	switch (ch) {
	case 1: case 3: case 5: case 68: return 0;	/* control, system, voice, status */
	case 8: case 33: case 36: case 40: return 1;	/* uart1, rpc, ipc, ipc uart */
	case 12: return 5;				/* AT commands */
	case 15: return m->state == ST_EXCEPTION ? 1 : 4;	/* files */
	}
	return -1;
}

static int send_packet(struct modem *m, struct sk_buff *skb)
{
	struct ccci_header *h = (void *)skb->data;
	int qno = tx_queue(m, h->channel), ret, tries;
	struct ring *r;

	if (qno < 0)
		return -EINVAL;
	r = &m->cur[qno];
	mutex_lock(&r->lock);
	h->seq = m->seq[h->channel] & 0x7fff;
	/* answers to files and calls may overtake each other once the modem runs several tasks */
	if (!((h->channel == 33 || h->channel == 15) && m->state != ST_HS2))
		h->seq |= BIT(15);
	for (tries = 0; tries < 500; tries++) {
		if (m->state < ST_HS2 || m->state > ST_EXCEPTION) {
			ret = -ENODEV;
			break;
		}
		ret = ring_write(m, qno, skb->data, skb->len);
		if (ret != -EAGAIN)
			break;
		msleep(4);
	}
	if (!ret)
		m->seq[h->channel]++;
	mutex_unlock(&r->lock);
	return ret;
}

/* ---------------------------------------------------------------- handshake */

static void set_state(struct modem *m, int state)
{
	if (m->state == state)
		return;
	dev_info(m->dev, "%s\n", state_names[state]);
	WRITE_ONCE(m->state, state);
	wake_up_interruptible(&m->wait);
	sysfs_notify(&m->dev->kobj, NULL, "state");
}

enum { NOT_EXIST, NOT_SUPPORT, MUST, OPTIONAL, BACKWARD };

static u8 ap_support(int id)
{
	switch (id) {
	case 0 ... 2: case 5 ... 12: case 14 ... 20: case 25 ... 28: case 30:
		return MUST;
	case 13: case 32:
		return OPTIONAL;
	case 22: case 38 ... 63:
		return NOT_EXIST;
	}
	return NOT_SUPPORT;
}

/* what we tell the modem about feature id; returns the length */
static int feature_data(struct modem *m, int id, u32 *d)
{
#define SHM(a, s) do { d[0] = (a); d[1] = (s); return 8; } while (0)
	time64_t now = ktime_get_real_seconds();

	memset(d, 0, 16);
	switch (id) {
	case 0: return 16;				/* normal boot, no logging */
	case 1: SHM(NC_VIEW, SZ_64K);			/* crash report */
	case 2: SHM(NC_VIEW + SM_RING, 704 * SZ_1K + NQ * RING_CTL);
	case 5: case 6: case 8: return 16;		/* dma remap, no 32k crystal, gps clock */
	case 7: d[0] = get_random_u32(); return 16;
	case 9: d[1] = 0x3f; return 16;			/* no operator profile; all radio types */
	case 10: d[0] = 3; return 16;			/* sequence check, status poll */
	case 11: d[0] = lower_32_bits(now); d[1] = upper_32_bits(now); return 16;
	case 12: d[0] = 4; return 16;
	case 13: SHM(IMG_PHYS, IMG_SIZE);
	case 14: SHM(NC_VIEW + SM_SCP, SZ_32K);
	case 15: d[0] = NC_VIEW + SM_CCB_CTRL; d[1] = SZ_4K; d[2] = C_VIEW; d[3] = CCB_DATA_SIZE; return 16;
	case 16: SHM(C_VIEW + SZ_2M, 20 * SZ_1M);
	case 17: SHM(NC_VIEW + SM_NETD, SZ_4K);
	case 18: SHM(NC_VIEW + SM_USB, SZ_4K);
	case 19: return 16;
	case 20: d[0] = 3584 - 16; return 4;
	case 25: SHM(NC_VIEW + NC_SIZE, 0);
	case 26: SHM(NC_VIEW + SM_AUDIO, 52 * SZ_1K);
	case 27: m->multi_mpu = true; return 0;
	case 28: SHM(NC_VIEW + SM_RING_EXP, 121 * SZ_1K);
	case 30: SHM(C_VIEW + 22 * SZ_1M, 0);
	case 32: return 4;
	}
	return -1;
}

/*
 * Buffers for the modem's own logs and tests: the modem refuses to start
 * without this table. Two 32 byte halves per buffer, one for each direction.
 */
static const struct { u32 page[2], size[2]; } ccb[] = {
	{ { 1024, 1024 },	{ SZ_32K, SZ_32K } },
	{ { 20480, 128 },	{ 6 * 20480, 128 } },
	{ { 512, 1024 },	{ 72 * 512, SZ_32K } },
	{ { 512, 128 },		{ SZ_32K, 128 } },
	{ { 512, 128 },		{ SZ_32K, 128 } },
	{ { 512, 128 },		{ SZ_128K, 128 } },
	[6 ... 16] = { { 128, 128 }, { 128, 128 } },
	{ { 128, 128 },		{ 5 * 128, 128 } },
	{ { 512, 1024 },	{ SZ_16K, SZ_16K } },
	{ { 65 * SZ_1K, 63 * SZ_1K }, { 8 * 65 * SZ_1K, 8 * 63 * SZ_1K } },
};

static void ccb_init(struct modem *m)
{
	u32 *h = m->nc + SM_CCB_CTRL;
	int i;

	for (i = 0; i < 2 * ARRAY_SIZE(ccb); i++, h += 8) {
		h[5] = ccb[i / 2].page[i & 1];
		h[6] = ccb[i / 2].size[i & 1];
		h[7] = 0xeeff0011;
	}
}

/*
 * Right after the first handshake the modem drops its supply to 0.5 V and
 * leaves the rest to the firmware of the chip's power manager, which does not
 * run here. It then hangs, so put the voltage back.
 */
static void volt_work(struct work_struct *work)
{
	struct modem *m = container_of(work, struct modem, volt);
	unsigned long end = jiffies + HZ / 10;

	do {
		if (regulator_get_voltage(m->supply) != VMODEM_UV) {
			int ret = regulator_sync_voltage(m->supply);

			dev_info(m->dev, "supply put back to %d uV: %d\n", regulator_get_voltage(m->supply), ret);
		}
		usleep_range(100, 200);
	} while (time_before(jiffies, end));
}

static void handle_hs1(struct modem *m)
{
	void __iomem *sram = m->ap + CCIF_SRAM, *up = sram + 240;
	u8 *out = m->nc + SM_RUNTIME, feat[64];
	u32 v, d[4], *dbm = m->nc + SM_DBM, n = 0, used = 0;
	int i, len;

	if (m->state != ST_HS1) {
		dev_warn(m->dev, "unexpected first handshake\n");
		return;
	}
	if (readl(sram + 16) != 0x49434343 || readl(sram + 84) != 0x49434343)
		dev_warn(m->dev, "odd feature query %08x %08x\n", readl(sram + 16), readl(sram + 84));
	for (i = 0; i < 64; i += 4) {
		v = readl(sram + 20 + i);
		memcpy(feat + i, &v, 4);
	}
	dev_info(m->dev, "features %*phN\n", 48, feat);

	memset(out, 0, SZ_4K);
	m->multi_mpu = false;
	for (i = 0; i < 64; i++) {
		u8 want = feat[i] & 15, ver = feat[i] >> 4, have = ap_support(i), give = want;

		if (want == MUST && have < MUST)
			dev_warn(m->dev, "modem insists on feature %d\n", i);
		if (want == OPTIONAL)
			give = (!ver && have >= MUST) ? MUST : NOT_SUPPORT;
		else if (want == BACKWARD)
			give = have >= MUST ? MUST : NOT_SUPPORT;
		len = 0;
		if (give == MUST) {
			len = feature_data(m, i, d);
			if (len < 0)
				continue;
		}
		if (used + 8 + len > SZ_2K)
			break;
		out[used] = i;
		out[used + 1] = give | ver << 4;
		memcpy(out + used + 4, &len, 4);
		memcpy(out + used + 8, d, len);
		used += 8 + len;
		n++;
	}

	dbm[0] = dbm[1] = dbm[42] = dbm[43] = 0x44444444;
	memset(dbm + 2, 0xff, 160);
	set_state(m, ST_HS2);
	mb();

	/* our half of the handshake: where that table is */
	for (i = 0; i < 16 + 220; i += 4)
		writel(0, up + i);
	writel(16 + (m->multi_mpu ? 156 : 220), up + 4);
	writel(1, up + 8);
	writel(HS_ID, up + 12);
	up += 16;
	writel(0x43434349, up);
	writel(0x1000, up + 4);			/* feature 1 of ours: must have */
	writel(2, up + 68);			/* a modem in the same chip */
	writel(NC_VIEW + SM_RUNTIME, up + 72);
	writel(SZ_2K, up + 76);
	writel(NC_VIEW + SM_RUNTIME + SZ_2K, up + 80);
	writel(SZ_2K, up + 84);
	writel(NC_VIEW, up + 88);
	writel(NC_SIZE, up + 92);
	if (m->multi_mpu) {
		writel(C_VIEW, up + 96);
		writel(C_SIZE, up + 100);
		writel(0x43434349, up + 152);
	} else {
		writel(0x43434349, up + 96);
	}
	queue_work(system_highpri_wq, &m->volt);
	doorbell(m, DB_SRAM);
	dev_info(m->dev, "answered with %u features, %u bytes%s\n", n, used, m->multi_mpu ? ", two memory areas" : "");
}

static void handle_exception(struct modem *m)
{
	const char *ex = m->nc + SM_MDSS;	/* crash record: kind, then file and line of the check that failed */
	const u32 *arg = m->nc + SM_MDSS + 0x170;

	set_state(m, ST_EXCEPTION);
	cldma_stop(m->data);
	msleep(200);
	dev_err(m->dev, "modem crashed: kind %02x, \"%.100s\" line %u, %x %x %x\n", ex[0x68], ex + 0x70, arg[0], arg[1], arg[2], arg[3]);
	doorbell(m, DB_EXC_ACK);
}

static void bells_work(struct work_struct *work)
{
	struct modem *m = container_of(work, struct modem, work);
	unsigned long bells, flags;
	struct sk_buff *skb;
	int i;

	spin_lock_irqsave(&m->lock, flags);
	bells = m->bells;
	m->bells = 0;
	spin_unlock_irqrestore(&m->lock, flags);

	if (bells & ~0xffUL)
		dev_dbg(m->dev, "bells %06lx\n", bells);
	if (bells & BIT(DB_SRAM))
		handle_hs1(m);
	if (bells & BIT(DB_EXCEPTION))
		handle_exception(m);
	if (bells & BIT(DB_WATCHDOG)) {
		dev_err(m->dev, "modem watchdog fired\n");
		set_state(m, ST_EXCEPTION);
	}
	if (bells & BIT(DB_CLEARQ_DONE)) {
		/* the modem has dropped everything: go on with the small emergency rings */
		m->cur = m->q[1];
		cldma_reset(m->data);
		doorbell(m, DB_CLEARQ_ACK);
	}
	if (m->state < ST_HS2 || m->state > ST_EXCEPTION)
		return;
	for (i = 0; i < NQ; i++) {
		while (skb_queue_len(&m->rxq) < MAX_RXQ && (skb = ring_read(m, i))) {
			struct ccci_header *h = (void *)skb->data;

			if (!h->channel && !h->data[1] && h->reserved != HS_ID && m->state == ST_HS2)
				set_state(m, ST_READY);
			skb_queue_tail(&m->rxq, skb);
			wake_up_interruptible(&m->wait);
		}
	}
}

static irqreturn_t bell_irq(int irq, void *data)
{
	struct modem *m = data;
	u32 ch = readl(m->ap + CCIF_RCHNUM);

	writel(ch, m->ap + CCIF_ACK);
	if (!ch)
		return IRQ_NONE;
	spin_lock(&m->lock);
	m->bells |= ch;
	spin_unlock(&m->lock);
	queue_work(m->wq, &m->work);
	return IRQ_HANDLED;
}

static irqreturn_t wdt_irq(int irq, void *data)
{
	struct modem *m = data;

	spin_lock(&m->lock);
	m->bells |= BIT(DB_WATCHDOG);
	spin_unlock(&m->lock);
	queue_work(m->wq, &m->work);
	return IRQ_HANDLED;
}

/* ---------------------------------------------------------------- power */

static void rmw(void __iomem *reg, u32 clear, u32 set)
{
	writel((readl(reg) & ~clear) | set, reg);
}

#define WAIT(reg, cond, us) ({ u32 v; int r = readl_poll_timeout(reg, v, cond, 20, us); \
	if (r) \
		dev_err(m->dev, "stuck: %s, %s = %08x\n", #reg, #cond, v); \
	r; })

static int domain_on(struct modem *m)
{
	void __iomem *con = m->spm + 0x320;

	rmw(con, BIT(0), 0);
	rmw(con, 0, BIT(2));
	rmw(con, 0, BIT(3));
	if (WAIT(m->spm + 0x180, v & 1, 100000) || WAIT(m->spm + 0x184, v & 1, 100000))
		return -ETIMEDOUT;
	rmw(con, BIT(8), 0);			/* its memory on */
	rmw(m->spm + 0x394, 0, BIT(0));
	rmw(con, BIT(1), 0);			/* isolation off, clock on, out of reset */
	rmw(con, BIT(4), 0);
	rmw(con, 0, BIT(0));
	rmw(m->spm + 0x398, BIT(0), 0);
	/* open the buses */
	writel(BIT(3) | BIT(4), m->infra + 0x2a4);
	writel(BIT(6), m->infra + 0x2ac);
	writel(BIT(7), m->infra + 0x2a4);
	return 0;
}

static void domain_off(struct modem *m)
{
	void __iomem *con = m->spm + 0x320;

	writel(BIT(7), m->infra + 0x2a0);
	WAIT(m->infra + 0x228, v & BIT(7), 100000);
	writel(BIT(3) | BIT(4), m->infra + 0x2a0);
	WAIT(m->infra + 0x228, (v & 0x18) == 0x18, 100000);
	writel(BIT(6), m->infra + 0x2a8);
	WAIT(m->infra + 0x258, v & BIT(6), 100000);
	rmw(m->spm + 0x398, 0, BIT(0));
	rmw(con, 0, BIT(4));
	rmw(con, 0, BIT(1));
	rmw(m->spm + 0x394, BIT(0), 0);
	rmw(con, 0, BIT(8));
	rmw(con, BIT(2), 0);
	rmw(con, BIT(3), 0);
	WAIT(m->spm + 0x180, !(v & 1), 100000);
	rmw(m->infra + 0xf0c, 0xff, 0);		/* no more clock requests from it */
	rmw(m->top, 0, BIT(8) | BIT(9));
}

static int pll_init(struct modem *m)
{
	int i;

	if (WAIT(m->pll, v, 2000000))
		return -ETIMEDOUT;
	dev_info(m->dev, "clock block version %08x\n", readl(m->pll));
	rmw(m->apmixed, 0, 2);
	udelay(100);
	writel(0x02020e93, m->pll + 0x4);
	writel(0x801713b1, m->pll + 0x60);
	writel(0x80171400, m->pll + 0x58);
	writel(0x80229e00, m->pll + 0x50);
	writel(0x80204e00, m->pll + 0x48);
	writel(0x80213c00, m->pll + 0x40);
	if (WAIT(m->pll + 0xc00, !(v & BIT(14)), 1000000))
		return -ETIMEDOUT;
	rmw(m->pll + 0x64, 0x80, 0);
	writel(0x4c43100, m->pll + 0x104);
	for (i = 0; ; i++) {
		if (i % 5 == 0)
			writel(0x100010, m->pll + 0x10);
		msleep(20);
		if (readl(m->pll + 0x10) == 0x100010)
			break;
		if (i > 50)
			return dev_err_probe(m->dev, -ETIMEDOUT, "stuck at the clock request\n");
	}
	if (WAIT(m->clksw + 0x84, v & 0x8000, 1000000))
		return -ETIMEDOUT;
	rmw(m->clksw + 0x24, 0, 0x3);
	rmw(m->clksw + 0x24, 0, 0x58103fc);
	rmw(m->clksw + 0x28, 0, 0x10);
	writel(0x1, m->clksw + 0x20);
	writel(0xffff, m->pll + 0x314);
	writel(0xffff, m->pll + 0x318);
	writel(0x62930000, m->pll + 0xf00);
	return 0;
}

static void ccif_reset(struct modem *m)
{
	int i;

	writel(BIT(8), m->infra + 0x150);
	writel(BIT(8), m->infra + 0x154);
	for (i = 0; i < CCIF_SRAM_SIZE; i += 4) {
		writel(0, m->ap + CCIF_SRAM + i);
		writel(0, m->md + CCIF_SRAM + i);
	}
	writel(0x7274626e, m->ap + CCIF_SRAM + CCIF_SRAM_SIZE - 12);
	writel(NC_VIEW + SM_MDSS, m->ap + CCIF_SRAM + CCIF_SRAM_SIZE - 8);
	writel(SM_MDSS_SIZE, m->ap + CCIF_SRAM + CCIF_SRAM_SIZE - 4);
}

/* write-combined view of memory that also sits in the kernel's normal map */
static void *map_wc(unsigned long phys, u32 size)
{
	unsigned long i, n = size >> PAGE_SHIFT;
	struct page **pages = kvmalloc_array(n, sizeof(*pages), GFP_KERNEL);
	void *p;

	if (!pages)
		return NULL;
	for (i = 0; i < n; i++)
		pages[i] = pfn_to_page((phys >> PAGE_SHIFT) + i);
	p = vmap(pages, n, VM_MAP, pgprot_writecombine(PAGE_KERNEL));
	kvfree(pages);
	return p;
}

static int modem_on(struct modem *m)
{
	void *c;
	int ret, i;
	u32 used;

	if (m->state != ST_OFF)
		return -EBUSY;

	c = map_wc(C_PHYS, C_SIZE);
	if (!c)
		return -ENOMEM;
	memset(c, 0, C_SIZE);
	vunmap(c);
	memset(m->nc, 0, NC_SIZE);
	memset(m->seq, 0, sizeof(m->seq));
	skb_queue_purge(&m->rxq);
	m->bells = 0;

	ret = regulator_set_voltage(m->supply, VMODEM_UV, VMODEM_UV);
	if (ret)
		return ret;
	ret = clk_bulk_prepare_enable(m->nclks, m->clks);
	if (ret)
		return ret;
	used = rings_init(m, 0, SM_RING);
	rings_init(m, 1, SM_RING_EXP);
	m->cur = m->q[0];
	ccb_init(m);
	ccif_reset(m);
	dev_info(m->dev, "rings %u bytes; powering on\n", used);

	rmw(m->top, BIT(8) | BIT(9), 0);
	ret = domain_on(m);
	if (ret)
		goto off;

	/* close the path of the modem to the chip's registers while it is set up */
	rmw(m->infra + 0x370, 1, 0);
	writel(BIT(6), m->infra + 0x2a8);
	if (WAIT(m->infra + 0x258, v & BIT(6), 100000)) {
		ret = -ETIMEDOUT;
		goto off;
	}
	rmw(m->infra + 0xf0c, 0xff, 0x21);

	ret = pll_init(m);
	if (ret)
		goto off;
	writel(0x55000030, m->rgu);		/* its watchdog off until it runs */

	set_state(m, ST_HS1);
	writel(1, m->boot);			/* go */
	writel(BIT(7), m->infra + 0x2a0);	/* and close our path into it */
	WAIT(m->infra + 0x228, v & BIT(7), 100000);
	writel(BIT(6), m->infra + 0x2ac);
	WAIT(m->infra + 0x258, !(v & BIT(6)), 100000);
	rmw(m->infra + 0x370, 0, 1);

	for (i = 0; i < 3; i++) {
		enable_irq(m->irq[i]);
		enable_irq_wake(m->irq[i]);	/* it needs its files while the phone sleeps too */
	}
	cldma_start(m->data);
	return 0;
off:
	domain_off(m);
	clk_bulk_disable_unprepare(m->nclks, m->clks);
	set_state(m, ST_FAILED);
	m->state = ST_OFF;
	return ret;
}

static void modem_off(struct modem *m)
{
	int i;

	if (m->state == ST_OFF)
		return;
	set_state(m, ST_OFF);
	for (i = 0; i < 3; i++) {
		disable_irq_wake(m->irq[i]);
		disable_irq(m->irq[i]);
	}
	cancel_work_sync(&m->work);
	cancel_work_sync(&m->volt);
	cldma_stop(m->data);
	for (i = 0; i < NQ; i++) {	/* wait for writers */
		mutex_lock(&m->cur[i].lock);
		mutex_unlock(&m->cur[i].lock);
	}
	domain_off(m);
	ccif_reset(m);
	clk_bulk_disable_unprepare(m->nclks, m->clks);
}

/* ---------------------------------------------------------------- user side */

static struct modem *file_modem(struct file *f)
{
	return container_of(f->private_data, struct modem, misc);
}

static ssize_t modem_read(struct file *f, char __user *buf, size_t n, loff_t *pos)
{
	struct modem *m = file_modem(f);
	struct sk_buff *skb;
	ssize_t ret;

	while (!(skb = skb_dequeue(&m->rxq))) {
		if (f->f_flags & O_NONBLOCK)
			return -EAGAIN;
		ret = wait_event_interruptible(m->wait, !skb_queue_empty(&m->rxq));
		if (ret)
			return ret;
	}
	if (skb_queue_len(&m->rxq) == MAX_RXQ / 2)
		queue_work(m->wq, &m->work);	/* fetch what had to wait */
	ret = min_t(size_t, n, skb->len);
	if (copy_to_user(buf, skb->data, ret))
		ret = -EFAULT;
	kfree_skb(skb);
	return ret;
}

static ssize_t modem_write(struct file *f, const char __user *buf, size_t n, loff_t *pos)
{
	struct modem *m = file_modem(f);
	struct sk_buff *skb;
	int ret;

	if (n < sizeof(struct ccci_header) || n > MAX_PKT)
		return -EINVAL;
	skb = alloc_skb(n, GFP_KERNEL);
	if (!skb)
		return -ENOMEM;
	if (copy_from_user(skb_put(skb, n), buf, n))
		ret = -EFAULT;
	else
		ret = send_packet(m, skb);
	kfree_skb(skb);
	return ret ?: n;
}

static __poll_t modem_poll(struct file *f, poll_table *w)
{
	struct modem *m = file_modem(f);

	poll_wait(f, &m->wait, w);
	return EPOLLOUT | EPOLLWRNORM | (skb_queue_empty(&m->rxq) ? 0 : EPOLLIN | EPOLLRDNORM);
}

static const struct file_operations modem_fops = {
	.owner = THIS_MODULE,
	.read = modem_read,
	.write = modem_write,
	.poll = modem_poll,
};

static ssize_t state_show(struct device *dev, struct device_attribute *a, char *buf)
{
	struct modem *m = dev_get_drvdata(dev);

	return sysfs_emit(buf, "%s\n", state_names[READ_ONCE(m->state)]);
}
static DEVICE_ATTR_RO(state);

static ssize_t power_on_store(struct device *dev, struct device_attribute *a, const char *buf, size_t n)
{
	struct modem *m = dev_get_drvdata(dev);
	bool on;
	int ret = kstrtobool(buf, &on);

	if (ret)
		return ret;
	mutex_lock(&m->power);
	if (on)
		ret = modem_on(m);
	else
		modem_off(m);
	mutex_unlock(&m->power);
	return ret ?: n;
}
static DEVICE_ATTR_WO(power_on);

/* number of the modem's internet connection, see cldma.c */
static ssize_t link_store(struct device *dev, struct device_attribute *a, const char *buf, size_t n)
{
	struct modem *m = dev_get_drvdata(dev);
	u8 id;
	int ret = kstrtou8(buf, 10, &id);

	if (ret)
		return ret;
	if (id > 31)
		return -EINVAL;
	cldma_link(m->data, id);
	return n;
}
static DEVICE_ATTR_WO(link);

/* doorbell unit: busy, waiting, and the boot trace the modem leaves in the small memory */
static ssize_t bells_show(struct device *dev, struct device_attribute *a, char *buf)
{
	struct modem *m = dev_get_drvdata(dev);
	int i, n;

	if (m->state == ST_OFF)
		return -ENODEV;
	n = sysfs_emit(buf, "busy %08x from-modem %08x\n", readl(m->ap + CCIF_BUSY), readl(m->ap + CCIF_RCHNUM));
	for (i = 0; i < 128; i++)
		n += sysfs_emit_at(buf, n, "%08x%c", readl(m->ap + CCIF_SRAM + i * 4), i % 8 == 7 ? '\n' : ' ');
	return n;
}

/* writing "crash" makes the modem stop and leave its crash record in shared memory */
static ssize_t bells_store(struct device *dev, struct device_attribute *a, const char *buf, size_t n)
{
	struct modem *m = dev_get_drvdata(dev);

	if (m->state == ST_OFF)
		return -ENODEV;
	if (!sysfs_streq(buf, "crash"))
		return -EINVAL;
	doorbell(m, DB_FORCE_CRASH);
	return n;
}
static DEVICE_ATTR_RW(bells);

static struct attribute *modem_attrs[] = { &dev_attr_state.attr, &dev_attr_power_on.attr, &dev_attr_link.attr, &dev_attr_bells.attr, NULL };
ATTRIBUTE_GROUPS(modem);

static int modem_probe(struct platform_device *pdev)
{
	struct device *dev = &pdev->dev;
	struct modem *m = devm_kzalloc(dev, sizeof(*m), GFP_KERNEL);
	int i, j, ret;

	if (!m)
		return -ENOMEM;
	m->dev = dev;
	platform_set_drvdata(pdev, m);
	spin_lock_init(&m->lock);
	mutex_init(&m->power);
	init_waitqueue_head(&m->wait);
	skb_queue_head_init(&m->rxq);
	INIT_WORK(&m->work, bells_work);
	INIT_WORK(&m->volt, volt_work);
	for (i = 0; i < 2; i++)
		for (j = 0; j < NQ; j++)
			mutex_init(&m->q[i][j].lock);

	/* shared with other drivers, so mapped without claiming them */
	m->ap = devm_ioremap(dev, 0x10209000, 0x1000);
	m->md = devm_ioremap(dev, 0x1020a000, 0x1000);
	m->infra = devm_ioremap(dev, 0x10001000, 0x1000);
	m->spm = devm_ioremap(dev, 0x10006000, 0x1000);
	m->top = devm_ioremap(dev, 0x10000000, 0x1000);
	m->apmixed = devm_ioremap(dev, 0x1000c000, 0x1000);
	m->pll = devm_ioremap(dev, 0x20140000, 0x1000);
	m->clksw = devm_ioremap(dev, 0x20150000, 0x1000);
	m->rgu = devm_ioremap(dev, 0x200f0100, 0x300);
	m->boot = devm_ioremap(dev, 0x20000024, 4);
	if (!m->ap || !m->md || !m->infra || !m->spm || !m->top || !m->apmixed || !m->pll || !m->clksw || !m->rgu || !m->boot)
		return -ENOMEM;

	m->nclks = devm_clk_bulk_get_all(dev, &m->clks);
	if (m->nclks <= 0)
		return dev_err_probe(dev, m->nclks ?: -EINVAL, "clocks\n");
	m->supply = devm_regulator_get(dev, "vmodem");
	if (IS_ERR(m->supply))
		return dev_err_probe(dev, PTR_ERR(m->supply), "supply\n");
	for (i = 0; i < 3; i++) {
		m->irq[i] = platform_get_irq(pdev, i);
		if (m->irq[i] < 0)
			return m->irq[i];
		ret = devm_request_irq(dev, m->irq[i], i == 2 ? wdt_irq : bell_irq, IRQF_NO_AUTOEN, dev_name(dev), m);
		if (ret)
			return dev_err_probe(dev, ret, "irq %d\n", i);
	}

	m->nc = map_wc(NC_PHYS, NC_SIZE);
	if (!m->nc)
		return -ENOMEM;
	m->wq = alloc_ordered_workqueue("gust-modem", WQ_HIGHPRI);
	if (!m->wq) {
		ret = -ENOMEM;
		goto unmap;
	}
	i = platform_get_irq(pdev, 3);
	if (i < 0) {
		ret = i;
		goto wq;
	}
	m->data = cldma_probe(dev, m->infra, i);
	if (IS_ERR(m->data)) {
		ret = PTR_ERR(m->data);
		goto wq;
	}
	m->misc = (struct miscdevice){ .minor = MISC_DYNAMIC_MINOR, .name = "gust-modem", .fops = &modem_fops, .mode = 0600, .parent = dev };
	ret = misc_register(&m->misc);
	if (ret)
		goto data;
	m->blob = (struct debugfs_blob_wrapper){ m->nc, SZ_1M };
	m->dbg = debugfs_create_blob("gust-modem-shared", 0400, NULL, &m->blob);
	return 0;
data:
	cldma_remove(m->data);
wq:
	destroy_workqueue(m->wq);
unmap:
	vunmap(m->nc);
	return ret;
}

static void modem_remove(struct platform_device *pdev)
{
	struct modem *m = platform_get_drvdata(pdev);

	debugfs_remove(m->dbg);
	misc_deregister(&m->misc);
	mutex_lock(&m->power);
	modem_off(m);
	mutex_unlock(&m->power);
	cldma_remove(m->data);
	destroy_workqueue(m->wq);
	skb_queue_purge(&m->rxq);
	vunmap(m->nc);
}

static int modem_resume(struct device *dev)
{
	struct modem *m = dev_get_drvdata(dev);

	cldma_resume(m->data);
	return 0;
}
static DEFINE_SIMPLE_DEV_PM_OPS(modem_pm, NULL, modem_resume);

static const struct of_device_id modem_of[] = { { .compatible = "gust,modem" }, { } };
MODULE_DEVICE_TABLE(of, modem_of);

static struct platform_driver modem_driver = {
	.probe = modem_probe,
	.remove = modem_remove,
	.driver = { .name = "gust-modem", .of_match_table = modem_of, .dev_groups = modem_groups, .pm = pm_sleep_ptr(&modem_pm) },
};
module_platform_driver(modem_driver);

MODULE_DESCRIPTION("MT6768 modem power, handshake and packets");
MODULE_LICENSE("GPL");
