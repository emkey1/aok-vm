/* AOKVirtioGA.c -- a 2D blit engine (IOGraphicsAccelerator CFPlugIn) for the VirtioGPU display.
 *
 * CoreGraphics composites a display with GL only once IOKit's IOPSAllocateBlitEngine has found
 * one of these for the framebuffer (the kext names it in IOCFPlugInTypes). The blits are done
 * in software, straight into the framebuffer: the kext's whole buffer (memory type 0 of the
 * accelerator's private client type 0x100, VirtioGPUBufferClient), with the stride the kext
 * publishes as
 * VirtioGPURowBytes. The kext's refresh timer sends the buffer to the host.
 *
 * IOPSAllocateBlitEngine (Tiger and Leopard IOKit) needs: SetDestination(0, 0) and
 * GetBlitter for (CopyRects, Default) and (Rects, Solid). Fill calls the blitter with
 * (Rects, Solid|DestFramebuffer, IOBlitRectangles *, colour), copy with an
 * IOBlitCopyRectangles. Anything else is answered kIOReturnUnsupported.
 *
 * cc -std=gnu99 -O2 -bundle -o AOKVirtioGA AOKVirtioGA.c -framework IOKit -framework CoreFoundation
 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdarg.h>
#include <unistd.h>
#include <CoreFoundation/CoreFoundation.h>
#include <CoreFoundation/CFPlugInCOM.h>
#include <IOKit/IOKitLib.h>
#include <IOKit/IOCFPlugIn.h>
#include <IOKit/graphics/IOGraphicsInterface.h>
#include <IOKit/graphics/IOGraphicsTypes.h>
#include <IOKit/graphics/IOFramebufferShared.h>

#define FACTORY_UUID "AD5950C0-E22C-4D35-A7DE-8A458AAC10C1"

typedef struct {
    IOGraphicsAcceleratorInterface *vt;
    UInt32 refs;
    CFUUIDRef factory;
    io_connect_t conn;
    UInt8 *base;
    UInt32 size, rowBytes;
    UInt32 nfill, ncopy, nother;
} GA;

static FILE *galog;
static void say(const char *fmt, ...)
{
    if (!galog) {
        char p[64];
        snprintf(p, sizeof p, "/tmp/aokga-%d.log", getpid());
        galog = fopen(p, "a");
        if (!galog) return;
        setvbuf(galog, 0, _IOLBF, 0);
    }
    va_list ap; va_start(ap, fmt); vfprintf(galog, fmt, ap); va_end(ap);
}

static int inside(GA *g, SInt32 x, SInt32 y, SInt32 w, SInt32 h)
{
    return g->base && x >= 0 && y >= 0 && w > 0 && h > 0 && (UInt32) x + w <= g->rowBytes / 4
        && (UInt64) (y + h - 1) * g->rowBytes + (UInt64) (x + w) * 4 <= g->size;
}

static IOReturn fill(void *p, IOOptionBits opt, IOBlitType type, IOBlitSourceType st, IOBlitOperation *op, void *src)
{
    GA *g = p;
    IOBlitRectangles *r = (IOBlitRectangles *) op;
    UInt32 colour = (UInt32) src, verb = type & kIOBlitTypeOperationMask;
    if ((type & kIOBlitTypeVerbMask) != kIOBlitTypeRects) return kIOReturnUnsupported;
    for (UInt32 i = 0; i < r->count; i++) {
        IOBlitRectangle *b = &r->rects[i];
        if (!inside(g, b->x, b->y, b->width, b->height)) continue;
        for (SInt32 y = 0; y < b->height; y++) {
            UInt32 *row = (UInt32 *) (g->base + (b->y + y) * g->rowBytes) + b->x;
            if (verb == kIOBlitXorOperation)
                for (SInt32 x = 0; x < b->width; x++) row[x] ^= colour;
            else
                for (SInt32 x = 0; x < b->width; x++) row[x] = colour;
        }
    }
    if (g->nfill++ < 8) say("fill type %x src %x colour %08x count %u first %d,%d %dx%d\n", (unsigned) type, (unsigned) st,
        (unsigned) colour, (unsigned) r->count, (int) r->rects[0].x, (int) r->rects[0].y, (int) r->rects[0].width, (int) r->rects[0].height);
    return kIOReturnSuccess;
}

static IOReturn copy(void *p, IOOptionBits opt, IOBlitType type, IOBlitSourceType st, IOBlitOperation *op, void *src)
{
    GA *g = p;
    IOBlitCopyRectangles *r = (IOBlitCopyRectangles *) op;
    if ((type & kIOBlitTypeVerbMask) != kIOBlitTypeCopyRects) return kIOReturnUnsupported;
    for (UInt32 i = 0; i < r->count; i++) {
        IOBlitCopyRectangle *b = &r->rects[i];
        if (!inside(g, b->x, b->y, b->width, b->height) || !inside(g, b->sourceX, b->sourceY, b->width, b->height)) continue;
        UInt32 n = b->width * 4;
        if (b->y > b->sourceY)          /* moving down: copy the bottom row first */
            for (SInt32 y = b->height - 1; y >= 0; y--)
                memmove(g->base + (b->y + y) * g->rowBytes + b->x * 4, g->base + (b->sourceY + y) * g->rowBytes + b->sourceX * 4, n);
        else
            for (SInt32 y = 0; y < b->height; y++)
                memmove(g->base + (b->y + y) * g->rowBytes + b->x * 4, g->base + (b->sourceY + y) * g->rowBytes + b->sourceX * 4, n);
    }
    if (g->ncopy++ < 8) say("copy type %x src %x count %u first %d,%d -> %d,%d %dx%d\n", (unsigned) type, (unsigned) st, (unsigned) r->count,
        (int) r->rects[0].sourceX, (int) r->rects[0].sourceY, (int) r->rects[0].x, (int) r->rects[0].y, (int) r->rects[0].width, (int) r->rects[0].height);
    return kIOReturnSuccess;
}

