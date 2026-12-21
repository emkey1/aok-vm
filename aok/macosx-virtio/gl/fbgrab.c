/* fbgrab.c FILE -- the framebuffer's pixels as the display shows them without the GPU: width, height, then
 * rows of native ARGB (the format of the plugin's /tmp/aokgld-grab.raw). cc -std=gnu99 -o fbgrab fbgrab.c -framework IOKit -framework ApplicationServices */
#include <stdio.h>
#include <IOKit/IOKitLib.h>
#include <ApplicationServices/ApplicationServices.h>
int main(int argc, char **argv)
{
    unsigned w = CGDisplayPixelsWide(CGMainDisplayID()), h = CGDisplayPixelsHigh(CGMainDisplayID()), rb = 0;
    io_connect_t c; vm_address_t at = 0; vm_size_t size = 0; io_service_t p = 0;
    io_service_t s = IOServiceGetMatchingService(kIOMasterPortDefault, IOServiceMatching("org_aokvm_VirtioGPUAccel"));
    if (argc != 2 || !s || IOServiceOpen(s, mach_task_self(), 0x100, &c) || IOConnectMapMemory(c, 0, mach_task_self(), &at, &size, kIOMapAnywhere)) { printf("no framebuffer\n"); return 1; }
    IORegistryEntryGetParentEntry(s, kIOServicePlane, &p);
    CFNumberRef n = IORegistryEntryCreateCFProperty(p, CFSTR("VirtioGPURowBytes"), NULL, 0);
    if (!n) return 1;
    CFNumberGetValue(n, kCFNumberSInt32Type, &rb);
    FILE *f = fopen(argv[1], "w"); if (!f) return 1;
    fwrite(&w, 4, 1, f); fwrite(&h, 4, 1, f);
    for (unsigned y = 0; y < h; y++) fwrite((char *)at + y * rb, 4, w, f);
    fclose(f); printf("%ux%u\n", w, h);
    return 0;
}
