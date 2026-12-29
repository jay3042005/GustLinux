// SPDX-License-Identifier: GPL-2.0-only
/*
 * Keeps brightness changes off the panel's link while the screen of the POCO C65 is off.
 *
 * The brightness is a command to the panel, sent over the link that also starts the panel.
 * The panel driver sends it even with the screen off, so a brightness change during power-up
 * runs into the start sequence: both time out and the screen stays black for half a minute.
 * The value is not lost, the panel driver sends it itself when the picture is on.
 *
 * Load it before or after gust_sleep, which copies the same operations.
 */
#include <linux/backlight.h>
#include <linux/device.h>
#include <linux/module.h>

static struct backlight_ops ops;
static int (*send)(struct backlight_device *bd);
static bool lit;	/* under ops_lock, like every call of update_status */

static int gust_backlight_update(struct backlight_device *bd)
{
	bool on = !backlight_is_blank(bd);

	if (!on && !lit)
		return 0;
	lit = on;
	return send(bd);
}

static int __init gust_backlight_init(void)
{
	struct backlight_device *bd = backlight_device_get_by_type(BACKLIGHT_RAW);

	if (!bd)
		return -ENODEV;
	mutex_lock(&bd->ops_lock);
	ops = *bd->ops;
	send = ops.update_status;
	ops.update_status = gust_backlight_update;
	lit = !backlight_is_blank(bd);
	bd->ops = &ops;		/* no way back, so this module has no exit */
	mutex_unlock(&bd->ops_lock);
	put_device(&bd->dev);
	return 0;
}
module_init(gust_backlight_init);

MODULE_DESCRIPTION("Xiaomi POCO C65 brightness only while the screen is on");
MODULE_LICENSE("GPL");
