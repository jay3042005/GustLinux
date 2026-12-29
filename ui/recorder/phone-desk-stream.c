// The desktop on a laptop: phone-desk-stream SOCKET-FD SCREEN FPS SIDE-FD SOUND-FD
// Sends the screen as H.264 over the socket and plays the keyboard and mouse that come back.
// Both ways a message is: type (1 byte), length (4, little endian), data.
//   out  1 picture: key frame (1), time stamp in ms (4), one access unit   2 size: width, height (2+2)
//   in   2 pointer: x, y of 0..65535 (2+2)   3 button: code (2), down (1)   4 scroll: x, y (2+2, signed), kind (1):
//        0 fingers, in 1/64 of a point   1 a wheel, in 1/120 of a notch   2 the fingers are gone
//        5 key: evdev code (2), down (1)     6 picture shown: time stamp (4)   7 still here   8 let go of all keys
//        9 stop   10 a key frame, please
//   out  11 sound: 10 ms, 48000 Hz, 16 bit, stereo; nothing while it is quiet. It comes from SOUND-FD.
//   both 12 copied text, UTF-8   13 copied picture, PNG. They go to and come from SIDE-FD (phone-desk) as they are.
//   out  14 the desktop is there, also from SIDE-FD
// Ends with 0 when the laptop says stop, 3 when it is gone, 0 on SIGTERM.
#define PROGRAM "phone-desk-stream"
#define BUFFERS 2
#include "grab.h"
#include <pthread.h>
#include <sched.h>
#include <sys/mman.h>
#include <sys/prctl.h>
#include <sys/socket.h>
#include <netinet/in.h>
#include <netinet/tcp.h>
#include <linux/input-event-codes.h>
#include <x264.h>
#include "vpointer.h"
#include "vkeyboard.h"

#define MOST (16 << 20)	/* bytes of something copied */
#define AHEAD 2		/* pictures on their way at most; more would only be older ones */

static int sock, side, sound, fps, gone, ahead = AHEAD;
static pthread_mutex_t lock = PTHREAD_MUTEX_INITIALIZER, wire = PTHREAD_MUTEX_INITIALIZER;
static pthread_cond_t change = PTHREAD_COND_INITIALIZER;
static struct { int full; uint32_t at; } copy[BUFFERS];	/* on the graphics chip */
static uint8_t *fresh, *busy;
static uint32_t fresh_at;
static int have, flying, whole;
static int lag[4096]; static unsigned lags, shown;
static int64_t spent[2]; static int count;

static void on_signal(int s) { (void)s; quit = 1; }
static uint32_t ms(void) { return now() / 1000000; }
static void stop(int lost) { if (lost) gone = 1; quit = 1; pthread_mutex_lock(&lock); pthread_cond_broadcast(&change); pthread_mutex_unlock(&lock); }

static void put(uint8_t type, const void *head, size_t n, const void *data, size_t len)
{
	uint8_t h[16] = { type };
	uint32_t all = n + len;
	struct iovec v[2] = { { h, 5 + n }, { (void *)data, len } };

	memcpy(h + 1, &all, 4); memcpy(h + 5, head, n);
	pthread_mutex_lock(&wire);
	for (int i = 0; i < 2 && !quit;) {
		struct msghdr m = { .msg_iov = v + i, .msg_iovlen = 2 - i };
		ssize_t k = sendmsg(sock, &m, MSG_NOSIGNAL);
		if (k < 0) { if (errno == EINTR) continue; pthread_mutex_unlock(&wire); stop(1); return; }
		for (; i < 2 && (size_t)k >= v[i].iov_len; i++) k -= v[i].iov_len;
		if (i < 2) { v[i].iov_base = (char *)v[i].iov_base + k; v[i].iov_len -= k; }
	}
	pthread_mutex_unlock(&wire);
}

/* ---- pictures: the main thread copies, one thread converts and one compresses, all at the same time */
/* Only on the fast cores: half the time, and no more power. */
static void fast(void)
{
	cpu_set_t s;
	int best = 0, cap[CPU_SETSIZE] = { 0 };

	for (int i = 0; i < 64; i++) {
		char p[80]; FILE *f;
		snprintf(p, sizeof(p), "/sys/devices/system/cpu/cpu%d/cpu_capacity", i);
		if (!(f = fopen(p, "r"))) break;
		if (fscanf(f, "%d", cap + i) == 1 && cap[i] > best) best = cap[i];
		fclose(f);
	}
	CPU_ZERO(&s);
	for (int i = 0; i < 64; i++) if (best && cap[i] == best) CPU_SET(i, &s);
	if (best) sched_setaffinity(0, sizeof(s), &s);
}

