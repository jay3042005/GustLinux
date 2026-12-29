// SPDX-License-Identifier: GPL-2.0-only
/*
 * Touch boost for the POCO C65: while the screen is touched, and a moment longer, CPU and GPU do
 * not go below a middle clock. Without it every animation starts at the lowest clock and loses its
 * first frames. Only a lower limit: heat limits and the governors stay in charge above it.
 */
#include <linux/cpufreq.h>
#include <linux/device.h>
#include <linux/input.h>
#include <linux/module.h>
#include <linux/platform_device.h>
#include <linux/pm_qos.h>
#include <linux/slab.h>
#include <linux/workqueue.h>

static uint cpu_khz[2] = { 1500000, 1621000 };	/* cores 0-5, cores 6-7 */
module_param_array(cpu_khz, uint, NULL, 0644);
static uint gpu_khz = 743000;
module_param(gpu_khz, uint, 0644);
static uint hold_ms = 1200;
module_param(hold_ms, uint, 0644);
MODULE_PARM_DESC(hold_ms, "time after the last touch");

static const int first_cpu[2] = { 0, 6 };
static struct cpufreq_policy *policy[2];
static struct freq_qos_request cpu_req[2];
static struct device *gpu;
static struct dev_pm_qos_request gpu_req;

static unsigned long last;
static bool active;

static void gust_boost_set(bool on)
{
	int i;

	for (i = 0; i < 2; i++)
		freq_qos_update_request(&cpu_req[i], on ? cpu_khz[i] : FREQ_QOS_MIN_DEFAULT_VALUE);
	dev_pm_qos_update_request(&gpu_req, on ? gpu_khz : PM_QOS_MIN_FREQUENCY_DEFAULT_VALUE);
}

static void gust_boost_work(struct work_struct *work)
{
	long left = READ_ONCE(last) + msecs_to_jiffies(hold_ms) - jiffies;

	if (left > 0) {
		if (!active) {
			WRITE_ONCE(active, true);
			gust_boost_set(true);
		}
		mod_delayed_work(system_highpri_wq, to_delayed_work(work), left);
	} else if (active) {
		gust_boost_set(false);
		/* A touch from here on queues the work again, even while it runs. */
		WRITE_ONCE(active, false);
	}
}
static DECLARE_DELAYED_WORK(boost, gust_boost_work);

static void gust_boost_event(struct input_handle *handle, unsigned int type, unsigned int code, int value)
{
	if (type != EV_SYN)
		return;
	WRITE_ONCE(last, jiffies);
	if (!READ_ONCE(active))
		mod_delayed_work(system_highpri_wq, &boost, 0);
}

static int gust_boost_connect(struct input_handler *handler, struct input_dev *dev, const struct input_device_id *id)
{
	struct input_handle *handle = kzalloc(sizeof(*handle), GFP_KERNEL);
	int ret;

	if (!handle)
		return -ENOMEM;
	handle->dev = dev;
	handle->handler = handler;
	handle->name = "gust_boost";
	ret = input_register_handle(handle);
	if (ret)
		goto free;
	ret = input_open_device(handle);
	if (ret)
		goto unregister;
	return 0;
unregister:
	input_unregister_handle(handle);
free:
	kfree(handle);
	return ret;
}

static void gust_boost_disconnect(struct input_handle *handle)
{
	input_close_device(handle);
	input_unregister_handle(handle);
	kfree(handle);
}

static const struct input_device_id gust_boost_ids[] = {
	{	/* touchscreen */
		.flags = INPUT_DEVICE_ID_MATCH_EVBIT | INPUT_DEVICE_ID_MATCH_ABSBIT,
		.evbit = { BIT_MASK(EV_ABS) },
		.absbit = { [BIT_WORD(ABS_MT_POSITION_X)] = BIT_MASK(ABS_MT_POSITION_X) },
	}, {	/* power key: waking up */
		.flags = INPUT_DEVICE_ID_MATCH_EVBIT | INPUT_DEVICE_ID_MATCH_KEYBIT,
		.evbit = { BIT_MASK(EV_KEY) },
		.keybit = { [BIT_WORD(KEY_POWER)] = BIT_MASK(KEY_POWER) },
	},
	{ }
};

static struct input_handler gust_boost_handler = {
	.name = "gust_boost",
	.event = gust_boost_event,
	.connect = gust_boost_connect,
	.disconnect = gust_boost_disconnect,
	.id_table = gust_boost_ids,
};

static void gust_boost_drop(int cpus)
{
	while (cpus--) {
		freq_qos_remove_request(&cpu_req[cpus]);
		cpufreq_cpu_put(policy[cpus]);
	}
	put_device(gpu);
}

static int __init gust_boost_init(void)
{
	int i, ret;

	gpu = bus_find_device_by_name(&platform_bus_type, NULL, "13040000.gpu");
	if (!gpu)
		return -ENODEV;
	for (i = 0; i < 2; i++) {
		policy[i] = cpufreq_cpu_get(first_cpu[i]);
		if (!policy[i]) {
			gust_boost_drop(i);
			return -ENODEV;
		}
		ret = freq_qos_add_request(&policy[i]->constraints, &cpu_req[i], FREQ_QOS_MIN, FREQ_QOS_MIN_DEFAULT_VALUE);
		if (ret < 0) {
			cpufreq_cpu_put(policy[i]);
			gust_boost_drop(i);
			return ret;
		}
	}
	ret = dev_pm_qos_add_request(gpu, &gpu_req, DEV_PM_QOS_MIN_FREQUENCY, PM_QOS_MIN_FREQUENCY_DEFAULT_VALUE);
	if (ret < 0) {
		gust_boost_drop(2);
		return ret;
	}
	ret = input_register_handler(&gust_boost_handler);
	if (ret) {
		dev_pm_qos_remove_request(&gpu_req);
		gust_boost_drop(2);
	}
	return ret;
}
module_init(gust_boost_init);

static void __exit gust_boost_exit(void)
{
	input_unregister_handler(&gust_boost_handler);
	cancel_delayed_work_sync(&boost);
	dev_pm_qos_remove_request(&gpu_req);
	gust_boost_drop(2);
}
module_exit(gust_boost_exit);

MODULE_DESCRIPTION("Xiaomi POCO C65 touch boost");
MODULE_LICENSE("GPL");
