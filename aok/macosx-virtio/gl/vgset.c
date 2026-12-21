/* vgset KEY NUMBER -- set a number property on the VirtioGPU framebuffer (its setProperties) */
#include <stdio.h>
#include <stdlib.h>
#include <IOKit/IOKitLib.h>
#include <CoreFoundation/CoreFoundation.h>
int main(int argc, char **argv)
{
    if (argc != 3) { fprintf(stderr, "usage: vgset KEY NUMBER\n"); return 2; }
    io_service_t s = IOServiceGetMatchingService(kIOMasterPortDefault, IOServiceMatching("org_aokvm_VirtioGPU"));
    if (!s) { fprintf(stderr, "no VirtioGPU\n"); return 1; }
    int v = atoi(argv[2]);
    CFStringRef k = CFStringCreateWithCString(0, argv[1], kCFStringEncodingUTF8);
    CFNumberRef n = CFNumberCreate(0, kCFNumberIntType, &v);
    kern_return_t r = IORegistryEntrySetCFProperty(s, k, n);
    printf("set %s=%d: 0x%x\n", argv[1], v, r);
    return r != 0;
}
