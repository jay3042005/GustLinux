// Pictures of one screen as yuv420p (BT.709, limited range). The compositor copies on the graphics chip and so is
// the conversion done; only the finished, small picture is read by the processor. Shared by phone-capture and
// phone-desk-stream; include it once per program and define PROGRAM first.
#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <poll.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>
#include <EGL/egl.h>
#include <EGL/eglext.h>
#include <GLES3/gl3.h>
#include <GLES2/gl2ext.h>
#include <gbm.h>
#include <wayland-client.h>
#include "screencopy.h"
#include "dmabuf.h"

#define die(...) do { fprintf(stderr, PROGRAM ": " __VA_ARGS__); fputc('\n', stderr); exit(1); } while (0)

static struct wl_display *dpy;
static struct wl_output *output;
static const char *wanted;	/* name of the screen, NULL for the first one */
static struct zwlr_screencopy_manager_v1 *copier;
static struct zwp_linux_dmabuf_v1 *dmabuf;
static struct zwlr_screencopy_frame_v1 *frame;
#ifndef BUFFERS
#define BUFFERS 1
#endif
static struct wl_buffer *buffer[BUFFERS];
static GLuint tex[BUFFERS];
static struct gbm_bo *linear; static void *linear_map, *linear_data; static uint32_t linear_stride; static size_t linear_size;
static EGLDisplay egl;
static EGLContext context;
static uint32_t format, W, H;
static size_t bytes;		/* of one picture */
static int cursor, first = 1;
static int state;		/* of the running copy: 0 waiting, 1 ready, -1 failed */
static int offered;
static volatile sig_atomic_t quit;

static int64_t now(void) { struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t); return t.tv_sec * 1000000000LL + t.tv_nsec; }

static void o_geometry(void *d, struct wl_output *o, int32_t a, int32_t b, int32_t c, int32_t e, int32_t f, const char *g, const char *h, int32_t i) { (void)d; (void)o; (void)a; (void)b; (void)c; (void)e; (void)f; (void)g; (void)h; (void)i; }
static void o_mode(void *d, struct wl_output *o, uint32_t f, int32_t w, int32_t h, int32_t r) { (void)d; (void)o; (void)f; (void)w; (void)h; (void)r; }
static void o_done(void *d, struct wl_output *o) { (void)d; (void)o; }
static void o_scale(void *d, struct wl_output *o, int32_t s) { (void)d; (void)o; (void)s; }
static void o_name(void *d, struct wl_output *o, const char *name) { (void)d; if (!output && (!wanted || !strcmp(name, wanted))) output = o; }
static void o_text(void *d, struct wl_output *o, const char *t) { (void)d; (void)o; (void)t; }
static const struct wl_output_listener output_listener = { o_geometry, o_mode, o_done, o_scale, o_name, o_text };

static void global(void *d, struct wl_registry *r, uint32_t name, const char *iface, uint32_t version)
{
	(void)d;
	if (!strcmp(iface, wl_output_interface.name) && version >= 4)
		wl_output_add_listener(wl_registry_bind(r, name, &wl_output_interface, 4), &output_listener, NULL);
	else if (!strcmp(iface, zwlr_screencopy_manager_v1_interface.name) && version >= 3)
		copier = wl_registry_bind(r, name, &zwlr_screencopy_manager_v1_interface, 3);
	else if (!strcmp(iface, zwp_linux_dmabuf_v1_interface.name) && version >= 3)
		dmabuf = wl_registry_bind(r, name, &zwp_linux_dmabuf_v1_interface, 3);
}
static void global_gone(void *d, struct wl_registry *r, uint32_t name) { (void)d; (void)r; (void)name; }
static const struct wl_registry_listener registry_listener = { global, global_gone };

