// SPDX-License-Identifier: GPL-2.0-only
/*
 * Sound card of the POCO C65: MT6768 AFE, MT6358 codec, and a mono speaker behind an
 * analogue amplifier on the codec's line output. The amplifier (Foursemi FS15xx or
 * Awinic AW87359, told apart by an ID pin) takes its mode as pulses on one GPIO.
 * Pulse timing and modes are from Xiaomi's fs15xx.c.
 */
#include <linux/delay.h>
#include <linux/gpio/consumer.h>
#include <linux/mfd/mt6358/registers.h>
#include <linux/module.h>
#include <linux/of.h>
#include <linux/platform_device.h>
#include <sound/soc.h>

#include "mt6768-afe-common.h"
#include "../common/mtk-afe-platform-driver.h"
#include "../../codecs/mt6358.h"

#define FS15XX_MODE_SPK1	4
#define AW87359_MODE		7

/* Line-out gain: 1 dB steps down from +8 dB, 8 = 0 dB */
#define LINEOUT_N_10DB		(18 << 7 | 18)
#define LINEOUT_N_40DB		(31 << 7 | 31)
#define LINEOUT_MASK		0x0f9f

struct gust_sound {
	struct gpio_desc *cmd;
	struct snd_soc_component *codec;
	unsigned int gain;
	bool awinic;
};

static void gust_amp_pulses(struct gust_sound *gs, int count, int us)
{
	while (count--) {
		gpiod_set_value(gs->cmd, 0);
		udelay(us);
		gpiod_set_value(gs->cmd, 1);
		udelay(us);
	}
}

static void gust_amp_on(struct gust_sound *gs)
{
	unsigned long flags;

	/* Longer gaps between the edges switch the amplifier off again. */
	local_irq_save(flags);
	if (gs->awinic) {
		gust_amp_pulses(gs, AW87359_MODE, 5);
	} else {
		gpiod_set_value(gs->cmd, 1);
		udelay(300);
		gust_amp_pulses(gs, FS15XX_MODE_SPK1, 10);
	}
	local_irq_restore(flags);
	udelay(300);
}

/*
 * The mainline codec driver only powers the line-out buffer; without its supplies,
 * bias and DAC it stays silent. Order and values are the stock kernel's mt_lo_event().
 */
static void gust_lineout_on(struct gust_sound *gs)
{
	struct snd_soc_component *c = gs->codec;

	/* negative charge pump, then the +1.5 V and -1.2 V regulators */
	snd_soc_component_write(c, MT6358_AUDDEC_ANA_CON2, 0x4000);
	snd_soc_component_write(c, MT6358_AUDNCP_CLKDIV_CON1, 0x0001);
	snd_soc_component_write(c, MT6358_AUDNCP_CLKDIV_CON2, 0x002c);
	snd_soc_component_write(c, MT6358_AUDNCP_CLKDIV_CON0, 0x0001);
	snd_soc_component_write(c, MT6358_AUDNCP_CLKDIV_CON4, 0x0003);
	snd_soc_component_write(c, MT6358_AUDNCP_CLKDIV_CON3, 0x0000);
	usleep_range(250, 270);
	snd_soc_component_update_bits(c, MT6358_AUDDEC_ANA_CON14, 0x1055, 0x1055);
	snd_soc_component_write(c, MT6358_AUDDEC_ANA_CON15, 0x0001);
	usleep_range(100, 120);

	gs->gain = snd_soc_component_read(c, MT6358_ZCD_CON1) & LINEOUT_MASK;
	snd_soc_component_update_bits(c, MT6358_AUDDEC_ANA_CON7, BIT(4), BIT(4));
	snd_soc_component_update_bits(c, MT6358_ZCD_CON1, LINEOUT_MASK, LINEOUT_N_10DB);
	snd_soc_component_write(c, MT6358_AUDDEC_ANA_CON12, 0x0055);
	snd_soc_component_update_bits(c, MT6358_AUDDEC_ANA_CON11, 0xff87, 0x4900);
	snd_soc_component_update_bits(c, MT6358_AUDDEC_ANA_CON7, BIT(8), BIT(8));
	snd_soc_component_write(c, MT6358_AUDDEC_ANA_CON9, 0x0000);
	snd_soc_component_write(c, MT6358_AUDDEC_ANA_CON10, 0x0000);
	snd_soc_component_update_bits(c, MT6358_AUDDEC_ANA_CON7, BIT(1), BIT(1));
	snd_soc_component_update_bits(c, MT6358_AUDDEC_ANA_CON7, BIT(0), BIT(0));
	snd_soc_component_update_bits(c, MT6358_ZCD_CON1, LINEOUT_MASK, gs->gain);

	/* clock, right DAC, and the DAC onto the line-out */
	snd_soc_component_update_bits(c, MT6358_AUDDEC_ANA_CON13, BIT(0), BIT(0));
	snd_soc_component_update_bits(c, MT6358_AUDDEC_ANA_CON0, 0x0006, 0x0006);
	snd_soc_component_write(c, MT6358_AUDDEC_ANA_CON9, 0x0001);
	snd_soc_component_update_bits(c, MT6358_AUDDEC_ANA_CON7, 0x3 << 2, 0x1 << 2);
}

