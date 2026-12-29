// SPDX-License-Identifier: GPL-2.0-only
/*
 * lk on the POCO C65 needs the stock dtb in the boot image for its own drivers.
 * Linux uses the dtb embedded here, plus what only lk knows: RAM size, initrd
 * and the memory taken by firmware.
 */
#include <linux/init.h>
#include <linux/libfdt.h>
#include <linux/printk.h>
#include <linux/sizes.h>
#include <linux/string.h>

extern const u8 gust_dtb_start[];

/* Stays in use after boot: device properties point into it. */
static u8 gust_fdt[SZ_256K] __aligned(8);

static void __init copy_prop(const void *lk, int from, int to, const char *name)
{
	int len;
	const void *val = fdt_getprop(lk, from, name, &len);

	if (!val || fdt_setprop(gust_fdt, to, name, val, len))
		pr_err("gust: %s not taken over from lk\n", name);
}

static int __init find_memory(const void *fdt)
{
	return fdt_node_offset_by_prop_value(fdt, -1, "device_type", "memory", 7);
}

void *gust_build_fdt(const void *lk);

void * __init gust_build_fdt(const void *lk)
{
	int i, node, parent, to;

	if (fdt_open_into(gust_dtb_start, gust_fdt, sizeof(gust_fdt)))
		return NULL;

	copy_prop(lk, find_memory(lk), find_memory(gust_fdt), "reg");

	parent = fdt_path_offset(lk, "/chosen");
	copy_prop(lk, parent, fdt_path_offset(gust_fdt, "/chosen"), "linux,initrd-start");
	copy_prop(lk, parent, fdt_path_offset(gust_fdt, "/chosen"), "linux,initrd-end");

	for (i = 0; i < fdt_num_mem_rsv(lk); i++) {
		u64 base, size;

		if (!fdt_get_mem_rsv(lk, i, &base, &size) && size)
			fdt_add_mem_rsv(gust_fdt, base, size);
	}

	parent = fdt_path_offset(lk, "/reserved-memory");
	fdt_for_each_subnode(node, lk, parent) {
		const char *name = fdt_get_name(lk, node, NULL);

		/* Nodes without reg are requests of the vendor kernel. */
		if (!fdt_getprop(lk, node, "reg", NULL))
			continue;

		to = fdt_add_subnode(gust_fdt, fdt_path_offset(gust_fdt, "/reserved-memory"), name);
		if (to < 0) {
			pr_err("gust: cannot reserve %s: %d\n", name, to);
			continue;
		}
		copy_prop(lk, node, to, "reg");
		if (fdt_getprop(lk, node, "no-map", NULL))
			fdt_setprop_empty(gust_fdt, to, "no-map");
	}

	return gust_fdt;
}
