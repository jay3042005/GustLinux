// SPDX-License-Identifier: GPL-2.0-only
/*
 * I2C buses 2 and 4 (cameras) of the MT6768. These controllers have several channels
 * (normal, +0x100 for the CPU, +0x200 for the camera processor); i2c-mt65xx only knows
 * the first one and every transfer times out. Setup goes to the base registers, transfers
 * to +0x100, as in the stock driver. FIFO only: at most 8 bytes per message, polled.
 */
#include <linux/clk.h>
#include <linux/delay.h>
#include <linux/i2c.h>
#include <linux/io.h>
#include <linux/iopoll.h>
#include <linux/module.h>
#include <linux/of.h>
#include <linux/platform_device.h>

#define CH		0x100
#define DATA_PORT	0x00
#define SLAVE_ADDR	0x94	/* 0x04 on 8-bit FIFOs */
#define SLAVE_ADDR0	0x04
#define INTR_MASK	0x08
#define INTR_STAT	0x0c
#define CONTROL		0x10
#define TRANSFER_LEN	0x14
#define TRANSAC_LEN	0x18
#define DELAY_LEN	0x1c
#define TIMING		0x20
#define START		0x24
#define EXT_CONF	0x28
#define LTIMING		0x2c
#define HS		0x30
#define IO_CONFIG	0x34
#define FIFO_ADDR_CLR	0x38
#define MCU_INTR	0x40
#define TRANSFER_LEN_AUX 0x44
#define CLOCK_DIV	0x48
#define HW_TIMEOUT	0x4c
#define SOFTRESET	0x50
#define ERROR		0x84
#define DEBUGSTAT	0xe4

#define STAT_COMP	BIT(0)
#define STAT_NACK	(BIT(1) | BIT(2))
#define STAT_BAD	(BIT(3) | BIT(5) | BIT(8))

struct cami2c {
	struct i2c_adapter adap;
	void __iomem *base;
	struct clk_bulk_data *clks;
	int nclks;
	u16 timing, ltiming, ext;
};

static void setup(struct cami2c *c, int ch)
{
	void __iomem *b = c->base + ch;

	writew(0x1a3, b + IO_CONFIG);		/* open drain, stock drive value */
	writew(c->timing | 1, b + TIMING);
	writew(c->ltiming, b + LTIMING);
	writew(0, b + HS);
}

static void init_hw(struct cami2c *c)
{
	writew(0, c->base + INTR_MASK);
	writew(readw(c->base + INTR_STAT), c->base + INTR_STAT);
	writew(1, c->base + SOFTRESET);
	setup(c, 0);
}

static int xfer1(struct cami2c *c, struct i2c_msg *m, struct i2c_msg *rd)
{
	void __iomem *b = c->base + CH;
	struct i2c_msg *in = rd ?: m->flags & I2C_M_RD ? m : NULL;
	bool wr = !(m->flags & I2C_M_RD);
	u16 st, ctl = BIT(5) | BIT(3);
	int i, ret;

	writew(400, b + HW_TIMEOUT);
	writew(0x0404, b + CLOCK_DIV);		/* 124.8 MHz / 5 */
	if (rd)
		ctl |= BIT(4) | BIT(1);		/* direction change, repeated start */
	writew(ctl, b + CONTROL);
	writew(c->ext, b + EXT_CONF);
	writew(0xa, b + DELAY_LEN);
	setup(c, CH);
	writew(m->addr << 1 | !wr, b + SLAVE_ADDR0);
	writew(m->addr << 1 | !wr, b + SLAVE_ADDR);
	writew(0x1ff, b + INTR_STAT);
	writew(5, b + FIFO_ADDR_CLR);
	writew(STAT_COMP | STAT_BAD, b + INTR_MASK);
	writew(m->len, b + TRANSFER_LEN);
	if (rd)
		writew(rd->len, b + TRANSFER_LEN_AUX);
	writew(rd ? 2 : 1, b + TRANSAC_LEN);
	if (wr)
		for (i = 0; i < m->len; i++)
			writeb(m->buf[i], b + DATA_PORT);
	writew(1, b + MCU_INTR);
	writew(1, b + START);
	ret = readw_poll_timeout(b + INTR_STAT, st, st & (STAT_COMP | STAT_BAD), 20, 20000);
	writew(0, b + INTR_MASK);
	writew(0x1ff, b + INTR_STAT);
	if (!ret && !(st & (STAT_BAD | STAT_NACK))) {
		if (in)
			for (i = 0; i < in->len; i++)
				in->buf[i] = readb(b + DATA_PORT);
		return 0;
	}
	if (!(st & STAT_NACK))
		dev_warn_ratelimited(&c->adap.dev, "%02x: stat %x start %x/%x err %x dbg %x\n", m->addr, st,
				     readw(b + START), readw(c->base + START), readw(b + ERROR), readw(b + DEBUGSTAT));
	writew(5, b + FIFO_ADDR_CLR);
	if (ret || st & STAT_BAD) {
		init_hw(c);
		writew(2, c->base + START);	/* give the bus back */
	}
	return st & STAT_NACK ? -ENXIO : ret ?: -EIO;
}

