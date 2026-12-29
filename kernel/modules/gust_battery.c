// SPDX-License-Identifier: GPL-2.0-only
/*
 * Battery percentage of the POCO C65 from the voltage.
 *
 * mt6358-gauge only counts the current, starts from the percentage stored before the last start and
 * never compares it with the battery. It showed 39 % at 3.23 V and the phone went off. This moves the
 * counter of the driver towards what the voltage says (stock table), slowly, so that the percentage
 * does not jump with the load; down at once when it is far off, or when the battery is nearly empty.
 */
#include <linux/module.h>
#include <linux/mutex.h>
#include <linux/power_supply.h>
#include <linux/timekeeping.h>
#include <linux/workqueue.h>

/* As in drivers/power/supply/mt6358-gauge.c of the same kernel; checked before it is used. */
struct mt6358_gauge {
	struct device *dev;
	struct regmap *regmap;
	struct power_supply *psy;
	struct power_supply_desc psy_desc;
	struct mutex lock;
	struct delayed_work monitor_work;
	struct iio_channel *chan_bat_voltage;
	struct iio_channel *chan_bat_temp;
	int irq_coulomb_h, irq_coulomb_l, irq_bat_out;
	u32 r_fg_uohm;
	u32 car_tune_value;
	bool is_warm_boot;
	bool present;
	int boot_ocv_uv;
	int soc;
	s64 initial_charge_uah;
	s64 total_cap_uah;
};

static int resistance_mohm = 132;	/* measured: 3.998 V at 1.5 A, 3.800 V after 10 minutes without current */
module_param(resistance_mohm, int, 0644);
static int empty_uv = 3450000;
module_param(empty_uv, int, 0644);
MODULE_PARM_DESC(empty_uv, "battery voltage without load that counts as 0 %");

#define PERIOD_S 10
static struct power_supply *psy;
static struct mt6358_gauge *gauge;
static int ocv_uv;		/* smoothed */
static int samples;
static time64_t last;
module_param(ocv_uv, int, 0444);

static int gust_get(enum power_supply_property p, int *v)
{
	union power_supply_propval val;
	int ret = power_supply_get_property(psy, p, &val);

	*v = val.intval;
	return ret;
}

static void gust_battery_work(struct work_struct *work)
{
	time64_t now = ktime_get_boottime_seconds();
	int uv, ua, uah, status, want, diff, floor;
	s64 add;

	if (gust_get(POWER_SUPPLY_PROP_VOLTAGE_NOW, &uv) || gust_get(POWER_SUPPLY_PROP_CURRENT_NOW, &ua) ||
	    gust_get(POWER_SUPPLY_PROP_CHARGE_NOW, &uah) || gust_get(POWER_SUPPLY_PROP_STATUS, &status))
		goto out;
	uv -= ua / 1000 * resistance_mohm;

	/* Start over after standby: the battery had a rest and the old average is worthless. */
	if (!samples || now - last > 6 * PERIOD_S) {
		ocv_uv = uv;
		samples = 0;
	}
	last = now;
	ocv_uv += (uv - ocv_uv) / 6;
	if (++samples < 3 || status == POWER_SUPPLY_STATUS_FULL)
		goto out;

	/* The table, squeezed so that empty_uv is 0 %. */
	floor = power_supply_batinfo_ocv2cap(psy->battery_info, empty_uv, 25);
	want = power_supply_batinfo_ocv2cap(psy->battery_info, ocv_uv, 25);
	want = ocv_uv <= empty_uv ? 0 : max(0, (want - floor) * 100 / (100 - floor));
	diff = want - (int)div_s64((s64)uah * 100, gauge->total_cap_uah);

	/* Never up without a cable: the voltage stays high for a while after charging. */
	if (diff > 0 && ua < -50000)
		goto out;
	if (diff < -12 || (want <= 5 && diff < 0))
		add = div_s64(gauge->total_cap_uah * diff, 100);
	else	/* about ten minutes to get there */
		add = div_s64(gauge->total_cap_uah * diff, 100 * 60);
	if (add) {
		guard(mutex)(&gauge->lock);
		gauge->initial_charge_uah += add;
	}
out:
	schedule_delayed_work(to_delayed_work(work), PERIOD_S * HZ);
}
static DECLARE_DELAYED_WORK(battery, gust_battery_work);

static int __init gust_battery_init(void)
{
	psy = power_supply_get_by_name("mt6358-battery");
	if (!psy)
		return -ENODEV;
	gauge = power_supply_get_drvdata(psy);
	if (!gauge || gauge->psy != psy || psy->desc != &gauge->psy_desc || gauge->r_fg_uohm != 5000 ||
	    gauge->total_cap_uah != 5000000 || gauge->soc < 0 || gauge->soc > 100 || !psy->battery_info) {
		pr_err("gust_battery: not the gauge driver this was written for\n");
		power_supply_put(psy);
		return -EINVAL;
	}
	schedule_delayed_work(&battery, 0);
	return 0;
}

static void __exit gust_battery_exit(void)
{
	cancel_delayed_work_sync(&battery);
	power_supply_put(psy);
}
module_init(gust_battery_init);
module_exit(gust_battery_exit);
MODULE_DESCRIPTION("Battery percentage from the voltage, POCO C65");
MODULE_LICENSE("GPL");
