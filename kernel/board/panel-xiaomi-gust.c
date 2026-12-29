// SPDX-License-Identifier: GPL-2.0-only
/*
 * Novatek NT36528 720x1600 video mode panel of the Xiaomi POCO C65 (gust).
 * Init sequence and timings: Xiaomi dsi_panel_c3u_43_02_0a_dsc_vdo.
 */

#include <linux/backlight.h>
#include <linux/delay.h>
#include <linux/gpio/consumer.h>
#include <linux/mod_devicetable.h>
#include <linux/module.h>
#include <linux/regulator/consumer.h>

#include <drm/drm_mipi_dsi.h>
#include <drm/drm_modes.h>
#include <drm/drm_panel.h>

#define C3U_MAX_BRIGHTNESS	2047
/* The vendor driver drives the LEDs at no more than 77% of the range. */
#define C3U_BRIGHTNESS_PERCENT	77

struct c3u_panel {
	struct drm_panel panel;
	struct mipi_dsi_device *dsi;
	struct gpio_desc *reset;
	struct regulator *vddio;
	struct regulator *vddpos;
	struct regulator *vddneg;
};

static inline struct c3u_panel *to_c3u(struct drm_panel *panel)
{
	return container_of(panel, struct c3u_panel, panel);
}

static int c3u_power_on(struct c3u_panel *c3u)
{
	int ret;

	ret = regulator_enable(c3u->vddio);
	if (ret)
		return ret;

	ret = regulator_enable(c3u->vddpos);
	if (ret)
		goto disable_vddio;
	usleep_range(3000, 4000);

	ret = regulator_enable(c3u->vddneg);
	if (ret)
		goto disable_vddpos;
	usleep_range(5000, 6000);

	return 0;

disable_vddpos:
	regulator_disable(c3u->vddpos);
disable_vddio:
	regulator_disable(c3u->vddio);
	return ret;
}

static void c3u_power_off(struct c3u_panel *c3u)
{
	regulator_disable(c3u->vddneg);
	usleep_range(2000, 3000);
	regulator_disable(c3u->vddpos);
	usleep_range(5000, 6000);
	regulator_disable(c3u->vddio);
}

static void c3u_reset(struct c3u_panel *c3u)
{
	gpiod_set_value_cansleep(c3u->reset, 1);
	usleep_range(5000, 6000);
	gpiod_set_value_cansleep(c3u->reset, 0);
	usleep_range(5000, 6000);
	gpiod_set_value_cansleep(c3u->reset, 1);
	usleep_range(10000, 11000);
	gpiod_set_value_cansleep(c3u->reset, 0);
	usleep_range(15000, 16000);
}