static void gust_lineout_off(struct gust_sound *gs)
{
	struct snd_soc_component *c = gs->codec;

	snd_soc_component_update_bits(c, MT6358_AUDDEC_ANA_CON7, 0x3 << 2, 0);
	snd_soc_component_update_bits(c, MT6358_AUDDEC_ANA_CON0, 0x0006, 0);
	snd_soc_component_update_bits(c, MT6358_AUDDEC_ANA_CON13, BIT(0), 0);
	/* The register is also where the mixer keeps the volume, so put it back after. */
	gs->gain = snd_soc_component_read(c, MT6358_ZCD_CON1) & LINEOUT_MASK;
	snd_soc_component_update_bits(c, MT6358_ZCD_CON1, LINEOUT_MASK, LINEOUT_N_40DB);
	snd_soc_component_update_bits(c, MT6358_AUDDEC_ANA_CON7, BIT(0), 0);
	snd_soc_component_update_bits(c, MT6358_AUDDEC_ANA_CON7, BIT(1), 0);
	snd_soc_component_update_bits(c, MT6358_AUDDEC_ANA_CON9, 0xff00, 0x0200);
	snd_soc_component_update_bits(c, MT6358_AUDDEC_ANA_CON12, BIT(8), BIT(8));
	snd_soc_component_update_bits(c, MT6358_AUDDEC_ANA_CON15, BIT(0), 0);
	snd_soc_component_update_bits(c, MT6358_AUDDEC_ANA_CON14, 0x1055, 0);
	snd_soc_component_update_bits(c, MT6358_AUDNCP_CLKDIV_CON3, BIT(0), BIT(0));
	snd_soc_component_update_bits(c, MT6358_ZCD_CON1, LINEOUT_MASK, gs->gain);
}

static int gust_speaker_event(struct snd_soc_dapm_widget *w,
			      struct snd_kcontrol *kcontrol, int event)
{
	struct snd_soc_card *card = snd_soc_dapm_to_card(w->dapm);
	struct gust_sound *gs = snd_soc_card_get_drvdata(card);

	if (SND_SOC_DAPM_EVENT_ON(event)) {
		gust_lineout_on(gs);
		gust_amp_on(gs);
	} else {
		gpiod_set_value(gs->cmd, 0);
		usleep_range(5000, 6000);
		gust_lineout_off(gs);
	}
	return 0;
}

static int gust_codec_init(struct snd_soc_pcm_runtime *rtd)
{
	struct snd_soc_component *codec = snd_soc_rtd_to_codec(rtd, 0)->component;
	struct snd_soc_component *platform = snd_soc_rtdcom_lookup(rtd, AFE_PCM_NAME);
	struct mtk_base_afe *afe = snd_soc_component_get_drvdata(platform);
	struct mt6768_afe_private *priv = afe->platform_priv;
	struct gust_sound *gs = snd_soc_card_get_drvdata(rtd->card);

	gs->codec = codec;
	mt6358_set_mtkaif_protocol(codec, MT6358_MTKAIF_PROTOCOL_1);
	priv->mtkaif_protocol = MT6768_MTKAIF_PROTOCOL_1;
	return 0;
}

/*
 * The MT6768 driver has no hd_align registers in its memif table, so 32 bit samples are
 * taken as 24 bit ones in the low bits: 48 dB too loud, and they overflow. 16 bit is right.
 */
static int gust_pcm_startup(struct snd_pcm_substream *substream)
{
	return snd_pcm_hw_constraint_mask64(substream->runtime, SNDRV_PCM_HW_PARAM_FORMAT,
					    SNDRV_PCM_FMTBIT_S16_LE);
}

static const struct snd_soc_ops gust_pcm_ops = {
	.startup = gust_pcm_startup,
};

SND_SOC_DAILINK_DEFS(playback,
	DAILINK_COMP_ARRAY(COMP_CPU("DL1")),
	DAILINK_COMP_ARRAY(COMP_DUMMY()),
	DAILINK_COMP_ARRAY(COMP_EMPTY()));
SND_SOC_DAILINK_DEFS(capture,
	DAILINK_COMP_ARRAY(COMP_CPU("UL1")),
	DAILINK_COMP_ARRAY(COMP_DUMMY()),
	DAILINK_COMP_ARRAY(COMP_EMPTY()));
SND_SOC_DAILINK_DEFS(codec,
	DAILINK_COMP_ARRAY(COMP_CPU("ADDA")),
	DAILINK_COMP_ARRAY(COMP_CODEC(NULL, "mt6358-snd-codec-aif1")),
	DAILINK_COMP_ARRAY(COMP_EMPTY()));

