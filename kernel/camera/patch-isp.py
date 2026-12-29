#!/usr/bin/env python3
"""ISP3.0 drivers (MT8365/MT8183, from HuskerMinion/techo5) -> MT6768"""
import sys
d = sys.argv[1]
def sub(f, *p):
    s = open(f'{d}/{f}').read()
    for a, b in p:
        assert s.count(a) == 1, (f, a, s.count(a)); s = s.replace(a, b)
    open(f'{d}/{f}', 'w').write(s)
sub('mtk_seninf.c',
    ('#define SENINF_HS_TRAIL_PARAMETER	0x8', '#define SENINF_HS_TRAIL_PARAMETER	0x1b'),
    # one camera at a time, the active mux goes to all CAMx outputs as in the stock library
    ('static int cam_mux_out = 2;', 'static int cam_mux_out = -1;'),
    ('static int lens_focus = 330;', 'static int lens_focus = -1;'),
    ('	return div_u64(clk_get_rate(input->seninf->clks[0].clk), pixel_clock) - 1;',
     '	return max_t(s64, div_u64(clk_get_rate(input->seninf->clks[0].clk), pixel_clock), 1) - 1;'),
    ('static const struct of_device_id mtk_seninf_of_match[] = {',
     'static const struct mtk_seninf_conf seninf_6768_conf = {\n	.model = "mtk-camsys-mt6768",\n	.nb_inputs = 4,\n	.nb_muxes = 4,\n	.nb_outputs = 1,\n	.init_top_ctrl = true,\n};\n\n'
     'static const struct of_device_id mtk_seninf_of_match[] = {\n	{ .compatible = "gust,seninf", .data = &seninf_6768_conf },'))
sub('mtk_camsv_hw.c',
    ('static unsigned int out_mode = 1;', 'static unsigned int out_mode = 0;'),
    ('static const struct of_device_id mtk_camsv_of_ids[] = {', 'static const struct of_device_id mtk_camsv_of_ids[] = {\n	{ .compatible = "gust,camsv", .data = &camsv_8183_conf },'))
# since 7.x set_fmt/get_fmt/get_selection also get the client info
import re
for f in ('mtk_seninf.c', 'mtk_camsv_video.c'):
    s = open(f'{d}/{f}').read()
    s, n = re.subn(r'(static int \w+\(struct v4l2_subdev \*\w+,\s*)(struct v4l2_subdev_state \*\w+,\s*struct v4l2_subdev_(?:format|selection) \*)',
                   r'\1const struct v4l2_subdev_client_info *ci,\n\t\t\t   \2', s)
    print(f, 'client info added to', n)
    open(f'{d}/{f}', 'w').write(s)
# the stock driver also runs the timing clock and both 26 MHz receiver clocks; CSI2 has its own lane control at 0x24
sub('mtk_seninf.c',
    ('{ "camsys", "top_mux" }', '{ "camsys", "top_mux", "camtm", "mipic0", "mipic1" }'),
    ('static void mtk_seninf_input_setup_csi2_rx(', '''static void mtk_seninf_csi2_phy(struct mtk_seninf *priv)
{
	const struct mtk_seninf_input *input = &priv->inputs[CSI_PORT_2];

	if (input->phy)
		mtk_seninf_write(priv, 0x24, (mtk_seninf_read(priv, 0x24) & ~0x701) | BIT(31) | input->bus.clock_lane << 8);
}

static void mtk_seninf_input_setup_csi2_rx('''),
    ('	mtk_seninf_csi2_setup_phy(priv);', '	mtk_seninf_csi2_setup_phy(priv);\n	mtk_seninf_csi2_phy(priv);'))
