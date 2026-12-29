/* SPDX-License-Identifier: GPL-2.0-only */
	.section .init.rodata, "a"
	.balign 8
	.globl gust_dtb_start
gust_dtb_start:
	.incbin "arch/arm64/kernel/gust.dtb"