static struct snd_soc_dai_link gust_dai_links[] = {
	{
		.name = "Playback",
		.stream_name = "Playback",
		.trigger = { SND_SOC_DPCM_TRIGGER_PRE, SND_SOC_DPCM_TRIGGER_PRE },
		.dynamic = 1,
		.ops = &gust_pcm_ops,
		.playback_only = 1,
		SND_SOC_DAILINK_REG(playback),
	}, {
		.name = "Capture",
		.stream_name = "Capture",
		.trigger = { SND_SOC_DPCM_TRIGGER_PRE, SND_SOC_DPCM_TRIGGER_PRE },
		.dynamic = 1,
		.ops = &gust_pcm_ops,
		.capture_only = 1,
		SND_SOC_DAILINK_REG(capture),
	}, {
		.name = "Codec",
		.no_pcm = 1,
		.init = gust_codec_init,
		SND_SOC_DAILINK_REG(codec),
	},
};

static const struct snd_soc_dapm_widget gust_widgets[] = {
	SND_SOC_DAPM_SPK("Speaker", gust_speaker_event),
	SND_SOC_DAPM_HP("Headphone", NULL),
	SND_SOC_DAPM_SPK("Earpiece", NULL),
	SND_SOC_DAPM_MIC("Internal Mic", NULL),
	SND_SOC_DAPM_MIC("Headset Mic", NULL),
};

static const struct snd_soc_dapm_route gust_routes[] = {
	{ "Speaker", NULL, "LINEOUT L" },
	{ "Headphone", NULL, "Headphone L" },
	{ "Headphone", NULL, "Headphone R" },
	{ "Earpiece", NULL, "Receiver" },
	{ "AIN0", NULL, "Internal Mic" },
	{ "AIN2", NULL, "Internal Mic" },
	{ "AIN1", NULL, "Headset Mic" },
};

static const struct snd_kcontrol_new gust_controls[] = {
	SOC_DAPM_PIN_SWITCH("Speaker"),
	SOC_DAPM_PIN_SWITCH("Headphone"),
	SOC_DAPM_PIN_SWITCH("Earpiece"),
	SOC_DAPM_PIN_SWITCH("Internal Mic"),
	SOC_DAPM_PIN_SWITCH("Headset Mic"),
};

static struct snd_soc_card gust_card = {
	.name = "gust",
	.owner = THIS_MODULE,
	.dai_link = gust_dai_links,
	.num_links = ARRAY_SIZE(gust_dai_links),
	.dapm_widgets = gust_widgets,
	.num_dapm_widgets = ARRAY_SIZE(gust_widgets),
	.dapm_routes = gust_routes,
	.num_dapm_routes = ARRAY_SIZE(gust_routes),
	.controls = gust_controls,
	.num_controls = ARRAY_SIZE(gust_controls),
};

static int gust_sound_probe(struct platform_device *pdev)
{
	struct device *dev = &pdev->dev;
	struct device_node *afe, *codec;
	struct gpio_desc *id;
	struct gust_sound *gs;
	int i, ret;

	gs = devm_kzalloc(dev, sizeof(*gs), GFP_KERNEL);
	if (!gs)
		return -ENOMEM;
	gs->cmd = devm_gpiod_get(dev, "cmd", GPIOD_OUT_LOW);
	if (IS_ERR(gs->cmd))
		return dev_err_probe(dev, PTR_ERR(gs->cmd), "cmd gpio\n");

	/* Foursemi ties the ID pin to ground, it stays charged on Awinic. */
	id = gpiod_get(dev, "id", GPIOD_OUT_HIGH);
	if (IS_ERR(id))
		return dev_err_probe(dev, PTR_ERR(id), "id gpio\n");
	udelay(1);
	gpiod_direction_input(id);
	gs->awinic = gpiod_get_value(id);
	gpiod_direction_output(id, 0);
	gpiod_put(id);
	dev_info(dev, "speaker amplifier: %s\n", gs->awinic ? "aw87359" : "fs15xx");

	afe = of_parse_phandle(dev->of_node, "mediatek,platform", 0);
	codec = of_parse_phandle(dev->of_node, "mediatek,audio-codec", 0);
	if (!afe || !codec) {
		ret = -EINVAL;
		goto out;
	}
	for (i = 0; i < ARRAY_SIZE(gust_dai_links); i++)
		gust_dai_links[i].platforms->of_node = afe;
	gust_dai_links[ARRAY_SIZE(gust_dai_links) - 1].codecs->of_node = codec;

	gust_card.dev = dev;
	snd_soc_card_set_drvdata(&gust_card, gs);
	ret = devm_snd_soc_register_card(dev, &gust_card);
out:
	of_node_put(afe);
	of_node_put(codec);
	return ret ? dev_err_probe(dev, ret, "sound card\n") : 0;
}

static const struct of_device_id gust_sound_of_match[] = {
	{ .compatible = "xiaomi,gust-sound" },
	{ }
};
MODULE_DEVICE_TABLE(of, gust_sound_of_match);

static struct platform_driver gust_sound_driver = {
	.probe = gust_sound_probe,
	.driver = {
		.name = "gust-sound",
		.of_match_table = gust_sound_of_match,
		.pm = &snd_soc_pm_ops,
	},
};
module_platform_driver(gust_sound_driver);

MODULE_DESCRIPTION("Xiaomi POCO C65 sound card");
MODULE_LICENSE("GPL");