# one clock serves a pair of writers, so every writer takes all three like the stock driver
sub('mtk_camsv_hw.c', ('{ "cam", "camtg", "camsv"}', '{ "cam", "camtg", "camsv0", "camsv1", "camsv2" }'))
# videobuf2 drops vbq->lock itself while waiting
sub('mtk_camsv_video.c', ('	.wait_prepare = vb2_ops_wait_prepare,\n	.wait_finish = vb2_ops_wait_finish,\n', ''))
# MT6768 writes a frame header next to every frame by default, to address 0: the IOMMU blocks it and the frame never ends
sub('mtk_camsv_hw.c', ('	/* Reset cam */\n', '	mtk_camsv_tg_write(cam_dev, 0x910, 0);	/* DMA_FRAME_HEADER_EN */\n\n	/* Reset cam */\n'))
# 16-bit output takes the unpacked path, without it the writer waits forever
sub('mtk_camsv_video.c', ('				info->bpp = 16;\n				info->module_en_pak = 0;', '				info->bpp = 16;\n				info->module_en_pak = CAMSV_MODULE_EN_PAK_SEL;'))
# only 10-bit Bayer lines of channel 0 go into the picture, the main sensor also sends focus lines on channel 1
sub('mtk_seninf.c', ('	/* Reset the CSI2 to commit changes */', '	mtk_seninf_input_write(input, 0x0a3c, 0x2b << 2);\n	mtk_seninf_input_write(input, 0x0af0, 0);\n	mtk_seninf_input_write(input, 0x0a44, 3);\n	mtk_seninf_input_write(input, 0x0af4, 0);\n\n	/* Reset the CSI2 to commit changes */'))
# /dev/dma_heap/system, which libcamera needs and this kernel was built without: both files become one module
sub('dma-heap.c', ('static int dma_heap_init(void)', 'int dma_heap_init(void);\nint dma_heap_init(void)'), ('subsys_initcall(dma_heap_init);\n', ''))
s = open(f'{d}/system_heap.c').read()
i = s.index('system_heap_create(void)'); j = s.index('{', i); k = s.rindex('\nstatic', 0, i)
s = s[:k] + '\nint dma_heap_init(void);\n' + s[k:]
k = s.index('module_init(system_heap_create);')
s = s[:k] + 'static int __init heap_start(void)\n{\n	int ret = dma_heap_init();\n\n	return ret ?: system_heap_create();\n}\nmodule_init(heap_start);' + s[k + len('module_init(system_heap_create);'):]
open(f'{d}/system_heap.c', 'w').write(s if 'MODULE_LICENSE' in s else s + '\nMODULE_LICENSE("GPL");\n')
# one writer for all three cameras: apps cannot see the routing table, so it goes, and the input is the one with the enabled sensor link
s = open(f'{d}/mtk_seninf.c').read()
def cut(a, b):
    global s
    i = s.index(a); s = s[:i] + s[s.index(b, i):]
cut('static int __seninf_set_routing(', 'static int seninf_init_state(')
i = s.index('static int seninf_init_state('); j = s.index('static int seninf_enum_mbus_code(')
s = s[:i] + """static int seninf_init_state(struct v4l2_subdev *sd,
			     struct v4l2_subdev_state *state)
{
	unsigned int i;

	for (i = 0; i < sd->entity.num_pads; i++)
		*v4l2_subdev_state_get_format(state, i) = mtk_seninf_default_fmt;
	return 0;
}

""" + s[j:]
cut('static int seninf_set_routing(', 'static const struct v4l2_subdev_core_ops')
s, n = re.subn(r'	ret = v4l2_subdev_routing_find_opposite_end\(.*?\n	}\n', '	sink_pad = priv->cur;\n', s, flags=re.S)
assert n == 2, n
open(f'{d}/mtk_seninf.c', 'w').write(s)
sub('mtk_seninf.c',
    ('	struct mtk_seninf_mux muxes[SENINF_MAX_NUM_MUXES];', '	struct mtk_seninf_mux muxes[SENINF_MAX_NUM_MUXES];\n	unsigned int cur;	/* sink pad with the enabled sensor link */'),
    ('	.set_routing = seninf_set_routing,\n', ''),
    (' | V4L2_SUBDEV_FL_HAS_EVENTS |\n		V4L2_SUBDEV_FL_STREAMS;', ' | V4L2_SUBDEV_FL_HAS_EVENTS;'),
    ('	format = v4l2_subdev_state_get_opposite_stream_format(state, fmt->pad,\n							      fmt->stream);', '	format = v4l2_subdev_state_get_format(state, priv->conf->nb_inputs);'),
    ('static const struct media_entity_operations seninf_media_ops = {', """static int seninf_link_setup(struct media_entity *entity, const struct media_pad *local,
			     const struct media_pad *remote, u32 flags)
{
	struct mtk_seninf *priv = sd_to_mtk_seninf(media_entity_to_v4l2_subdev(entity));

	if ((local->flags & MEDIA_PAD_FL_SINK) && (flags & MEDIA_LNK_FL_ENABLED))
		priv->cur = local->index;
	return 0;
}

static const struct media_entity_operations seninf_media_ops = {
	.link_setup = seninf_link_setup,"""),
    ('						      &priv->pads[input->pad],\n						      MEDIA_LNK_FL_IMMUTABLE |\n						      MEDIA_LNK_FL_ENABLED);',
     '						      &priv->pads[input->pad],\n						      input->pad == priv->cur ? MEDIA_LNK_FL_ENABLED : 0);'))