static int c3u_prepare(struct drm_panel *panel)
{
	struct c3u_panel *c3u = to_c3u(panel);
	struct mipi_dsi_multi_context ctx = { .dsi = c3u->dsi };
	int ret;

	ret = c3u_power_on(c3u);
	if (ret)
		return ret;

	c3u_reset(c3u);

	mipi_dsi_dcs_write_seq_multi(&ctx, 0xff, 0x2a);
	mipi_dsi_dcs_write_seq_multi(&ctx, 0xfb, 0x01);
	mipi_dsi_dcs_write_seq_multi(&ctx, 0xae, 0xb2);
	mipi_dsi_dcs_write_seq_multi(&ctx, 0xb0, 0x86);
	mipi_dsi_dcs_write_seq_multi(&ctx, 0xff, 0x23);
	mipi_dsi_usleep_range(&ctx, 1000, 2000);
	mipi_dsi_dcs_write_seq_multi(&ctx, 0xfb, 0x01);
	mipi_dsi_dcs_write_seq_multi(&ctx, 0x10, 0xff);
	mipi_dsi_dcs_write_seq_multi(&ctx, 0x11, 0x00);
	mipi_dsi_dcs_write_seq_multi(&ctx, 0x12, 0xb4);
	mipi_dsi_dcs_write_seq_multi(&ctx, 0x15, 0xe9);
	mipi_dsi_dcs_write_seq_multi(&ctx, 0x16, 0x14);
	mipi_dsi_dcs_write_seq_multi(&ctx, 0x29, 0x10);
	mipi_dsi_dcs_write_seq_multi(&ctx, 0x2a, 0x30);
	mipi_dsi_dcs_write_seq_multi(&ctx, 0x2b, 0x20);
	mipi_dsi_dcs_write_seq_multi(&ctx, 0x30, 0xff);
	mipi_dsi_dcs_write_seq_multi(&ctx, 0x31, 0xfe);
	mipi_dsi_dcs_write_seq_multi(&ctx, 0x32, 0xfd);
	mipi_dsi_dcs_write_seq_multi(&ctx, 0x33, 0xfc);
	mipi_dsi_dcs_write_seq_multi(&ctx, 0x34, 0xfb);
	mipi_dsi_dcs_write_seq_multi(&ctx, 0x35, 0xfa);
	mipi_dsi_dcs_write_seq_multi(&ctx, 0x36, 0xf8);
	mipi_dsi_dcs_write_seq_multi(&ctx, 0x37, 0xf6);
	mipi_dsi_dcs_write_seq_multi(&ctx, 0x38, 0xf4);
	mipi_dsi_dcs_write_seq_multi(&ctx, 0x39, 0xf2);
	mipi_dsi_dcs_write_seq_multi(&ctx, 0x3a, 0xf0);
	mipi_dsi_dcs_write_seq_multi(&ctx, 0x3b, 0xee);
	mipi_dsi_dcs_write_seq_multi(&ctx, 0x3d, 0xec);
	mipi_dsi_dcs_write_seq_multi(&ctx, 0x3f, 0xea);
	mipi_dsi_dcs_write_seq_multi(&ctx, 0x40, 0xe8);
	mipi_dsi_dcs_write_seq_multi(&ctx, 0x41, 0xe6);
	mipi_dsi_dcs_write_seq_multi(&ctx, 0x45, 0xff);
	mipi_dsi_dcs_write_seq_multi(&ctx, 0x46, 0xfd);
	mipi_dsi_dcs_write_seq_multi(&ctx, 0x47, 0xfb);
	mipi_dsi_dcs_write_seq_multi(&ctx, 0x48, 0xf7);
	mipi_dsi_dcs_write_seq_multi(&ctx, 0x49, 0xf3);
	mipi_dsi_dcs_write_seq_multi(&ctx, 0x4a, 0xeb);
	mipi_dsi_dcs_write_seq_multi(&ctx, 0x4b, 0xde);
	mipi_dsi_dcs_write_seq_multi(&ctx, 0x4c, 0xb5);
	mipi_dsi_dcs_write_seq_multi(&ctx, 0x4d, 0xae);
	mipi_dsi_dcs_write_seq_multi(&ctx, 0x4e, 0xa2);
	mipi_dsi_dcs_write_seq_multi(&ctx, 0x4f, 0x9b);
	mipi_dsi_dcs_write_seq_multi(&ctx, 0x50, 0x95);
	mipi_dsi_dcs_write_seq_multi(&ctx, 0x51, 0x90);
	mipi_dsi_dcs_write_seq_multi(&ctx, 0x52, 0x86);
	mipi_dsi_dcs_write_seq_multi(&ctx, 0x53, 0x75);
	mipi_dsi_dcs_write_seq_multi(&ctx, 0x54, 0x65);
	mipi_dsi_dcs_write_seq_multi(&ctx, 0x58, 0xff);
	mipi_dsi_dcs_write_seq_multi(&ctx, 0x59, 0xfd);
	mipi_dsi_dcs_write_seq_multi(&ctx, 0x5a, 0xfc);
	mipi_dsi_dcs_write_seq_multi(&ctx, 0x5b, 0xf9);
	mipi_dsi_dcs_write_seq_multi(&ctx, 0x5c, 0xf6);
	mipi_dsi_dcs_write_seq_multi(&ctx, 0x5d, 0xf2);
	mipi_dsi_dcs_write_seq_multi(&ctx, 0x5e, 0xee);
	mipi_dsi_dcs_write_seq_multi(&ctx, 0x5f, 0xd9);
	mipi_dsi_dcs_write_seq_multi(&ctx, 0x60, 0xd2);
	mipi_dsi_dcs_write_seq_multi(&ctx, 0x61, 0xce);
	mipi_dsi_dcs_write_seq_multi(&ctx, 0x62, 0xcb);
	mipi_dsi_dcs_write_seq_multi(&ctx, 0x63, 0xc7);
	mipi_dsi_dcs_write_seq_multi(&ctx, 0x64, 0xc3);
	mipi_dsi_dcs_write_seq_multi(&ctx, 0x65, 0xbf);
	mipi_dsi_dcs_write_seq_multi(&ctx, 0x66, 0xbb);
	mipi_dsi_dcs_write_seq_multi(&ctx, 0x67, 0xb3);
	mipi_dsi_dcs_write_seq_multi(&ctx, 0x00, 0x68);
	mipi_dsi_dcs_write_seq_multi(&ctx, 0x07, 0x00);
	mipi_dsi_dcs_write_seq_multi(&ctx, 0x08, 0x01);
	mipi_dsi_dcs_write_seq_multi(&ctx, 0x09, 0x80);
	mipi_dsi_dcs_write_seq_multi(&ctx, 0xff, 0x27);
	mipi_dsi_dcs_write_seq_multi(&ctx, 0xfb, 0x01);
	mipi_dsi_dcs_write_seq_multi(&ctx, 0xef, 0x00);
	mipi_dsi_dcs_write_seq_multi(&ctx, 0xf5, 0x77);
	mipi_dsi_dcs_write_seq_multi(&ctx, 0xff, 0x10);
	mipi_dsi_usleep_range(&ctx, 1000, 2000);
	mipi_dsi_dcs_write_seq_multi(&ctx, 0xfb, 0x01);
	mipi_dsi_dcs_write_seq_multi(&ctx, 0x53, 0x2c);
	mipi_dsi_dcs_write_seq_multi(&ctx, 0x55, 0x00);
	mipi_dsi_dcs_write_seq_multi(&ctx, 0x68, 0x02, 0x01);
	mipi_dsi_dcs_exit_sleep_mode_multi(&ctx);
	mipi_dsi_msleep(&ctx, 110);
	mipi_dsi_dcs_set_display_on_multi(&ctx);
	mipi_dsi_msleep(&ctx, 20);

	if (ctx.accum_err) {
		gpiod_set_value_cansleep(c3u->reset, 1);
		c3u_power_off(c3u);
	}

	return ctx.accum_err;
}

