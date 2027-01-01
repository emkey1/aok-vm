// Null DS and ES in 32-bit code: a load or store through one is #GP(0)
// (SIGSEGV, SI_KERNEL), whichever address; what does not go through it is
// not: LEA, the stack, a CS: or other override, and a rep with a count of 0,
// also when an access that does fault comes right after it. Loaded again, it
// works again.
#define _GNU_SOURCE
#include <setjmp.h>
#include <signal.h>
#include <stdio.h>
#include <string.h>

static int fails, checks;
#define CHECK(cond, ...) do { checks++; if (!(cond)) { fails++; printf("FAIL: " __VA_ARGS__); printf("\n"); } } while (0)

static sigjmp_buf jb;
static volatile int got_sig, got_code;
static void on_sig(int sig, siginfo_t *si, void *uc) {
    (void) uc;
    got_sig = sig;
    got_code = si->si_code;
    siglongjmp(jb, 1);          // (the kernel gave the handler its DS and ES back)
}

static unsigned mem[4] = {0x11223344, 2, 3, 4};

// SEG null, then INSN with %esi and %edi at mem, %ecx = CX; the segment back after it; %eax is the result
#define RUN(seg, cx, insn) ({ unsigned r_ = 0, c_ = (cx), s_ = (unsigned) mem, d_ = (unsigned) mem; \
    got_sig = got_code = 0; \
    if (sigsetjmp(jb, 1) == 0) \
        __asm__ volatile("push %%" seg "\n push $0\n pop %%" seg "\n" insn "\n pop %%" seg "\n" \
                         : "+a"(r_), "+c"(c_), "+S"(s_), "+D"(d_) :: "edx", "memory", "cc"); \
    r_; })
#define FAULTS(what, seg, cx, insn) do { RUN(seg, cx, insn); \
    CHECK(got_sig == SIGSEGV && got_code == SI_KERNEL, "%s: signal %d code %d", what, got_sig, got_code); } while (0)
#define WORKS(what, seg, cx, want, insn) do { unsigned r = RUN(seg, cx, insn); \
    CHECK(got_sig == 0 && r == (want), "%s: signal %d, %x", what, got_sig, r); } while (0)

int main(void) {
    struct sigaction sa;
    memset(&sa, 0, sizeof sa);
    sa.sa_sigaction = on_sig;
    sa.sa_flags = SA_SIGINFO | SA_NODEFER;
    sigaction(SIGSEGV, &sa, NULL);

    FAULTS("ds load", "ds", 0, "mov (%%esi), %%eax");
    FAULTS("ds store", "ds", 0, "mov %%eax, (%%esi)");
    FAULTS("ds add to memory", "ds", 0, "addl $1, (%%esi)");
    FAULTS("ds byte", "ds", 0, "movzbl (%%esi), %%eax");
    FAULTS("ds absolute", "ds", 0, ".byte 0xa1\n .long 0x1000");
    FAULTS("ds sse", "ds", 0, "movups (%%esi), %%xmm0");
    FAULTS("ds x87", "ds", 0, "fildl (%%esi)");
    FAULTS("ds lods", "ds", 0, "lodsl");
    FAULTS("ds rep movs", "ds", 1, "rep movsl");
    FAULTS("es stos", "es", 0, "stosl");
    FAULTS("es movs", "es", 0, "movsl");
    FAULTS("es: override", "es", 0, "mov %%es:(%%esi), %%eax");
    FAULTS("ds load after an empty rep", "ds", 0, "rep lodsl\n mov (%%esi), %%eax");
    FAULTS("es stos after an empty rep", "es", 0, "rep stosl\n stosl");
    FAULTS("ds null again after a good load", "ds", 0,
           "push %%ss\n pop %%ds\n mov (%%esi), %%eax\n push $0\n pop %%ds\n mov (%%esi), %%eax");

    WORKS("ds lea", "ds", 0, (unsigned) mem + 4, "lea 4(%%esi), %%eax");
    WORKS("ds null, the stack", "ds", 0, 5, "push $5\n pop %%eax");
    WORKS("ds null, ss:", "ds", 0, 0x11223344, "mov %%ss:(%%esi), %%eax");
    WORKS("ds null, es:", "ds", 0, 0x11223344, "mov %%es:(%%esi), %%eax");
    WORKS("ds null, cs:", "ds", 0, 0x11223344, "mov %%cs:(%%esi), %%eax");
    WORKS("es null, ds", "es", 0, 0x11223344, "mov (%%esi), %%eax");
    WORKS("es null, lods", "es", 0, 0x11223344, "lodsl");
    WORKS("ds null, empty rep lods", "ds", 0, 0, "rep lodsl");
    WORKS("es null, empty rep stos", "es", 0, 0, "rep stosl");
    WORKS("ds loaded again", "ds", 0, 0x11223344, "push %%ss\n pop %%ds\n mov (%%esi), %%eax");

    printf("null_data_seg: %s (%d checks, %d failures)\n", fails ? "FAIL" : "PASS", checks, fails);
    return fails != 0;
}
