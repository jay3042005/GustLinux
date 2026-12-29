// Screen recorder source for the phone: phone-capture FPS COMMAND...
// Runs COMMAND and gives it the screen as raw yuv420p (BT.709, limited range) on its standard input,
// FPS pictures a second. The compositor copies on the graphics chip, and so is the conversion done;
// only the finished, small picture is read by the processor. "%s" in COMMAND becomes WxH.
// Ends on SIGINT or SIGTERM: the command gets the end of its input and SIGINT.
#define PROGRAM "phone-capture"
#include "grab.h"
#include <pthread.h>
#include <sys/prctl.h>
#include <sys/wait.h>

static void on_signal(int s) { (void)s; quit = 1; }

/* ---- the picture that is written, FPS times a second, also when nothing moves */
static pthread_mutex_t lock = PTHREAD_MUTEX_INITIALIZER;
static uint8_t *fresh, *out;
static int have, fps, out_fd;

static void *writer(void *arg)
{
	int64_t start = 0, n = 0;

	(void)arg;
	while (!quit) {
		/* The first picture is taken when the command is ready; the time counts from there. */
		if (n == 1) start = now();
		int64_t due = start + n++ * 1000000000LL / fps;
		struct timespec t = { due / 1000000000, due % 1000000000 };

		while (clock_nanosleep(CLOCK_MONOTONIC, TIMER_ABSTIME, &t, NULL) == EINTR && !quit)
			;
		pthread_mutex_lock(&lock);
		if (have) { uint8_t *x = out; out = fresh; fresh = x; have = 0; }
		pthread_mutex_unlock(&lock);
		for (size_t done = 0; done < bytes;) {
			ssize_t k = write(out_fd, out + done, bytes - done);
			if (k > 0) done += k;
			else if (errno != EINTR) { quit = 1; break; }
		}
	}
	return NULL;
}

int main(int argc, char **argv)
{
	struct sigaction sa = { .sa_handler = on_signal };
	pthread_t thread;
	int64_t next = 0;
	int started = 0, status = 0, p[2];
	pid_t child;

	if (argc < 3 || (fps = atoi(argv[1])) < 1) die("usage: phone-capture FPS COMMAND...");
	sigaction(SIGINT, &sa, NULL); sigaction(SIGTERM, &sa, NULL); sigaction(SIGHUP, &sa, NULL);
	signal(SIGPIPE, SIG_IGN);

	grab_open("DSI-1", 1);
	fresh = malloc(bytes); out = malloc(bytes);

	char size[32];
	snprintf(size, sizeof(size), "%ux%u", W, H);
	for (int i = 2; i < argc; i++) if (!strcmp(argv[i], "%s")) argv[i] = size;
	if (pipe2(p, O_CLOEXEC)) die("pipe");
	if (!(child = fork())) {
		prctl(PR_SET_PDEATHSIG, SIGINT);
		setpgid(0, 0);
		signal(SIGPIPE, SIG_DFL);
		dup2(p[0], 0);
		execvp(argv[2], argv + 2);
		_exit(127);
	}
	close(p[0]); out_fd = p[1];
	fcntl(out_fd, F_SETPIPE_SZ, 1 << 20);

	int64_t took = 0, worst = 0; int count = 0;
	while (!quit) {
		/* One copy at a time, FPS times a second at most, and none while nothing moves. */
		int64_t t = now();
		if (t < next) {
			struct timespec s = { next / 1000000000, next % 1000000000 };
			if (clock_nanosleep(CLOCK_MONOTONIC, TIMER_ABSTIME, &s, NULL)) continue;
			t = next;
		}
		next = t + 1000000000LL / fps;
		if (!grab_copy(0)) continue;

		t = now();
		const uint8_t *m = grab_read(0);
		pthread_mutex_lock(&lock);
		memcpy(fresh, m, bytes); have = 1;
		pthread_mutex_unlock(&lock);
		grab_done(0);
		t = now() - t; took += t; if (t > worst) worst = t; count++;
		if (!started) { started = 1; pthread_create(&thread, NULL, writer, NULL); }
	}
	if (count) fprintf(stderr, "phone-capture: %d pictures, %.1f ms each, worst %.1f ms\n", count, took / 1e6 / count, worst / 1e6);
	if (started) pthread_join(thread, NULL);
	close(out_fd);
	kill(child, SIGINT);
	while (waitpid(child, &status, 0) < 0 && errno == EINTR) ;
	/* ffmpeg says 255 when it was ended by the signal and the file is complete. */
	return started && WIFEXITED(status) && (WEXITSTATUS(status) == 0 || WEXITSTATUS(status) == 255) ? 0 : 1;
}
