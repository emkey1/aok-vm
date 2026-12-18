// sockbw [SNDBUF RCVBUF] -- frames of 4 MB through an AF_UNIX stream socketpair, writer and reader threads,
// as spice-server and the client move a bitmap: frames a second, with the buffers as given (0: default).
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/socket.h>
#include <sys/time.h>
#include <unistd.h>
#define FRAME (1280 * 800 * 4)
static int fds[2]; static int frames = 200; static long reads;
static void *reader(void *a) {
    char *b = malloc(4 << 20); long left = (long)FRAME * frames;
    while (left > 0) { ssize_t n = read(fds[1], b, 4 << 20); if (n <= 0) break; left -= n; reads++; }
    return NULL;
}
int main(int c, char **v) {
    socketpair(AF_UNIX, SOCK_STREAM, 0, fds);
    int s = c > 1 ? atoi(v[1]) : 0, r = c > 2 ? atoi(v[2]) : 0;
    if (s) setsockopt(fds[0], SOL_SOCKET, SO_SNDBUF, &s, sizeof s);
    if (r) setsockopt(fds[1], SOL_SOCKET, SO_RCVBUF, &r, sizeof r);
    socklen_t l = sizeof s; getsockopt(fds[0], SOL_SOCKET, SO_SNDBUF, &s, &l); getsockopt(fds[1], SOL_SOCKET, SO_RCVBUF, &r, &l);
    char *f = calloc(1, FRAME); pthread_t t; struct timeval a, b;
    gettimeofday(&a, NULL); pthread_create(&t, NULL, reader, NULL);
    for (int i = 0; i < frames; i++) { long o = 0; while (o < FRAME) { ssize_t n = write(fds[0], f + o, FRAME - o); if (n <= 0) return 1; o += n; } }
    pthread_join(t, NULL); gettimeofday(&b, NULL);
    double sec = b.tv_sec - a.tv_sec + (b.tv_usec - a.tv_usec) / 1e6;
    printf("sndbuf %d rcvbuf %d: %.0f frames/s, %.0f MB/s, %.0f reads a frame\n", s, r, frames / sec, frames * (FRAME / 1e6) / sec, (double)reads / frames);
}
