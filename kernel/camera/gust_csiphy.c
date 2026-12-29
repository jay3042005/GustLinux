// SPDX-License-Identifier: GPL-2.0-only
/*
 * CSI-2 receiver PHYs of the MT6768 (CSI0/1/2, 4 data lanes + clock, D-PHY only).
 * Same registers as phy-mtk-mipi-csi-0-5 (MT8365), plus the clocks and the offset
 * calibration the stock camera library does.
 */
#include <linux/clk.h>
#include <linux/delay.h>
#include <linux/io.h>
#include <linux/module.h>
#include <linux/of.h>
#include <linux/phy/phy.h>
#include <linux/platform_device.h>

#define B	0x1000	/* second half: lanes 3 and 4 */

struct csiphy {
	void __iomem *base;
	void __iomem *bias;	/* in the CSI0 block, feeds all three */
	struct clk_bulk_data *clks;
	int nclks;
	bool cd;	/* CSI0 can also do C-PHY, its bits differ */
};

static void upd(void __iomem *r, u32 mask, u32 val)
{
	writel((readl(r) & ~mask) | val, r);
}

static void both(struct csiphy *p, u32 reg, u32 mask, u32 val)
{
	upd(p->base + reg, mask, val);
	upd(p->base + B + reg, mask, val);
}

static int csiphy_on(struct phy *phy)
{
	struct csiphy *p = phy_get_drvdata(phy);
	int ret = clk_bulk_prepare_enable(p->nclks, p->clks);

	if (ret)
		return ret;
	/* lanes 0 1 = D2 D0, lane 2 = clock, 3 4 = D1 D3 */
	both(p, 0x00, BIT(0) | BIT(5) | BIT(8) | BIT(11), BIT(6) | BIT(9) | BIT(12));
	upd(p->base, 0, BIT(11));
	both(p, 0xa8, 0, 7);
	if (p->cd) {
		both(p, 0x18, 0xf0, 0x50);
		both(p, 0x1c, 0xf00000, 0x500000);
		both(p, 0x20, 0xf00000, 0x500000);
	} else {
		both(p, 0x18, 0xf000f0, 0x500050);
		both(p, 0x1c, 0xf0, 0x50);
	}
	writel(0x90, p->bias);
	both(p, 0x24, 0xff000000, 0x40000000);
	both(p, 0x80, 0x30000, 0);
	both(p, 0x00, 0, BIT(3));
	usleep_range(30, 60);
	both(p, 0x00, 0, BIT(2));
	usleep_range(1, 5);
	/* offset calibration */
	if (p->cd) {
		both(p, 0x18, 0, BIT(0));
		both(p, 0x1c, 0, BIT(16));
		both(p, 0x20, 0, BIT(16));
	} else {
		both(p, 0x18, 0, BIT(0) | BIT(16));
		both(p, 0x1c, 0, BIT(0));
	}
	usleep_range(1000, 1500);
	dev_dbg(&phy->dev, "calibration %08x %08x\n", readl(p->base + 0x48), readl(p->base + B + 0x48));
	return 0;
}

static int csiphy_off(struct phy *phy)
{
	struct csiphy *p = phy_get_drvdata(phy);

	both(p, 0x00, BIT(2) | BIT(3), 0);
	clk_bulk_disable_unprepare(p->nclks, p->clks);
	return 0;
}

static const struct phy_ops ops = { .power_on = csiphy_on, .power_off = csiphy_off, .owner = THIS_MODULE };

static int csiphy_probe(struct platform_device *pdev)
{
	struct device *dev = &pdev->dev;
	struct csiphy *p = devm_kzalloc(dev, sizeof(*p), GFP_KERNEL);
	struct phy *phy;

	if (!p)
		return -ENOMEM;
	p->base = devm_platform_ioremap_resource(pdev, 0);
	if (IS_ERR(p->base))
		return PTR_ERR(p->base);
	p->bias = devm_ioremap(dev, 0x11c10040, 4);	/* shared, so not claimed */
	if (!p->bias)
		return -ENOMEM;
	p->cd = of_property_read_bool(dev->of_node, "gust,cdphy");
	p->nclks = devm_clk_bulk_get_all(dev, &p->clks);
	if (p->nclks <= 0)
		return dev_err_probe(dev, p->nclks ?: -ENOENT, "clocks\n");
	phy = devm_phy_create(dev, NULL, &ops);
	if (IS_ERR(phy))
		return PTR_ERR(phy);
	phy_set_drvdata(phy, p);
	return PTR_ERR_OR_ZERO(devm_of_phy_provider_register(dev, of_phy_simple_xlate));
}

static const struct of_device_id ids[] = { { .compatible = "gust,csi-phy" }, {} };
MODULE_DEVICE_TABLE(of, ids);
static struct platform_driver drv = { .probe = csiphy_probe, .driver = { .name = "gust_csiphy", .of_match_table = ids } };
module_platform_driver(drv);
MODULE_DESCRIPTION("MT6768 camera receiver PHYs");
MODULE_LICENSE("GPL");