/* IUnknown */
static HRESULT queryInterface(void *p, REFIID iid, LPVOID *out)
{
    GA *g = p;
    CFUUIDRef u = CFUUIDCreateFromUUIDBytes(NULL, iid);
    int ok = CFEqual(u, IUnknownUUID) || CFEqual(u, kIOCFPlugInInterfaceID) || CFEqual(u, kIOGraphicsAcceleratorInterfaceID);
    CFRelease(u);
    if (!ok) { *out = 0; return E_NOINTERFACE; }
    g->refs++;
    *out = g;
    return S_OK;
}
static ULONG addRef(void *p) { return ++((GA *) p)->refs; }
static ULONG release(void *p)
{
    GA *g = p;
    if (--g->refs) return g->refs;
    say("release: %u fills, %u copies, %u other\n", (unsigned) g->nfill, (unsigned) g->ncopy, (unsigned) g->nother);
    if (g->conn) IOServiceClose(g->conn);
    CFPlugInRemoveInstanceForFactory(g->factory);
    CFRelease(g->factory);
    free(g);
    return 0;
}

/* IOCFPlugIn */
static IOReturn probe(void *p, CFDictionaryRef props, io_service_t svc, SInt32 *order) { *order = 0; return kIOReturnSuccess; }
static IOReturn start(void *p, CFDictionaryRef props, io_service_t svc)
{
    GA *g = p;
    /* the buffer, memory type 0 of the kext's accelerator (VirtioGPUBufferClient): the
     * framebuffer's server connection is the WindowServer's alone, its shared one maps no VRAM */
    io_service_t accel = 0;
    UInt32 index = 0;
    vm_address_t a = 0; vm_size_t sz = 0;
    kern_return_t kr = IOAccelFindAccelerator(svc, &accel, &index);
    if (kr == KERN_SUCCESS) {
        kr = IOServiceOpen(accel, mach_task_self(), 0x100 /* kVirtioGPUBufferClientType */, &g->conn);
        IOObjectRelease(accel);
    }
    if (kr == KERN_SUCCESS)
        kr = IOConnectMapMemory(g->conn, 0, mach_task_self(), &a, &sz, kIOMapAnywhere);
    CFNumberRef n = IORegistryEntryCreateCFProperty(svc, CFSTR("VirtioGPURowBytes"), NULL, 0);
    SInt32 rb = 0;
    if (n) { CFNumberGetValue(n, kCFNumberSInt32Type, &rb); CFRelease(n); }
    say("start: service %x, map %x at %lx size %lx, rowBytes %d\n", svc, kr, (unsigned long) a, (unsigned long) sz, (int) rb);
    if (kr != KERN_SUCCESS || rb <= 0) return kIOReturnNoDevice;
    g->base = (UInt8 *) a; g->size = sz; g->rowBytes = rb;
    return kIOReturnSuccess;
}
static IOReturn stop(void *p) { return kIOReturnSuccess; }