sub('mtk_seninf.c', ('source_pad = media_pad_remote_pad_unique(&priv->pads[input->pad]);', 'source_pad = &sd->entity.pads[0];	/* its link may be off */'))
# the GPU reads rows of a multiple of 256 bytes: accept longer rows than the picture needs
sub('mtk_camsv_hw.c', ('conf->imgo_xsize, bpl - 1U)', 'conf->imgo_xsize, ALIGN(DIV_ROUND_UP(w * fmtinfo->bpp, 8), 2) - 1U)'))
sub('mtk_camsv_video.c',
    ('		pix_mp->plane_fmt[i].bytesperline = bpl;\n		pix_mp->plane_fmt[i].sizeimage = bpl * pix_mp->height;',
     '		u32 want = clamp(ALIGN(pix_mp->plane_fmt[i].bytesperline, 16), bpl, 0xfff0U);\n\n		pix_mp->plane_fmt[i].bytesperline = want;\n		pix_mp->plane_fmt[i].sizeimage = want * pix_mp->height;'))
# autofocus, gust_af.c
sub('mtk_camsv.h',
    ('struct mtk_cam_dev {', """struct gust_af {
	struct work_struct work;
	struct v4l2_ctrl *lens;
	struct vb2_buffer *vb;
	u32 w, h, bpl, last_luma, ref_luma;
	int state, pos, skip, step, left, best, best_pos, min, down, last, n, wait, ref, off, found;
	u8 row[1360];
};

struct mtk_cam_dev;
void gust_af_start(struct mtk_cam_dev *cam, u32 w, u32 h, u32 bpl, bool raw8);
void gust_af_frame(struct mtk_cam_dev *cam, struct vb2_buffer *vb);
void gust_af_stop(struct mtk_cam_dev *cam);

struct mtk_cam_dev {
	struct gust_af *af;"""))
sub('mtk_camsv_hw.c', ("""			processed_buf->v4l2_buf.vb2_buf.timestamp = ktime_get_ns();
""", """			processed_buf->v4l2_buf.vb2_buf.timestamp = ktime_get_ns();
			gust_af_frame(cam_dev, &processed_buf->v4l2_buf.vb2_buf);
"""))
sub('mtk_camsv_video.c',
    ("""	if (ret)
		goto fail_no_stream;

	return 0;
""", """	if (ret)
		goto fail_no_stream;

	gust_af_start(cam, fmt->width, fmt->height, fmt->plane_fmt[0].bytesperline, vdev->fmtinfo->bpp == 8);
	return 0;
"""),
    ("""	/* Disable CMOS and VF */
	mtk_camsv_cmos_vf_hw_disable(cam);

	v4l2_subdev_disable_streams""", """	gust_af_stop(cam);
	/* Disable CMOS and VF */
	mtk_camsv_cmos_vf_hw_disable(cam);

	v4l2_subdev_disable_streams"""))
