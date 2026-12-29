// SPDX-License-Identifier: GPL-2.0-only
/*
 * CPU idle on the POCO C65: switches idle cores off instead of only pausing them.
 *
 * The same as CONFIG_ARM_PSCI_CPUIDLE with the "cpu-sleep" state of mt6768.dtsi, for a kernel
 * built without it. psci_cpu_suspend_enter() is not exported, so its address is a parameter:
 *	insmod gust_idle.ko cpus=0xff enter=0x$(awk '$3=="psci_cpu_suspend_enter"{print $1}' /proc/kallsyms)
 */
#include <linux/cpu_pm.h>
#include <linux/cpuidle.h>
#include <linux/cpumask.h>
#include <linux/module.h>
#include <asm/barrier.h>

#define CPU_OFF_STATE 0x00010001	/* also MCDI_CPU in the vendor tree */

static unsigned long enter;
module_param(enter, ulong, 0400);
static uint cpus = 0xff;
module_param(cpus, uint, 0444);
MODULE_PARM_DESC(cpus, "bit mask of the cores to switch off");

static struct cpumask mask;
static struct cpuidle_device devs[8];

static __cpuidle int gust_idle_enter(struct cpuidle_device *dev, struct cpuidle_driver *drv, int idx)
{
	int (*suspend)(u32) = (void *)enter;

	int ret;

	if (!idx) {	/* cpu_do_idle(), which is not exported either */
		dsb(sy);
		wfi();
		return idx;
	}
	/* cpu_suspend() tells RCU itself, hence CPUIDLE_FLAG_RCU_IDLE below. */
	ret = cpu_pm_enter();
	if (ret)
		return -1;
	ret = suspend(CPU_OFF_STATE);
	cpu_pm_exit();
	return ret ? -1 : idx;
}

static __cpuidle int gust_idle_s2idle(struct cpuidle_device *dev, struct cpuidle_driver *drv, int idx)
{
	return gust_idle_enter(dev, drv, idx);
}

static struct cpuidle_driver drv = {
	.name = "gust_idle",
	.states = {
		{
			.enter = gust_idle_enter,
			.enter_s2idle = gust_idle_s2idle,
			.exit_latency = 1,
			.target_residency = 1,
			.name = "WFI",
			.desc = "pause",
		}, {
			.enter = gust_idle_enter,
			.enter_s2idle = gust_idle_s2idle,
			.flags = CPUIDLE_FLAG_TIMER_STOP | CPUIDLE_FLAG_RCU_IDLE,
			.exit_latency = 600,
			.target_residency = 1200,
			.name = "off",
			.desc = "core off",
		},
	},
	.state_count = 2,
	.cpumask = &mask,
};

static void gust_idle_remove(void)
{
	int cpu;

	for_each_cpu(cpu, &mask)
		if (devs[cpu].registered)
			cpuidle_unregister_device(&devs[cpu]);
	cpuidle_unregister_driver(&drv);
}

static int __init gust_idle_init(void)
{
	int cpu, ret;

	if (!enter)
		return -EINVAL;
	for_each_online_cpu(cpu)
		if (cpu < ARRAY_SIZE(devs) && (cpus & BIT(cpu)))
			cpumask_set_cpu(cpu, &mask);
	if (cpumask_empty(&mask))
		return -EINVAL;
	ret = cpuidle_register_driver(&drv);
	if (ret)
		return ret;
	for_each_cpu(cpu, &mask) {
		devs[cpu].cpu = cpu;
		ret = cpuidle_register_device(&devs[cpu]);
		if (ret) {
			gust_idle_remove();
			return ret;
		}
	}
	pr_info("gust_idle: cores %*pbl switch off when idle\n", cpumask_pr_args(&mask));
	return 0;
}
module_init(gust_idle_init);
module_exit(gust_idle_remove);

MODULE_DESCRIPTION("Xiaomi POCO C65 CPU idle");
MODULE_LICENSE("GPL");
