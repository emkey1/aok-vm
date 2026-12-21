/* dbgopt [HEX]: read, or set, WindowServer's debug option flags (CGSSetDebugOptions) */
#include <ApplicationServices/ApplicationServices.h>
#include <stdio.h>
#include <stdlib.h>
extern CGError CGSSetDebugOptions(int);
extern CGError CGSGetDebugOptions(int *);
int main(int argc, char **argv) {
    int v = 0;
    CGError e = CGSGetDebugOptions(&v);
    printf("debug options 0x%x (err %d)\n", v, e);
    if (argc > 1) {
        e = CGSSetDebugOptions((int)strtoul(argv[1], 0, 16));
        CGSGetDebugOptions(&v);
        printf("set: err %d, now 0x%x\n", e, v);
    }
    return 0;
}