static void *converter(void *arg)
{
	(void)arg;
	fast();
	grab_here(1);
	for (int i = 0;; i ^= 1) {
		pthread_mutex_lock(&lock);
		while (!copy[i].full && !quit) pthread_cond_wait(&change, &lock);
		pthread_mutex_unlock(&lock);
		if (quit) break;
		int64_t t = now();
		const uint8_t *m = grab_read(i);
		int64_t t1 = now();
		pthread_mutex_lock(&lock);
		while (have && !quit) pthread_cond_wait(&change, &lock);
		int64_t t2 = now();
		memcpy(fresh, m, bytes); fresh_at = copy[i].at; have = 1; copy[i].full = 0;
		pthread_cond_broadcast(&change);
		pthread_mutex_unlock(&lock);
		grab_done(i);
		int64_t t3 = now();
		spent[0] += t3 - t; (void)t1; (void)t2;
	}
	return NULL;
}

static void *encoder(void *arg)
{
	x264_param_t p;
	x264_picture_t in, out;
	x264_nal_t *nal;
	int n;

	(void)arg;
	fast();
	x264_param_default_preset(&p, "ultrafast", "zerolatency");
	p.i_width = W; p.i_height = H; p.i_csp = X264_CSP_I420;
	p.i_fps_num = fps; p.i_fps_den = 1; p.b_vfr_input = 0;
	p.i_threads = 2; p.b_sliced_threads = 1; p.i_log_level = X264_LOG_WARNING;
	p.i_keyint_max = X264_KEYINT_MAX_INFINITE; p.b_repeat_headers = 1; p.b_annexb = 1; p.i_scenecut_threshold = 0;
	p.rc.i_rc_method = X264_RC_CRF; p.rc.f_rf_constant = 19; p.rc.i_vbv_max_bitrate = 60000; p.rc.i_vbv_buffer_size = 6000;
	p.vui.i_colorprim = p.vui.i_transfer = p.vui.i_colmatrix = 1; p.vui.b_fullrange = 0;
	x264_t *enc = x264_encoder_open(&p);
	if (!enc) die("no encoder");
	for (int64_t pts = 0;;) {
		pthread_mutex_lock(&lock);
		while (!have && !quit) pthread_cond_wait(&change, &lock);
		if (quit) { pthread_mutex_unlock(&lock); break; }
		uint8_t *x = busy; busy = fresh; fresh = x; have = 0;
		uint32_t at = fresh_at;
		int key_frame = whole; whole = 0;
		pthread_cond_broadcast(&change);
		pthread_mutex_unlock(&lock);

		int64_t t = now();
		x264_picture_init(&in);
		in.img.i_csp = X264_CSP_I420; in.img.i_plane = 3; in.i_pts = pts++;
		if (key_frame) in.i_type = X264_TYPE_IDR;
		in.img.plane[0] = busy; in.img.plane[1] = busy + W * H; in.img.plane[2] = in.img.plane[1] + W * H / 4;
		in.img.i_stride[0] = W; in.img.i_stride[1] = in.img.i_stride[2] = W / 2;
		int size = x264_encoder_encode(enc, &nal, &n, &in, &out);
		spent[1] += now() - t; count++;
		if (size <= 0) continue;
		uint8_t head[5] = { out.b_keyframe };
		memcpy(head + 1, &at, 4);
		pthread_mutex_lock(&lock); flying++; pthread_mutex_unlock(&lock);
		put(1, head, 5, nal[0].p_payload, size);
	}
	x264_encoder_close(enc);
	return NULL;
}

/* ---- keyboard and mouse, on a connection of their own */
static struct wl_seat *seat;
static struct wl_output *desk;
static struct zwlr_virtual_pointer_manager_v1 *pointers;
static struct zwp_virtual_keyboard_manager_v1 *keyboards;
static struct zwlr_virtual_pointer_v1 *mouse;
static struct zwp_virtual_keyboard_v1 *keys;
static struct wl_display *seat_dpy;
static uint8_t down[768];
static uint32_t locked = 16;	/* Num Lock */