static int c3u_unprepare(struct drm_panel *panel)
{
	struct c3u_panel *c3u = to_c3u(panel);
	struct mipi_dsi_multi_context ctx = { .dsi = c3u->dsi };

	mipi_dsi_dcs_set_display_off_multi(&ctx);
	mipi_dsi_msleep(&ctx, 20);
	mipi_dsi_dcs_enter_sleep_mode_multi(&ctx);
	mipi_dsi_msleep(&ctx, 120);

	gpiod_set_value_cansleep(c3u->reset, 1);
	c3u_power_off(c3u);

	return 0;
}

/* Both modes share the pixel clock and differ only in the front porch. */
#define C3U_MODE(_vfp, _type) {						\
	.clock = 147960,						\
	.hdisplay = 720,						\
	.hsync_start = 720 + 48,					\
	.hsync_end = 720 + 48 + 10,					\
	.htotal = 720 + 48 + 10 + 90,					\
	.vdisplay = 1600,						\
	.vsync_start = 1600 + (_vfp),					\
	.vsync_end = 1600 + (_vfp) + 2,					\
	.vtotal = 1600 + (_vfp) + 2 + 10,				\
	.type = DRM_MODE_TYPE_DRIVER | (_type),				\
}

static const struct drm_display_mode c3u_modes[] = {
	C3U_MODE(1228, DRM_MODE_TYPE_PREFERRED),	/* 60 Hz */
	C3U_MODE(282, 0),				/* 90 Hz */
};

static int c3u_get_modes(struct drm_panel *panel,
			 struct drm_connector *connector)
{
	int i;

	for (i = 0; i < ARRAY_SIZE(c3u_modes); i++) {
		struct drm_display_mode *mode;

		mode = drm_mode_duplicate(connector->dev, &c3u_modes[i]);
		if (!mode)
			return -ENOMEM;

		drm_mode_set_name(mode);
		drm_mode_probed_add(connector, mode);
	}

