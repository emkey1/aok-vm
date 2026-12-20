/*
 * dispctl -- a test tool for the VirtioGPU driver, run inside Mac OS X 10.4/10.5.
 *   dispctl list                 displays, their bounds, current and available modes
 *   dispctl mode N W H           switch display N to the W x H 32-bit mode
 *   dispctl main N               make display N the main one (menu bar) by moving it to 0,0
 *   dispctl warp X Y             move the pointer to global X,Y
 *   dispctl fill N SECONDS       redraw display N full-screen repeatedly; prints frames/s
 *   dispctl set KEY NUMBER       set a VirtioGPU driver property (as root), e.g. VirtioGPURefreshHz
 * Build: gcc -framework ApplicationServices -framework IOKit -o dispctl dispctl.c
 */
#include <ApplicationServices/ApplicationServices.h>
#include <IOKit/IOKitLib.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/time.h>

static long num(CFDictionaryRef d, CFStringRef k)
{
    long v = 0;
    CFNumberRef n = CFDictionaryGetValue(d, k);
    if (n) CFNumberGetValue(n, kCFNumberLongType, &v);
    return v;
}

static CGDirectDisplayID disp(int i)
{
    CGDirectDisplayID ids[16];
    CGDisplayCount n = 0;
    CGGetActiveDisplayList(16, ids, &n);
    if (i < 0 || i >= (int) n) { fprintf(stderr, "no display %d\n", i); exit(1); }
    return ids[i];
}

static double now(void)
{
    struct timeval tv;
    gettimeofday(&tv, 0);
    return tv.tv_sec + tv.tv_usec / 1e6;
}

int main(int argc, char ** argv)
{
    if (argc < 2) { fprintf(stderr, "usage: dispctl list|mode|main|warp|fill ...\n"); return 2; }
    if (!strcmp(argv[1], "list")) {
        CGDirectDisplayID ids[16];
        CGDisplayCount n = 0;
        CGGetActiveDisplayList(16, ids, &n);
        for (CGDisplayCount i = 0; i < n; i++) {
            CGRect b = CGDisplayBounds(ids[i]);
            printf("display %u id %p%s: %.0fx%.0f at %.0f,%.0f, %ld bpp, rowbytes %ld, vendor 0x%x model 0x%x %s\n",
                   i, ids[i], CGDisplayIsMain(ids[i]) ? " (main)" : "", b.size.width, b.size.height,
                   b.origin.x, b.origin.y, (long) CGDisplayBitsPerPixel(ids[i]), (long) CGDisplayBytesPerRow(ids[i]),
                   CGDisplayVendorNumber(ids[i]), CGDisplayModelNumber(ids[i]), "");
            CFArrayRef modes = CGDisplayAvailableModes(ids[i]);
            printf("  modes:");
            for (CFIndex m = 0; modes && m < CFArrayGetCount(modes); m++) {
                CFDictionaryRef d = CFArrayGetValueAtIndex(modes, m);
                printf(" %ldx%ld@%ld", num(d, kCGDisplayWidth), num(d, kCGDisplayHeight), num(d, kCGDisplayBitsPerPixel));
            }
            printf("\n");
        }
        printf("cursor drawn in framebuffer: %d\n", (int) CGCursorIsDrawnInFramebuffer());
        return 0;
    }
    if (!strcmp(argv[1], "mode") && argc == 5) {
        CGDirectDisplayID id = disp(atoi(argv[2]));
        boolean_t exact = 0;
        CFDictionaryRef m = CGDisplayBestModeForParameters(id, 32, atoi(argv[3]), atoi(argv[4]), &exact);
        if (!m || !exact) { fprintf(stderr, "no exact mode\n"); return 1; }
        CGDisplayConfigRef c;
        CGBeginDisplayConfiguration(&c);
        CGConfigureDisplayMode(c, id, m);
        CGError e = CGCompleteDisplayConfiguration(c, kCGConfigurePermanently);
        printf("switch: %d\n", e);
        return e != 0;
    }
    if (!strcmp(argv[1], "main") && argc == 3) {
        CGDirectDisplayID id = disp(atoi(argv[2]));
        CGRect b = CGDisplayBounds(id);
        CGDirectDisplayID ids[16];
        CGDisplayCount n = 0;
        CGGetActiveDisplayList(16, ids, &n);
        CGDisplayConfigRef c;
        CGBeginDisplayConfiguration(&c);
        for (CGDisplayCount i = 0; i < n; i++) {
            CGRect o = CGDisplayBounds(ids[i]);
            CGConfigureDisplayOrigin(c, ids[i], (int) (o.origin.x - b.origin.x), (int) (o.origin.y - b.origin.y));
        }
        CGError e = CGCompleteDisplayConfiguration(c, kCGConfigurePermanently);
        printf("main: %d\n", e);
        return e != 0;
    }
    if (!strcmp(argv[1], "warp") && argc == 4) {
        CGPoint p = { atof(argv[2]), atof(argv[3]) };
        CGError e = CGWarpMouseCursorPosition(p);
        printf("warp: %d\n", e);
        return e != 0;
    }
    if (!strcmp(argv[1], "fill") && argc == 4) {
        /* Draws into the framebuffer directly (CGDisplayBaseAddress) without capturing the
         * display: a raw measure of the guest-side cost of a full-screen redraw. */
        CGDirectDisplayID id = disp(atoi(argv[2]));
        double secs = atof(argv[3]);
        unsigned char * base = CGDisplayBaseAddress(id);
        size_t rb = CGDisplayBytesPerRow(id), h = CGDisplayPixelsHigh(id), w = CGDisplayPixelsWide(id);
        if (!base) { fprintf(stderr, "no base address\n"); return 1; }
        double t0 = now();
        long frames = 0;
        while (now() - t0 < secs) {
            UInt32 c = (frames & 1) ? 0x00ff4020 : 0x002040ff;
            for (size_t y = 0; y < h; y++) {
                UInt32 * row = (UInt32 *) (base + y * rb);
                for (size_t x = 0; x < w; x++) row[x] = c;
            }
            frames++;
        }
        printf("fill: %ld frames in %.1f s = %.2f frames/s (%zux%zu)\n", frames, now() - t0, frames / (now() - t0), w, h);
        return 0;
    }
    if (!strcmp(argv[1], "set") && argc == 4) {
        io_service_t s = IOServiceGetMatchingService(kIOMasterPortDefault, IOServiceMatching("org_aokvm_VirtioGPU"));
        if (!s) { fprintf(stderr, "no VirtioGPU\n"); return 1; }
        long v = atol(argv[3]);
        CFStringRef k = CFStringCreateWithCString(0, argv[2], kCFStringEncodingUTF8);
        CFNumberRef n = CFNumberCreate(0, kCFNumberLongType, &v);
        kern_return_t r = IORegistryEntrySetCFProperty(s, k, n);
        printf("set %s = %ld: 0x%x\n", argv[2], v, r);
        return r != 0;
    }
    fprintf(stderr, "bad arguments\n");
    return 2;
}