static void f_buffer(void *d, struct zwlr_screencopy_frame_v1 *f, uint32_t a, uint32_t w, uint32_t h, uint32_t s) { (void)d; (void)f; (void)a; (void)w; (void)h; (void)s; }
static void f_flags(void *d, struct zwlr_screencopy_frame_v1 *f, uint32_t flags) { (void)d; (void)f; (void)flags; }
static void f_ready(void *d, struct zwlr_screencopy_frame_v1 *f, uint32_t a, uint32_t b, uint32_t c) { (void)d; (void)f; (void)a; (void)b; (void)c; state = 1; }
static void f_failed(void *d, struct zwlr_screencopy_frame_v1 *f) { (void)d; (void)f; state = -1; }
static void f_damage(void *d, struct zwlr_screencopy_frame_v1 *f, uint32_t x, uint32_t y, uint32_t w, uint32_t h) { (void)d; (void)f; (void)x; (void)y; (void)w; (void)h; }
static void f_dmabuf(void *d, struct zwlr_screencopy_frame_v1 *f, uint32_t fmt, uint32_t w, uint32_t h)
{
	(void)d; (void)f;
	if (!W) { format = fmt; W = w; H = h; }
	else if (w != W || h != H) die("the screen changed its size");
}
static void f_done(void *d, struct zwlr_screencopy_frame_v1 *f) { (void)d; (void)f; offered = 1; }
static const struct zwlr_screencopy_frame_v1_listener frame_listener = { f_buffer, f_flags, f_ready, f_failed, f_damage, f_dmabuf, f_done };

static GLuint shader(GLenum type, const char *src)
{
	GLuint s = glCreateShader(type);
	GLint ok;
	char log[1000] = "";

	glShaderSource(s, 1, &src, NULL);
	glCompileShader(s);
	glGetShaderiv(s, GL_COMPILE_STATUS, &ok);
	if (!ok) { glGetShaderInfoLog(s, sizeof(log), NULL, log); die("shader: %s", log); }
	return s;
}

/* Four bytes of the yuv420p picture per pixel: H rows of Y, then two rows of U (later V) side by side. */
static const char vertex[] = "#version 300 es\nvoid main() { gl_Position = vec4(vec2(gl_VertexID & 1, gl_VertexID >> 1) * 4.0 - 1.0, 0.0, 1.0); }";
static const char fragment[] =
	"#version 300 es\nprecision highp float; precision highp int; precision highp sampler2D;\n"
	"uniform sampler2D screen; uniform ivec2 size; out vec4 o;\n"
	"void main() {\n"
	"	ivec2 p = ivec2(gl_FragCoord.xy);\n"
	"	if (p.y < size.y) {\n"
	"		for (int i = 0; i < 4; i++) o[i] = (16.0 + dot(texelFetch(screen, ivec2(p.x * 4 + i, p.y), 0).rgb, vec3(46.559, 156.629, 15.812))) / 255.0;\n"
	"		return;\n"
	"	}\n"
	"	int r = p.y - size.y, q = size.y / 4, w = size.x / 2; bool v = r >= q; if (v) r -= q;\n"
	"	vec3 k = v ? vec3(112.0, -101.730, -10.270) : vec3(-25.664, -86.336, 112.0);\n"
	"	for (int i = 0; i < 4; i++) {\n"
	"		int x = p.x * 4 + i, y = r * 2; if (x >= w) { x -= w; y++; }\n"
	"		o[i] = (128.0 + dot(textureLod(screen, (vec2(x, y) * 2.0 + 1.0) / vec2(size), 0.0).rgb, k)) / 255.0;\n"
	"	}\n"
	"}";

/* The thread that calls it may convert pictures; one at a time. */
static void grab_here(int on) { if (!eglMakeCurrent(egl, EGL_NO_SURFACE, EGL_NO_SURFACE, on ? context : EGL_NO_CONTEXT)) die("EGL: %x", eglGetError()); }