static int xfer(struct i2c_adapter *a, struct i2c_msg *m, int n)
{
	struct cami2c *c = i2c_get_adapdata(a);
	int i, ret = clk_bulk_enable(c->nclks, c->clks);

	if (ret)
		return ret;
	for (i = 0; i < n && !ret; i++) {
		bool comb = i + 1 < n && !(m[i].flags & I2C_M_RD) && (m[i + 1].flags & I2C_M_RD) && m[i].addr == m[i + 1].addr;

		ret = xfer1(c, &m[i], comb ? &m[i + 1] : NULL);
		i += comb;
	}
	clk_bulk_disable(c->nclks, c->clks);
	return ret ?: n;
}

static u32 func(struct i2c_adapter *a) { return I2C_FUNC_I2C | (I2C_FUNC_SMBUS_EMUL & ~I2C_FUNC_SMBUS_QUICK); }
static const struct i2c_algorithm algo = { .xfer = xfer, .functionality = func };
static const struct i2c_adapter_quirks quirks = {
	.flags = I2C_AQ_NO_ZERO_LEN, .max_write_len = 8, .max_read_len = 8,
};

static int cami2c_probe(struct platform_device *pdev)
{
	struct device *dev = &pdev->dev;
	struct cami2c *c = devm_kzalloc(dev, sizeof(*c), GFP_KERNEL);
	u32 hz = 100000;
	int ret;

	if (!c)
		return -ENOMEM;
	c->base = devm_platform_ioremap_resource(pdev, 0);
	if (IS_ERR(c->base))
		return PTR_ERR(c->base);
	c->nclks = devm_clk_bulk_get_all(dev, &c->clks);
	if (c->nclks <= 0)
		return dev_err_probe(dev, c->nclks ?: -ENOENT, "clocks\n");
	of_property_read_u32(dev->of_node, "clock-frequency", &hz);
	if (hz >= 400000) {	/* 24.96 MHz / 2 / 32 = 390 kHz */
		c->timing = c->ltiming = 31;
		c->ext = 0x1800;
	} else {		/* 24.96 MHz / 2 / (5 * 25) = 99.8 kHz */
		c->timing = 4 << 8 | 24;
		c->ltiming = 4 << 6 | 24;
		c->ext = 0x8001;
	}
	ret = clk_bulk_prepare_enable(c->nclks, c->clks);
	if (ret)
		return ret;
	init_hw(c);
	writew(2, c->base + START);
	clk_bulk_disable(c->nclks, c->clks);

	c->adap.owner = THIS_MODULE;
	c->adap.algo = &algo;
	c->adap.quirks = &quirks;
	c->adap.dev.parent = dev;
	c->adap.dev.of_node = dev->of_node;
	strscpy(c->adap.name, dev_name(dev), sizeof(c->adap.name));
	i2c_set_adapdata(&c->adap, c);
	platform_set_drvdata(pdev, c);
	ret = i2c_add_adapter(&c->adap);
	if (ret)
		clk_bulk_unprepare(c->nclks, c->clks);
	return ret;
}

static void cami2c_remove(struct platform_device *pdev)
{
	struct cami2c *c = platform_get_drvdata(pdev);

	i2c_del_adapter(&c->adap);
	clk_bulk_unprepare(c->nclks, c->clks);
}

static const struct of_device_id ids[] = { { .compatible = "gust,cam-i2c" }, {} };
MODULE_DEVICE_TABLE(of, ids);
static struct platform_driver drv = {
	.probe = cami2c_probe, .remove = cami2c_remove,
	.driver = { .name = "gust_cami2c", .of_match_table = ids },
};
module_platform_driver(drv);
MODULE_DESCRIPTION("Camera I2C buses of the MT6768 (CPU channel)");
MODULE_LICENSE("GPL");
