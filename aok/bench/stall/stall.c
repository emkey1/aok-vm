// Test only: stalls QEMU's main loop for STALL_SECONDS right after it has sent the QMP greeting, as a busy
// host or a slow device would. Loaded into the unmodified app with DYLD_INSERT_LIBRARIES.
#include <sys/socket.h>
#include <sys/uio.h>
#include <unistd.h>
#include <stdlib.h>
#include <string.h>
#include <stdio.h>
#include <stdatomic.h>
#include <os/log.h>
static atomic_int done;
static int has(const void *p, size_t n, const char *w) { return p && n && memmem(p, n, w, strlen(w)) != NULL; }
static int greets(const struct iovec *v, int c) {
    const char *w = getenv("STALL_AT"); if (!w || !*w) w = "{\"QMP\"";
    for (int i = 0; i < c; i++) if (has(v[i].iov_base, v[i].iov_len, w)) return 1;
    return 0;
}
#include <mach/mach.h>
extern mach_port_t qemu_main;
extern void drive(void);
static void stall(const char *how) {
    if (atomic_exchange(&done, 1)) return;
    int s = atoi(getenv("STALL_SECONDS") ?: "0");
    fprintf(stderr, "STALL: %d s after %s\n", s, how);
    qemu_main = mach_thread_self();
    drive();
    for (int i = 0; i < s * 10; i++) usleep(100000);
    fprintf(stderr, "STALL: over\n");
}
static ssize_t my_writev(int f, const struct iovec *v, int c) { int g = greets(v, c); ssize_t r = writev(f, v, c); if (g && r > 0) stall("writev"); return r; }
static ssize_t my_write(int f, const void *b, size_t n) { struct iovec v = {(void *)b, n}; int g = f > 2 && greets(&v, 1); ssize_t r = write(f, b, n); if (g && r > 0) stall("write"); return r; }
static ssize_t my_sendmsg(int f, const struct msghdr *m, int fl) { int g = greets(m->msg_iov, (int)m->msg_iovlen); ssize_t r = sendmsg(f, m, fl); if (g && r > 0) stall("sendmsg"); return r; }
#define I(a, b) __attribute__((used, section("__DATA,__interpose"))) static struct { const void *n, *o; } i_##b = { (const void *)a, (const void *)b };
I(my_writev, writev) I(my_write, write) I(my_sendmsg, sendmsg)
