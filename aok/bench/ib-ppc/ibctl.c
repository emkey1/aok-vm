// ibctl r|p SECS: indirect calls through a table, targets random (r) or a fixed cycle of period 1 (p)
#include <stdio.h>
#include <stdlib.h>
#include <time.h>
static volatile unsigned long sink;
#define F(n) __attribute__((noinline)) static void f##n(void) { sink += n; }
F(0) F(1) F(2) F(3) F(4) F(5) F(6) F(7) F(8) F(9) F(10) F(11) F(12) F(13) F(14) F(15)
static void (*tab[16])(void) = {f0,f1,f2,f3,f4,f5,f6,f7,f8,f9,f10,f11,f12,f13,f14,f15};
int main(int c, char **v) {
    int rnd = v[1][0] == 'r'; double secs = atof(v[2]);
    static unsigned char seq[1 << 20]; unsigned x = 12345;
    for (int i = 0; i < (1 << 20); i++) { x = x * 1103515245 + 12345; seq[i] = rnd ? (x >> 16) & 15 : 3; }
    time_t t0 = time(0); unsigned long n = 0;
    while (time(0) - t0 < secs) for (int i = 0; i < (1 << 20); i++, n++) tab[seq[i]]();
    printf("%s %lu calls\n", v[1], n);
}
