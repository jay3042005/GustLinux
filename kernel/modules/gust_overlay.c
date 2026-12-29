// SPDX-License-Identifier: GPL-2.0-only
/* insmod gust_overlay.ko file=x.dtbo (from /lib/firmware): add devices without a new kernel. */
#include <linux/firmware.h>
#include <linux/module.h>
#include <linux/of.h>
#include <linux/platform_device.h>

static char *file;
module_param(file, charp, 0444);
static int ovcs_id;

static int __init gust_overlay_init(void)
{
	struct platform_device *pdev = platform_device_register_simple("gust-overlay", PLATFORM_DEVID_NONE, NULL, 0);
	const struct firmware *fw;
	int ret;

	if (IS_ERR(pdev))
		return PTR_ERR(pdev);
	ret = request_firmware_direct(&fw, file, &pdev->dev);
	if (!ret) {
		ret = of_overlay_fdt_apply(fw->data, fw->size, &ovcs_id, NULL);
		release_firmware(fw);
	}
	platform_device_unregister(pdev);
	pr_info("gust_overlay: %s: %d\n", file, ret);
	return ret;
}

static void __exit gust_overlay_exit(void)
{
	of_overlay_remove(&ovcs_id);
}

module_init(gust_overlay_init);
module_exit(gust_overlay_exit);
MODULE_DESCRIPTION("Apply a device tree overlay at runtime");
MODULE_LICENSE("GPL");
