/*
 * virgl3d.c -- does virgl work from big-endian Mac OS X? Talks to VirtioGPU.kext's context
 * client (VirtioGPU3D.h) with no GL library in between: clears a render target on the
 * host's GPU, copies textures there, and reads every pixel back.
 *   gcc -std=gnu99 -I../VirtioGPU -o virgl3d virgl3d.c -framework IOKit -framework CoreFoundation
 */
#include <stdio.h>
#include <string.h>
#include <stdint.h>
#include <sys/time.h>
#include <IOKit/IOKitLib.h>
#include <libkern/OSByteOrder.h>
typedef struct VGPU3DInfo VGPU3DInfo; typedef struct VGPU3DCreate VGPU3DCreate;
typedef struct VGPU3DResource VGPU3DResource; typedef struct VGPU3DTransfer VGPU3DTransfer;
#include "VirtioGPU3D.h"

enum { CREATE_OBJECT = 1, SET_FRAMEBUFFER = 5, CLEAR = 7, COPY_REGION = 17, OBJ_SURFACE = 8 };
enum { FMT_BGRA = 1, FMT_ARGB = 3, FMT_XRGB = 4, FMT_RGBA = 67 };   /* named by bytes in memory */
enum { W = 200, H = 120 };

static io_connect_t c;
static UInt32 * cmd; static int n, fails;
static void put(UInt32 v) { OSWriteLittleInt32(cmd, 4 * n, v); n++; }
static void putf(float f) { union { float f; UInt32 u; } v; v.f = f; put(v.u); }
static void head(int op, int obj, int len) { put(op | obj << 8 | len << 16); }
static kern_return_t submit(int wait) { kern_return_t r = IOConnectMethodScalarIScalarO(c, kVGPU3DSubmit, 2, 0, n * 4, wait); n = 0; return r; }
static double now(void) { struct timeval t; gettimeofday(&t, 0); return t.tv_sec + t.tv_usec / 1e6; }
static void check(const char * what, int ok) { printf("%s  %s\n", ok ? "PASS" : "FAIL", what); if (!ok) fails++; }

static UInt32 make(UInt32 fmt, UInt32 ** mem)
{
    VGPU3DCreate a = { 2, fmt, (1 << 1) | (1 << 3), W, H, 1, 1, 0, 0, 0, W * H * 4 };
    VGPU3DResource o = { 0, 0 };
    IOByteCount len = sizeof(o);
    kern_return_t r = IOConnectMethodStructureIStructureO(c, kVGPU3DCreate, sizeof(a), &len, &a, &o);
    vm_address_t at = 0; vm_size_t size = 0;
    if (!r) r = IOConnectMapMemory(c, o.id, mach_task_self(), &at, &size, kIOMapAnywhere);
    if (r) { printf("create format %lu: 0x%x\n", fmt, r); return 0; }
    *mem = (UInt32 *) at;
    return o.id;
}
static kern_return_t xfer(UInt32 id, int from)
{
    VGPU3DTransfer t = { id, from, 0, 0, 0, 0, W, H, 1, 0, W * 4, 0 };
    return IOConnectMethodScalarIStructureI(c, kVGPU3DTransfer, 0, sizeof(t), &t);
}
/* pixels of m that are not want in the bits of mask, allowing 1 of rounding per channel */
static int wrong(UInt32 * m, UInt32 want, UInt32 mask)
{
    int bad = 0;
    for (int i = 0; i < W * H; i++)
        for (int s = 0; s < 32; s += 8) {
            int d = (int) (m[i] >> s & 255) - (int) (want >> s & 255);
            if ((mask >> s & 255) && (d < -1 || d > 1)) { bad++; break; }
        }
    return bad;
}