static void grab_open(const char *name, int with_cursor)
{
	wanted = name; cursor = with_cursor;
	if (!(dpy = wl_display_connect(NULL))) die("no Wayland display");
	wl_registry_add_listener(wl_display_get_registry(dpy), &registry_listener, NULL);
	wl_display_roundtrip(dpy); wl_display_roundtrip(dpy);
	if (!copier || !dmabuf) die("the compositor cannot copy the screen");
	if (!output) die("no screen %s", name ? name : "");

	/* The first request tells the size and format. */
	frame = zwlr_screencopy_manager_v1_capture_output(copier, cursor, output);
	zwlr_screencopy_frame_v1_add_listener(frame, &frame_listener, NULL);
	while (!offered && state >= 0 && wl_display_dispatch(dpy) >= 0) ;
	if (!W) die("no copies on the graphics chip");
	if (W % 8 || H % 4) die("a screen of %ux%u is not supported", W, H);

	int drm = open("/dev/dri/renderD128", O_RDWR | O_CLOEXEC);
	struct gbm_device *gbm = drm < 0 ? NULL : gbm_create_device(drm);
	if (!gbm) die("no graphics chip: %s", strerror(errno));
	egl = eglGetPlatformDisplay(EGL_PLATFORM_GBM_KHR, gbm, NULL);
	if (!eglInitialize(egl, NULL, NULL) || !eglBindAPI(EGL_OPENGL_ES_API) ||
	    !(context = eglCreateContext(egl, EGL_NO_CONFIG_KHR, EGL_NO_CONTEXT, (EGLint[]){ EGL_CONTEXT_MAJOR_VERSION, 3, EGL_NONE }))) die("EGL: %x", eglGetError());
	grab_here(1);
	PFNGLEGLIMAGETARGETTEXTURE2DOESPROC target = (void *)eglGetProcAddress("glEGLImageTargetTexture2DOES");
	GLuint small, fbo, vao;
	/* The small picture goes into a plain linear buffer: the processor reads it as it is, without the graphics chip
	   having to untile it first (that took 15 ms of 1080p). */
	linear = gbm_bo_create(gbm, W / 4, H * 3 / 2, GBM_FORMAT_ABGR8888, GBM_BO_USE_RENDERING | GBM_BO_USE_LINEAR);
	if (!linear) die("no linear buffer: %s", strerror(errno));
	int lfd = gbm_bo_get_fd(linear);
	linear_stride = gbm_bo_get_stride(linear); linear_size = (size_t)linear_stride * (H * 3 / 2);
	EGLAttrib lat[] = { EGL_WIDTH, W / 4, EGL_HEIGHT, H * 3 / 2, EGL_LINUX_DRM_FOURCC_EXT, GBM_FORMAT_ABGR8888,
		EGL_DMA_BUF_PLANE0_FD_EXT, lfd, EGL_DMA_BUF_PLANE0_OFFSET_EXT, gbm_bo_get_offset(linear, 0), EGL_DMA_BUF_PLANE0_PITCH_EXT, linear_stride, EGL_NONE };
	EGLImage limage = eglCreateImage(egl, EGL_NO_CONTEXT, EGL_LINUX_DMA_BUF_EXT, NULL, lat);
	if (!limage) die("linear image: %x", eglGetError());
	glGenTextures(1, &small);
	glBindTexture(GL_TEXTURE_2D, small);
	target(GL_TEXTURE_2D, limage);
	glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_NEAREST); glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_NEAREST);
	glGenFramebuffers(1, &fbo); glBindFramebuffer(GL_FRAMEBUFFER, fbo);
	glFramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D, small, 0);
	glGenTextures(BUFFERS, tex);
	for (int i = 0; i < BUFFERS; i++) {
		struct gbm_bo *bo = gbm_bo_create(gbm, W, H, format, GBM_BO_USE_RENDERING);
		if (!bo) die("no buffer: %s", strerror(errno));
		int fd = gbm_bo_get_fd(bo);
		uint32_t stride = gbm_bo_get_stride(bo), offset = gbm_bo_get_offset(bo, 0);
		uint64_t mod = gbm_bo_get_modifier(bo);
		struct zwp_linux_buffer_params_v1 *params = zwp_linux_dmabuf_v1_create_params(dmabuf);
		zwp_linux_buffer_params_v1_add(params, fd, 0, offset, stride, mod >> 32, mod & 0xffffffff);
		buffer[i] = zwp_linux_buffer_params_v1_create_immed(params, W, H, format, 0);
		EGLAttrib at[] = { EGL_WIDTH, W, EGL_HEIGHT, H, EGL_LINUX_DRM_FOURCC_EXT, format, EGL_DMA_BUF_PLANE0_FD_EXT, fd,
			EGL_DMA_BUF_PLANE0_OFFSET_EXT, offset, EGL_DMA_BUF_PLANE0_PITCH_EXT, stride,
			EGL_DMA_BUF_PLANE0_MODIFIER_LO_EXT, mod & 0xffffffff, EGL_DMA_BUF_PLANE0_MODIFIER_HI_EXT, mod >> 32, EGL_NONE };
		if (mod == 0x00ffffffffffffffULL) at[12] = EGL_NONE;
		EGLImage image = eglCreateImage(egl, EGL_NO_CONTEXT, EGL_LINUX_DMA_BUF_EXT, NULL, at);
		if (!image) die("image: %x", eglGetError());
		glBindTexture(GL_TEXTURE_2D, tex[i]);
		target(GL_TEXTURE_2D, image);
		glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR); glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR);
		glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE); glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE);
	}
	GLuint prog = glCreateProgram();
	glAttachShader(prog, shader(GL_VERTEX_SHADER, vertex)); glAttachShader(prog, shader(GL_FRAGMENT_SHADER, fragment));
	glLinkProgram(prog); glUseProgram(prog);
	glUniform2i(glGetUniformLocation(prog, "size"), W, H);
	glGenVertexArrays(1, &vao); glBindVertexArray(vao);
	glViewport(0, 0, W / 4, H * 3 / 2);
	bytes = (size_t)W * H * 3 / 2;
	if (glGetError() || glCheckFramebufferStatus(GL_FRAMEBUFFER) != GL_FRAMEBUFFER_COMPLETE) die("OpenGL setup failed");
}