	connector->display_info.width_mm = 70;
	connector->display_info.height_mm = 156;

	return ARRAY_SIZE(c3u_modes);
}

static const struct drm_panel_funcs c3u_panel_funcs = {
	.prepare = c3u_prepare,
	.unprepare = c3u_unprepare,
	.get_modes = c3u_get_modes,
};

static int c3u_backlight_update(struct backlight_device *bl)
{
	struct mipi_dsi_device *dsi = bl_get_data(bl);
	u16 level = backlight_get_brightness(bl);

	if (level)
		level = max(level, 11) * C3U_BRIGHTNESS_PERCENT / 100;

	return mipi_dsi_dcs_set_display_brightness_large(dsi, level);
}

static const struct backlight_ops c3u_backlight_ops = {
	.options = BL_CORE_SUSPENDRESUME,
	.update_status = c3u_backlight_update,
};

static int c3u_probe(struct mipi_dsi_device *dsi)
{
	const struct backlight_properties props = {
		.type = BACKLIGHT_RAW,
		.brightness = C3U_MAX_BRIGHTNESS / 2,
		.max_brightness = C3U_MAX_BRIGHTNESS,
	};
	struct device *dev = &dsi->dev;
	struct c3u_panel *c3u;
	int ret;

	c3u = devm_drm_panel_alloc(dev, struct c3u_panel, panel,
				   &c3u_panel_funcs, DRM_MODE_CONNECTOR_DSI);
	if (IS_ERR(c3u))
		return PTR_ERR(c3u);

	c3u->vddio = devm_regulator_get(dev, "vddio");
	if (IS_ERR(c3u->vddio))
		return dev_err_probe(dev, PTR_ERR(c3u->vddio), "vddio\n");

	c3u->vddpos = devm_regulator_get(dev, "vddpos");
	if (IS_ERR(c3u->vddpos))
		return dev_err_probe(dev, PTR_ERR(c3u->vddpos), "vddpos\n");

	c3u->vddneg = devm_regulator_get(dev, "vddneg");
	if (IS_ERR(c3u->vddneg))
		return dev_err_probe(dev, PTR_ERR(c3u->vddneg), "vddneg\n");

	c3u->reset = devm_gpiod_get(dev, "reset", GPIOD_ASIS);
	if (IS_ERR(c3u->reset))
		return dev_err_probe(dev, PTR_ERR(c3u->reset), "reset gpio\n");
	gpiod_direction_output(c3u->reset, 1);

	c3u->dsi = dsi;
	mipi_dsi_set_drvdata(dsi, c3u);

	dsi->lanes = 4;
	dsi->format = MIPI_DSI_FMT_RGB888;
	dsi->mode_flags = MIPI_DSI_MODE_VIDEO | MIPI_DSI_MODE_VIDEO_SYNC_PULSE |
			  MIPI_DSI_MODE_LPM;

	c3u->panel.prepare_prev_first = true;
	c3u->panel.backlight =
		devm_backlight_device_register(dev, dev_name(dev), dev, dsi,
					       &c3u_backlight_ops, &props);
	if (IS_ERR(c3u->panel.backlight))
		return dev_err_probe(dev, PTR_ERR(c3u->panel.backlight),
				     "backlight\n");

	ret = devm_drm_panel_add(dev, &c3u->panel);
	if (ret)
		return ret;

	return devm_mipi_dsi_attach(dev, dsi);
}

static const struct of_device_id c3u_of_match[] = {
	{ .compatible = "xiaomi,gust-c3u-43-02-0a" },
	{ }
};
MODULE_DEVICE_TABLE(of, c3u_of_match);

static struct mipi_dsi_driver c3u_driver = {
	.probe = c3u_probe,
	.driver = {
		.name = "panel-xiaomi-gust",
		.of_match_table = c3u_of_match,
	},
};
module_mipi_dsi_driver(c3u_driver);

MODULE_DESCRIPTION("Xiaomi POCO C65 NT36528 DSI panel");
MODULE_LICENSE("GPL");