int main(void)
{
    io_service_t s = IOServiceGetMatchingService(kIOMasterPortDefault, IOServiceMatching("org_aokvm_VirtioGPUAccel"));
    if (!s) { printf("no accelerator (vgset VirtioGPUAccelerator 1)\n"); return 2; }
    kern_return_t r = IOServiceOpen(s, mach_task_self(), kVirtioGPUContextClientType, &c);
    if (r) { printf("no virgl context: 0x%x\n", r); return 2; }
    VGPU3DInfo info; IOByteCount len = sizeof(info);
    r = IOConnectMethodScalarIStructureO(c, kVGPU3DInfo, 0, &len, &info);
    printf("context %lu, virgl capset %lu version %lu, %lu bytes (0x%x)\n", info.context, info.capset, info.capsetVersion, info.capsetBytes, r);
    vm_address_t at = 0; vm_size_t size = 0;
    r = IOConnectMapMemory(c, 0, mach_task_self(), &at, &size, kIOMapAnywhere);
    check("command buffer mapped", !r);
    if (r) return 1;
    cmd = (UInt32 *) at;

    UInt32 *argb, *bgra, *rgba, *xrgb;
    UInt32 a = make(FMT_ARGB, &argb), b = make(FMT_BGRA, &bgra), g = make(FMT_RGBA, &rgba), x = make(FMT_XRGB, &xrgb);
    check("resources made and mapped", a && b && g && x);
    if (!(a && b && g && x)) return 1;

    /* 1. clear on the GPU, one colour whose four channels all differ, in three byte orders */
    UInt32 ids[3] = { a, b, g }, fmts[3] = { FMT_ARGB, FMT_BGRA, FMT_RGBA };
    UInt32 * mem[3] = { argb, bgra, rgba }, want[3] = { 0x40ff8020, 0x2080ff40, 0xff802040 };
    const char * name[3] = { "clear A8R8G8B8 (Mac OS X's own order)", "clear B8G8R8A8", "clear R8G8B8A8" };
    for (int i = 0; i < 3; i++) {
        memset(mem[i], 0x5a, W * H * 4);
        head(CREATE_OBJECT, OBJ_SURFACE, 5); put(100 + i); put(ids[i]); put(fmts[i]); put(0); put(0);
        head(SET_FRAMEBUFFER, 0, 3); put(1); put(0); put(100 + i);
        head(CLEAR, 0, 8); put(1 << 2); putf(1.0f); putf(128 / 255.0f); putf(32 / 255.0f); putf(64 / 255.0f); put(0); put(0); put(0);
        r = submit(1);
        kern_return_t r2 = xfer(ids[i], 1);
        int bad = wrong(mem[i], want[i], 0xffffffff);
        printf("  submit 0x%x, read back 0x%x, first pixel %08lx, want %08lx, wrong %d of %d\n", r, r2, mem[i][0], want[i], bad, W * H);
        check(name[i], !r && !r2 && !bad);
    }

    /* 2. a texture from guest pixels, copied on the GPU to the other byte order: this catches
     * an upload whose mistake the read back would undo */
    for (int i = 0; i < W * H; i++) argb[i] = (i * 2654435761u) ^ i >> 3;
    r = xfer(a, 0);
    head(COPY_REGION, 0, 13); put(b); put(0); put(0); put(0); put(0); put(a); put(0); put(0); put(0); put(0); put(W); put(H); put(1);
    kern_return_t r2 = submit(1);
    memset(bgra, 0, W * H * 4);
    kern_return_t r3 = xfer(b, 1);
    int bad = 0;
    for (int i = 0; i < W * H; i++) bad += OSSwapInt32(bgra[i]) != argb[i];
    printf("  upload 0x%x, copy 0x%x, read back 0x%x, first %08lx from %08lx, wrong %d of %d\n", r, r2, r3, bgra[0], argb[0], bad, W * H);
    check("upload A8R8G8B8, copy on the GPU to B8G8R8A8", !r && !r2 && !r3 && !bad);

    /* 3. X8R8G8B8, the framebuffer's format: colours survive the round trip */
    for (int i = 0; i < W * H; i++) xrgb[i] = argb[i];
    r = xfer(x, 0); memset(xrgb, 0, W * H * 4); r2 = xfer(x, 1);
    bad = 0;
    for (int i = 0; i < W * H; i++) bad += (xrgb[i] ^ argb[i]) << 8 != 0;
    check("X8R8G8B8 up and back", !r && !r2 && !bad);

    /* 4. cost of a small submission */
    double t = now(); int k;
    for (k = 0; k < 200 && now() - t < 5; k++) {
        head(CLEAR, 0, 8); put(1 << 2); putf(0); putf(0); putf(0); putf(0); put(0); put(0); put(0);
        if (submit(0)) break;
    }
    printf("  %d submissions, %.2f ms each\n", k, (now() - t) * 1000 / (k ? k : 1));
    printf("%s\n", fails ? "VIRGL3D FAILED" : "VIRGL3D PASSED");
    IOServiceClose(c);
    return fails != 0;
}