static void i_name(void *d, struct wl_output *o, const char *name) { (void)d; if (!strcmp(name, wanted)) desk = o; }
static const struct wl_output_listener desk_listener = { o_geometry, o_mode, o_done, o_scale, i_name, o_text };
static void i_global(void *d, struct wl_registry *r, uint32_t name, const char *iface, uint32_t version)
{
	(void)d;
	if (!strcmp(iface, wl_seat_interface.name)) seat = wl_registry_bind(r, name, &wl_seat_interface, 1);
	else if (!strcmp(iface, wl_output_interface.name) && version >= 4) wl_output_add_listener(wl_registry_bind(r, name, &wl_output_interface, 4), &desk_listener, NULL);
	else if (!strcmp(iface, zwlr_virtual_pointer_manager_v1_interface.name)) pointers = wl_registry_bind(r, name, &zwlr_virtual_pointer_manager_v1_interface, version < 2 ? version : 2);
	else if (!strcmp(iface, zwp_virtual_keyboard_manager_v1_interface.name)) keyboards = wl_registry_bind(r, name, &zwp_virtual_keyboard_manager_v1_interface, 1);
}
static const struct wl_registry_listener i_listener = { i_global, global_gone };

static void modifiers(void)
{
	static const struct { uint16_t code; uint8_t bit; } m[] = { { KEY_LEFTSHIFT, 1 }, { KEY_RIGHTSHIFT, 1 }, { KEY_LEFTCTRL, 4 }, { KEY_RIGHTCTRL, 4 },
		{ KEY_LEFTALT, 8 }, { KEY_RIGHTALT, 8 }, { KEY_LEFTMETA, 64 }, { KEY_RIGHTMETA, 64 } };
	uint32_t held = 0;
	for (size_t i = 0; i < sizeof(m) / sizeof(*m); i++) if (down[m[i].code]) held |= m[i].bit;
	zwp_virtual_keyboard_v1_modifiers(keys, held, 0, locked, 0);
}
static void key(unsigned code, int on)
{
	if (code >= sizeof(down) || down[code] == on) return; /* repeated by the programs themselves */
	down[code] = on;
	if (on && code == KEY_CAPSLOCK) locked ^= 2;
	if (on && code == KEY_NUMLOCK) locked ^= 16;
	zwp_virtual_keyboard_v1_key(keys, ms(), code, on);
	modifiers();
}
static void input_open(void)
{
	static const char map[] = "xkb_keymap { xkb_keycodes { include \"evdev+aliases(qwerty)\" }; xkb_types { include \"complete\" }; "
		"xkb_compat { include \"complete\" }; xkb_symbols { include \"pc+us+inet(evdev)\" }; };";
	int fd = memfd_create("keymap", MFD_CLOEXEC);

	if (!(seat_dpy = wl_display_connect(NULL))) die("no Wayland display");
	wl_registry_add_listener(wl_display_get_registry(seat_dpy), &i_listener, NULL);
	wl_display_roundtrip(seat_dpy); wl_display_roundtrip(seat_dpy);
	if (!seat || !desk || !pointers || !keyboards) die("no virtual keyboard and mouse");
	mouse = zwlr_virtual_pointer_manager_v1_create_virtual_pointer_with_output(pointers, seat, desk);
	keys = zwp_virtual_keyboard_manager_v1_create_virtual_keyboard(keyboards, seat);
	if (write(fd, map, sizeof(map)) != sizeof(map)) die("keymap");
	zwp_virtual_keyboard_v1_keymap(keys, WL_KEYBOARD_KEYMAP_FORMAT_XKB_V1, fd, sizeof(map));
	modifiers();
	if (wl_display_roundtrip(seat_dpy) < 0) die("the compositor refused the keyboard");
	close(fd);
}
static int get(void *to, size_t n)
{
	for (size_t i = 0; i < n && !quit;) {
		ssize_t k = recv(sock, (char *)to + i, n - i, 0);
		if (k > 0) i += k;
		else if (k == 0 || errno != EINTR) return 0; /* also when nothing came for some seconds */
	}
	return !quit;
}
/* ---- sound and the clipboard */
static int whole_read(int fd, void *to, size_t n)
{
	for (size_t i = 0; i < n;) {
		ssize_t k = read(fd, (char *)to + i, n - i);
		if (k > 0) i += k;
		else if (k == 0 || errno != EINTR) return 0;
	}
	return 1;
}
static int whole_write(int fd, const void *from, size_t n)
{
	for (size_t i = 0; i < n;) {
		ssize_t k = send(fd, (const char *)from + i, n - i, MSG_NOSIGNAL);
		if (k > 0) i += k;
		else if (errno != EINTR) return 0;
	}
	return 1;
}
static void *listener(void *arg)
{
	int16_t b[960];
	int quiet = 0;

	(void)arg;
	while (whole_read(sound, b, sizeof(b))) {
		size_t i = 0;
		while (i < 960 && !b[i]) i++;
		quiet = i < 960 ? 0 : quiet + 1;
		if (quiet < 50) put(11, "", 0, b, sizeof(b));
	}
	return NULL;
}
static void *copied(void *arg)
{
	uint8_t h[5], *b;
	uint32_t n;

	(void)arg;
	while (whole_read(side, h, 5)) {
		memcpy(&n, h + 1, 4);
		if (n > MOST || !(b = malloc(n))) break;
		if (whole_read(side, b, n)) put(h[0], "", 0, b, n);
		free(b);
	}
	return NULL;
}
static int pass_on(const uint8_t *h, uint32_t n)
{
	static uint8_t b[65536];

	if (n > MOST || !whole_write(side, h, 5)) return 0;
	for (uint32_t k; n; n -= k) {
		k = n < sizeof(b) ? n : sizeof(b);
		if (!get(b, k) || !whole_write(side, b, k)) return 0;
	}
	return 1;
}
static void wheel(int x, int y, int kind)
{
	const int by[2] = { y, x };     /* vertical is axis 0 */

	for (int i = 0; i < 2; i++) {
		if (kind == 2) zwlr_virtual_pointer_v1_axis_stop(mouse, ms(), i);
		else if (!by[i]) continue;
		else if (kind == 1 && by[i] / 120) zwlr_virtual_pointer_v1_axis_discrete(mouse, ms(), i, wl_fixed_from_double(by[i] * 15.0 / 120), by[i] / 120);
		else zwlr_virtual_pointer_v1_axis(mouse, ms(), i, wl_fixed_from_double(kind == 1 ? by[i] * 15.0 / 120 : by[i] / 64.0));
		/* After the movement: Hyprland keeps it for the last axis that moved. As a wheel it would make whole notches of it. */
		zwlr_virtual_pointer_v1_axis_source(mouse, kind == 1 ? WL_POINTER_AXIS_SOURCE_WHEEL : WL_POINTER_AXIS_SOURCE_FINGER);
	}
	zwlr_virtual_pointer_v1_frame(mouse);
}
static void *input(void *arg)
{
	uint8_t h[5], b[64];
	uint32_t n;

	(void)arg;
	while (get(h, 5)) {
		memcpy(&n, h + 1, 4);
		if (h[0] == 12 || h[0] == 13) { if (pass_on(h, n)) continue; break; }
		if (n > sizeof(b) || !get(b, n)) break;
		uint16_t u = b[0] | b[1] << 8, v = b[2] | b[3] << 8;
		uint32_t t;
		switch (h[0]) {
		case 2: zwlr_virtual_pointer_v1_motion_absolute(mouse, ms(), u, v, 65535, 65535); zwlr_virtual_pointer_v1_frame(mouse); break;
		case 3: zwlr_virtual_pointer_v1_button(mouse, ms(), u, !!b[2]); zwlr_virtual_pointer_v1_frame(mouse); break;
		case 4: wheel((int16_t)u, (int16_t)v, b[4]); break;
		case 5: key(u, !!b[2]); break;
		case 6:
			memcpy(&t, b, 4);
			pthread_mutex_lock(&lock);
			if (flying) flying--;
			lag[lags++ % 4096] = ms() - t; shown++;
			pthread_cond_broadcast(&change); pthread_mutex_unlock(&lock);
			break;
		case 8: for (unsigned i = 0; i < sizeof(down); i++) if (down[i]) key(i, 0); break;
		case 9: stop(0); return NULL;
		case 10: pthread_mutex_lock(&lock); whole = 1; flying = 0; first = 1; pthread_cond_broadcast(&change); pthread_mutex_unlock(&lock); break;
		}
		if (h[0] != 6 && h[0] != 7) { wl_display_flush(seat_dpy); wl_display_dispatch_pending(seat_dpy); }
	}
	stop(!quit);
	return NULL;
}
static int less(const void *a, const void *b) { return *(const int *)a - *(const int *)b; }

