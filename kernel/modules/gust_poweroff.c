// SPDX-License-Identifier: GPL-2.0-only
/*
 * Power off for the POCO C65.
 *
 * The firmware's own power off stops the CPUs but leaves the power chip (MT6358) on: black screen, warm
 * phone, and only a long press brings it back. The stock kernel lets go of PWRHOLD, so does this, in the
 * same order (mtk_rtc_hal.c hal_rtc_bbpu_pwdn). It runs as the last step where sleeping is allowed, after
 * all drivers have shut down: the bus to the power chip sleeps, which the final step cannot.
 */
#include <linux/delay.h>
#include <linux/mfd/mt6358/registers.h>
#include <linux/mfd/mt6397/core.h>
#include <linux/module.h>
#include <linux/platform_device.h>
#include <linux/reboot.h>
#include <linux/regmap.h>

#define PONSTS		0x00c	/* why it went on: 0 key, 1 alarm, 2 charger, 4 restart */
#define POFFSTS		0x00e	/* why it went off: 4 watchdog, 6 long press, 7 normal */
#define TMA_KEY		0x3a8
#define CKPDN_CLR	0x51e
#define DCXO_CW02	0x790
#define PPCCTL0		0xa08
#define PWRHOLD		BIT(0)
#define PSEQ_ELR11	0xa62
#define SDN_DLY_ENB	BIT(10)

#define BBPU_KEY	0x4300
#define BBPU_CBUSY	BIT(6)
#define BBPU_RELOAD	BIT(5)
#define BBPU_CLR	BIT(1)
#define BBPU_PWREN	BIT(0)

static struct device *rtc;
static struct regmap *map;
static struct sys_off_handler *handler;

static void rtc_commit(void)
{
	unsigned int v;

	regmap_write(map, MT6358_RTC_WRTGR, 1);
	regmap_read_poll_timeout(map, MT6358_RTC_BBPU, v, !(v & BBPU_CBUSY), 100, 100000);
}

static int gust_power_off(struct sys_off_data *data)
{
	unsigned int v = 0;

	pr_emerg("gust_poweroff: cutting the power\n");

	/* Clock calibration while off, as stock. */
	regmap_write(map, CKPDN_CLR, BIT(2));
	regmap_clear_bits(map, DCXO_CW02, BIT(0));

	/* An alarm left from standby must not start the phone. */
	regmap_write(map, MT6358_RTC_IRQ_EN, 0);
	regmap_write(map, MT6358_RTC_BBPU, BBPU_KEY | BBPU_CLR | BBPU_PWREN);
	regmap_write(map, MT6358_RTC_AL_MASK, BIT(4));
	rtc_commit();
	regmap_read_poll_timeout(map, MT6358_RTC_BBPU, v, !(v & BBPU_CLR), 100, 500000);

	regmap_write(map, TMA_KEY, 0x9ca7);
	regmap_clear_bits(map, PSEQ_ELR11, SDN_DLY_ENB);
	regmap_write(map, TMA_KEY, 0);

	regmap_read(map, MT6358_RTC_BBPU, &v);
	regmap_write(map, MT6358_RTC_BBPU, (v & 0xff) | BBPU_KEY | BBPU_RELOAD);
	rtc_commit();

	regmap_clear_bits(map, PPCCTL0, PWRHOLD);
	msleep(1000);

	/* Stock does the same, with a charger at once: better on than off and hot. */
	pr_emerg("gust_poweroff: still on, restarting\n");
	emergency_restart();
	return NOTIFY_DONE;
}

static int __init gust_poweroff_init(void)
{
	unsigned int hold = 0, on = 0, off = 0;
	struct mt6397_chip *chip;

	rtc = bus_find_device_by_name(&platform_bus_type, NULL, "mt6358-rtc");
	if (!rtc)
		return -ENODEV;
	chip = dev_get_drvdata(rtc->parent);
	if (!chip || chip->chip_id != MT6358_CHIP_ID || !chip->regmap) {
		put_device(rtc);
		return -ENODEV;
	}
	map = chip->regmap;

	regmap_read(map, PPCCTL0, &hold);
	regmap_read(map, PONSTS, &on);
	regmap_read(map, POFFSTS, &off);
	pr_info("gust_poweroff: hold %x, on by %x, off by %x\n", hold, on, off);

	handler = register_sys_off_handler(SYS_OFF_MODE_POWER_OFF_PREPARE, SYS_OFF_PRIO_PLATFORM,
					   gust_power_off, NULL);
	if (IS_ERR(handler)) {
		put_device(rtc);
		return PTR_ERR(handler);
	}
	return 0;
}

static void __exit gust_poweroff_exit(void)
{
	unregister_sys_off_handler(handler);
	put_device(rtc);
}
module_init(gust_poweroff_init);
module_exit(gust_poweroff_exit);
MODULE_DESCRIPTION("Power off, POCO C65");
MODULE_LICENSE("GPL");
