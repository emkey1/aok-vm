/* modeflip: switch every display that has another mode to it and back (forces a WindowServer reconfigure) */
#include <ApplicationServices/ApplicationServices.h>
#include <stdio.h>
int main(void) {
    CGDirectDisplayID d[8]; CGDisplayCount n = 0;
    CGGetActiveDisplayList(8, d, &n);
    for (CGDisplayCount i = 0; i < n; i++) {
        CFDictionaryRef cur = CGDisplayCurrentMode(d[i]);
        CFArrayRef all = CGDisplayAvailableModes(d[i]);
        long cw = CGDisplayPixelsWide(d[i]);
        printf("display %x: %ld modes, %ldx%ld\n", d[i], (long)CFArrayGetCount(all), cw, (long)CGDisplayPixelsHigh(d[i]));
        for (CFIndex k = 0; k < CFArrayGetCount(all); k++) {
            CFDictionaryRef m = CFArrayGetValueAtIndex(all, k);
            long w = 0; CFNumberGetValue(CFDictionaryGetValue(m, kCGDisplayWidth), kCFNumberLongType, &w);
            if (w != cw && w >= 640) {
                printf("  switch to %ld wide: %d\n", w, CGDisplaySwitchToMode(d[i], m));
                sleep(3);
                printf("  back: %d\n", CGDisplaySwitchToMode(d[i], cur));
                sleep(3);
                break;
            }
        }
    }
    return 0;
}