int main(int argc, char **argv)
{
	struct sigaction sa = { .sa_handler = on_signal };
	struct timeval wait = { 5, 0 };
	pthread_t c, e, i, s, o;
	int one = 1;

	if (argc != 6) die("usage: phone-desk-stream SOCKET-FD SCREEN FPS SIDE-FD SOUND-FD");
	sock = atoi(argv[1]); fps = atoi(argv[3]); side = atoi(argv[4]); sound = atoi(argv[5]);
	ahead = fps >= 90 ? 4 : AHEAD;
	prctl(PR_SET_PDEATHSIG, SIGTERM);
	sigaction(SIGINT, &sa, NULL); sigaction(SIGTERM, &sa, NULL);
	setsockopt(sock, IPPROTO_TCP, TCP_NODELAY, &one, sizeof(one));
	setsockopt(sock, SOL_SOCKET, SO_RCVTIMEO, &wait, sizeof(wait)); setsockopt(sock, SOL_SOCKET, SO_SNDTIMEO, &wait, sizeof(wait));
	grab_open(argv[2], 0);
	input_open();
	fresh = malloc(bytes); busy = malloc(bytes);
	if (!fresh || !busy) die("out of memory");
	uint16_t size[2] = { W, H };
	put(2, size, 4, NULL, 0);
	grab_here(0);
	pthread_create(&c, NULL, converter, NULL);
	pthread_create(&e, NULL, encoder, NULL);
	pthread_create(&i, NULL, input, NULL);
	pthread_create(&s, NULL, listener, NULL); pthread_create(&o, NULL, copied, NULL); /* these two end with the program */

	int64_t began = now(), last_report = began;
	unsigned last_count = 0, last_shown = 0;
	for (int i = 0; !quit;) {
		if (now() - last_report >= 5000000000LL) {
			unsigned n = lags < 4096 ? lags : 4096;
			unsigned k = (unsigned)count > last_count ? (unsigned)count - last_count : 0;
			qsort(lag, n, sizeof(int), less);
			fprintf(stderr, "%u pictures in %.1f s (%.1f a second), %u shown; from the screen to the laptop: %d ms, 95 %%: %d ms; read %.1f ms, encode %.1f ms\n", k,
				(now() - last_report) / 1e9, k / ((now() - last_report) / 1e9), shown - last_shown, n ? lag[n / 2] : 0, n ? lag[n * 95 / 100] : 0,
				count ? spent[0] / 1e6 / count : 0, count ? spent[1] / 1e6 / count : 0);
			fflush(stderr); last_report = now(); last_count = count; last_shown = shown;
		}
		/* Only when the laptop keeps up. Whatever changes meanwhile is in the next picture. */
		pthread_mutex_lock(&lock);
		while ((copy[i].full || flying >= ahead) && !quit) {
			struct timespec t; clock_gettime(CLOCK_REALTIME, &t); t.tv_nsec += 200000000; if (t.tv_nsec >= 1000000000) { t.tv_nsec -= 1000000000; t.tv_sec++; }
			pthread_cond_timedwait(&change, &lock, &t);
		}
		pthread_mutex_unlock(&lock);
		if (quit || !grab_copy(i)) continue;
		pthread_mutex_lock(&lock);
		copy[i].full = 1; copy[i].at = ms();
		pthread_cond_broadcast(&change);
		pthread_mutex_unlock(&lock);
		i ^= 1;
	}
	stop(gone);
	shutdown(sock, SHUT_RD);
	pthread_join(c, NULL); pthread_join(e, NULL); pthread_join(i, NULL);
	for (unsigned k = 0; k < sizeof(down); k++) if (down[k]) key(k, 0);
	wl_display_roundtrip(seat_dpy);
	unsigned n = lags < 4096 ? lags : 4096;
	qsort(lag, n, sizeof(int), less);
	if (0 && n) fprintf(stderr, "%d pictures in %.1f s, %u shown; from the screen to the laptop: %d ms, 95 %%: %d ms; read %.1f ms, encode %.1f ms\n", count,
		(now() - began) / 1e9, shown, lag[n / 2], lag[n * 95 / 100], spent[0] / 1e6 / count, spent[1] / 1e6 / count);
	return gone ? 3 : 0;
}