/* The next picture into buffer i; waits until something has moved. 1: there is one, 0: not this time */
static int grab_copy(int i)
{
	if (!frame) {
		offered = 0;
		frame = zwlr_screencopy_manager_v1_capture_output(copier, cursor, output);
		zwlr_screencopy_frame_v1_add_listener(frame, &frame_listener, NULL);
		while (!offered && state >= 0 && !quit) if (wl_display_dispatch(dpy) < 0) quit = 1;
		if (quit) return 0;
	}
	if (state >= 0) {
		if (first) zwlr_screencopy_frame_v1_copy(frame, buffer[i]); else zwlr_screencopy_frame_v1_copy_with_damage(frame, buffer[i]);
	}
	while (!state && !quit) {
		struct pollfd pf = { wl_display_get_fd(dpy), POLLIN, 0 };
		while (wl_display_prepare_read(dpy)) wl_display_dispatch_pending(dpy);
		wl_display_flush(dpy);
		if (state || poll(&pf, 1, 500) <= 0) wl_display_cancel_read(dpy);
		else if (wl_display_read_events(dpy) < 0) quit = 1;
		wl_display_dispatch_pending(dpy);
	}
	int ok = state == 1;
	zwlr_screencopy_frame_v1_destroy(frame); frame = NULL; state = 0;
	if (!ok) { if (!quit) usleep(50000); return 0; }
	first = 0;
	return 1;
}

/* Converts it into the linear buffer. The memory is good until grab_done(i). */
static const uint8_t *grab_read(int i)
{
	glBindTexture(GL_TEXTURE_2D, tex[i]);
	glDrawArrays(GL_TRIANGLES, 0, 3);
	GLsync sy = glFenceSync(GL_SYNC_GPU_COMMANDS_COMPLETE, 0); glFlush();
	glClientWaitSync(sy, 0, 1000000000ULL); glDeleteSync(sy);
	if (!linear_map) { linear_map = gbm_bo_map(linear, 0, 0, W / 4, H * 3 / 2, GBM_BO_TRANSFER_READ, &linear_stride, &linear_data); if (!linear_map) die("cannot map the picture"); }
	if (linear_stride != W) die("unexpected stride %u", linear_stride);
	return linear_map;
}
static void grab_done(int i) { (void)i; }