/* IOGraphicsAccelerator */
static IOReturn reset(void *p, IOOptionBits o) { return kIOReturnSuccess; }
static IOReturn copyCaps(void *p, FourCharCode sel, CFTypeRef *caps) { ((GA *) p)->nother++; return kIOReturnUnsupported; }
static IOReturn getBlitProc(void *p, IOOptionBits o, IOBlitType t, IOBlitSourceDestType s, IOBlitProcPtr *proc) { return kIOReturnUnsupported; }
static IOReturn flush(void *p, IOOptionBits o) { return kIOReturnSuccess; }
static IOReturn waitForCompletion(void *p, IOOptionBits o, IOBlitCompletionToken t) { return kIOReturnSuccess; }
static IOReturn synchronize(void *p, UInt32 o, UInt32 x, UInt32 y, UInt32 w, UInt32 h) { return kIOReturnSuccess; }
static IOReturn beamPosition(void *p, IOOptionBits o, SInt32 *pos) { *pos = 0; return kIOReturnSuccess; }
static IOReturn allocSurface(void *p, IOOptionBits o, IOBlitSurface *s, void *id) { ((GA *) p)->nother++; return kIOReturnUnsupported; }
static IOReturn freeSurface(void *p, IOOptionBits o, IOBlitSurface *s) { return kIOReturnUnsupported; }
static IOReturn lockSurface(void *p, IOOptionBits o, IOBlitSurface *s, vm_address_t *a) { return kIOReturnUnsupported; }
static IOReturn unlockSurface(void *p, IOOptionBits o, IOBlitSurface *s, IOOptionBits *f) { return kIOReturnUnsupported; }
static IOReturn swapSurface(void *p, IOOptionBits o, IOBlitSurface *s, IOOptionBits *f) { return kIOReturnUnsupported; }
static IOReturn setDestination(void *p, IOOptionBits o, IOBlitSurface *s)
{
    return o == kIOBlitFramebufferDestination ? kIOReturnSuccess : kIOReturnUnsupported;
}
static IOReturn getBlitter(void *p, IOOptionBits o, IOBlitType t, IOBlitSourceType s, IOBlitterPtr *b)
{
    IOBlitterPtr f = 0;
    if (t == kIOBlitTypeRects && s == kIOBlitSourceSolid) f = fill;
    else if (t == kIOBlitTypeCopyRects && (s == kIOBlitSourceDefault || s == kIOBlitSourceFramebuffer)) f = copy;
    say("getBlitter type %x source %x: %s\n", (unsigned) t, (unsigned) s, f == fill ? "fill" : f == copy ? "copy" : "unsupported");
    *b = f;
    return f ? kIOReturnSuccess : kIOReturnUnsupported;
}
static IOReturn waitComplete(void *p, IOOptionBits o) { return kIOReturnSuccess; }

static IOGraphicsAcceleratorInterface vtable = {
    NULL, queryInterface, addRef, release,
    kCurrentGraphicsInterfaceVersion, kCurrentGraphicsInterfaceRevision, probe, start, stop,
    reset, copyCaps, getBlitProc, flush, waitForCompletion, synchronize, beamPosition,
    allocSurface, freeSurface, lockSurface, unlockSurface, swapSurface, setDestination,
    getBlitter, waitComplete,
};

/* the factory named in Info.plist's CFPlugInFactories */
void *AOKVirtioGAFactory(CFAllocatorRef alloc, CFUUIDRef type)
{
    CFUUIDRef want = CFUUIDGetConstantUUIDWithBytes(NULL, 0xAC, 0xCF, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
                                                    0x00, 0x00, 0x00, 0x0a, 0x27, 0x89, 0x90, 0x4e);
    if (!CFEqual(type, want)) return NULL;
    GA *g = calloc(1, sizeof *g);
    if (!g) return NULL;
    g->vt = &vtable;
    g->refs = 1;
    g->factory = CFUUIDCreateFromString(NULL, CFSTR(FACTORY_UUID));
    CFPlugInAddInstanceForFactory(g->factory);
    say("factory: new blit engine\n");
    return g;
}
