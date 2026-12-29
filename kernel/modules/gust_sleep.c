// SPDX-License-Identifier: GPL-2.0-only
/*
 * Standby on the POCO C65.
 *
 * The display and the Wi-Fi chip do not come back when their power domains are switched
 * off, so those two stay on while the phone sleeps.
 *
 * The backlight is a command to the panel. The backlight core sends it once more in
 * suspend and resume, when the link is already off: that waits 2 s for nothing and leaves
 * the link stuck. The panel driver switches the backlight itself, so stop the core.
 */
#include <linux/backlight.h>
#include <linux/device.h>
#include <linux/module.h>
#include <linux/of.h>
#include <linux/of_platform.h>
#include <linux/platform_device.h>
#include <linux/pm_domain.h>
#include <linux/pm_runtime.h>

static const char * const keep_on[] = { "mediatek,mt6768-dsi", "mediatek,mt6768-consys" };

static struct backlight_ops bl_ops;

static int __init gust_sleep_init(void)
{
	struct backlight_device *bd = backlight_device_get_by_type(BACKLIGHT_RAW);
	struct platform_device *pdev;
	struct generic_pm_domain *pd;
	struct device_node *np;
	int i;

	for (i = 0; i < ARRAY_SIZE(keep_on); i++) {
		np = of_find_compatible_node(NULL, NULL, keep_on[i]);
		pdev = np ? of_find_device_by_node(np) : NULL;
		of_node_put(np);
		if (!pdev || !pdev->dev.pm_domain) {
			pr_warn("gust_sleep: %s has no power domain\n", keep_on[i]);
			continue;
		}
		pd = pd_to_genpd(pdev->dev.pm_domain);
		pm_runtime_get_sync(&pdev->dev);	/* on now, and from here on */
		pd->flags |= GENPD_FLAG_ALWAYS_ON;
		pm_runtime_put(&pdev->dev);
		pr_info("gust_sleep: %s stays on\n", pd->name);
		put_device(&pdev->dev);
	}
	if (!bd)
		return -EPROBE_DEFER;
	bl_ops = *bd->ops;
	bl_ops.options &= ~BL_CORE_SUSPENDRESUME;
	bd->ops = &bl_ops;	/* no way back, so this module has no exit */
	put_device(&bd->dev);
	return 0;
}
module_init(gust_sleep_init);

MODULE_DESCRIPTION("Xiaomi POCO C65 standby");
MODULE_LICENSE("GPL");
