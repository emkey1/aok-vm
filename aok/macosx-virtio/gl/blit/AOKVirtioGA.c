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
 * IOBlitCopyRectangles. Leopard's CoreGraphics also takes for granted that any accelerated
 * display can fill a surface (Rects, Solid) and copy the screen into one (CopyRegion,
 * Framebuffer), after AllocateSurface and SetDestination(1, surface). It turns each off at the
 * first failure but loses that one update: a window the Dock had pushed up was left torn. So
 * both are done here. A surface is either memory of the client's own or a part of the display,
 * and our GL plugin draws the latter straight on the screen, so that is where the blit goes: into
 * the framebuffer, or, while the host's GPU draws, into its render target (the plugin's
 * aokMoveDisplay). Anything else is answered kIOReturnUnsupported.
 *
 * Waiting for the engine is where a screenshot gets the display's pixels from the GPU (forScreenshot).
 *
 * cc -std=gnu99 -O2 -bundle -o AOKVirtioGA AOKVirtioGA.c -framework IOKit -framework CoreFoundation
 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdarg.h>
#include <unistd.h>
#include <dlfcn.h>
#include <fcntl.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <mach-o/dyld.h>
#include <mach-o/fat.h>
#include <mach-o/loader.h>
#include <mach-o/nlist.h>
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
    UInt32 dest;                        /* the surface drawn to, 0 for the framebuffer */
    UInt32 nfill, ncopy, nregion, nother;
} GA;

/* where a blit goes: x, y is a surface's place on the display, if it is a part of it */
typedef struct {
    UInt8 *base;
    SInt32 x, y, w, h;
    UInt32 rowBytes;
    int display;
} Target;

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

static IOReturn openSurface(GA *g, UInt32 id, Target *t)
{
    int x, y, w, h, rb, addr = 0;
    kern_return_t kr = IOConnectMethodScalarIScalarO(g->conn, 0, 1, 5, id, &x, &y, &w, &h, &rb);
    if (kr != KERN_SUCCESS) return kr;
    t->x = x; t->y = y; t->w = w; t->h = h; t->rowBytes = rb; t->display = 0;
    if (IOConnectMethodScalarIScalarO(g->conn, 2, 1, 1, id, &addr) == KERN_SUCCESS && addr) {
        t->base = (UInt8 *) addr;
        return kIOReturnSuccess;
    }
    if (!inside(g, x, y, w, h)) return kIOReturnUnsupported;
    t->display = 1; t->rowBytes = g->rowBytes;
    t->base = g->base + y * g->rowBytes + x * 4;
    return kIOReturnSuccess;
}

/* A function of the GL plugin, which has the display if the host's GPU draws it. Looked up
 * each time, since GL may load the plugin later than this. */
static void *ofPlugin(const char *function)
{
    for (UInt32 i = _dyld_image_count(); i-- > 0; ) {
        const char *name = _dyld_get_image_name(i);
        if (!name || !strstr(name, "AOKVirtioGLDriver")) continue;
        NSSymbol f = NSLookupSymbolInImage(_dyld_get_image_header(i), function,
                                           NSLOOKUPSYMBOLINIMAGE_OPTION_BIND | NSLOOKUPSYMBOLINIMAGE_OPTION_RETURN_ON_ERROR);
        if (f) return NSAddressOfSymbol(f);
    }
    return 0;
}

/* In the plugin's render target. 0: the framebuffer is what is shown. */
static int moveOnGPU(UInt32 n, const IOAccelBounds *rects, const IOAccelBounds *from, SInt32 x, SInt32 y)
{
    int (*f)(UInt32, const void *, const void *, int, int) = ofPlugin("_aokMoveDisplay");
    return f ? f(n, rects, from, x, y) : 0;
}

/* Is at in the function of this name, exported or not? The library's file tells: in memory Leopard has
 * the exported names only. */
static int inFunction(const void *at, const char *name)
{
    Dl_info d;
    struct stat st;
    int yes = 0, fd = dladdr(at, &d) && d.dli_fname ? open(d.dli_fname, O_RDONLY) : -1;
    if (fd < 0) return 0;
    const char *file = fstat(fd, &st) || st.st_size < 4096 ? MAP_FAILED : mmap(0, st.st_size, PROT_READ, MAP_PRIVATE, fd, 0);
    close(fd);
    if (file == MAP_FAILED) return 0;
    const struct mach_header *h = (const void *) file, *mine = d.dli_fbase;
    const struct fat_header *fat = (const void *) file;
    if (fat->magic == FAT_MAGIC) {
        const struct fat_arch *f = (const void *) (fat + 1);
        for (UInt32 k = 0; k < fat->nfat_arch; k++)
            if (f[k].cputype == mine->cputype && f[k].cpusubtype == mine->cpusubtype) h = (const void *) (file + f[k].offset);
    }
    if (h->magic == MH_MAGIC) {
        const struct load_command *c = (const void *) (h + 1);
        const struct symtab_command *t = 0;
        UInt32 a = (UInt32) at - (UInt32) mine, start = 0, end = ~0u;     /* the function's; end is the next one's start */
        for (UInt32 k = 0; k < h->ncmds; k++, c = (const void *) ((const char *) c + c->cmdsize)) {
            const struct segment_command *g = (const void *) c;
            if (c->cmd == LC_SYMTAB) t = (const void *) c;
            if (c->cmd == LC_SEGMENT && !strcmp(g->segname, SEG_TEXT)) a += g->vmaddr;
        }
        const struct nlist *n = t ? (const void *) ((const char *) h + t->symoff) : 0;
        for (UInt32 k = 0; n && k < t->nsyms; k++)
            if ((n[k].n_type & (N_STAB | N_TYPE)) == N_SECT && !strcmp((const char *) h + t->stroff + n[k].n_un.n_strx, name)) start = n[k].n_value;
        for (UInt32 k = 0; start && k < t->nsyms; k++)
            if ((n[k].n_type & (N_STAB | N_TYPE)) == N_SECT && n[k].n_value > start && n[k].n_value < end) end = n[k].n_value;
        yes = start && a > start && a < end;
    }
    munmap((void *) file, st.st_size);
    return yes;
}

/* CoreGraphics waits for the engine before it reads the framebuffer for a screenshot, but also when
 * windows move and the cursor hides, and reading the display back from the GPU takes too long for
 * those. So: is it CoreGraphics' function for screenshots that waits? It called the caller of
 * waitComplete (IOKit's IOPSBlitIdle, in between, only jumps here). */
static int forScreenshot(void **frame)              /* waitComplete's own */
{
    static const void *other[8];                    /* return addresses seen that are not in it */
    static const void *capture;
    static unsigned n;
    for (int i = 0; i < 2 && frame; i++) frame = *frame;
    const void *at = frame ? frame[2] : 0;          /* PowerPC: a function saves its return address in its caller's frame */
    if (!at) return 0;
    if (at == capture) return 1;
    for (int i = 0; i < 8; i++) if (other[i] == at) return 0;
    int yes = inFunction(at, "_copyDisplayRegionToBuffer");
    say("waited for by %p%s\n", at, yes ? ", which reads the display" : "");
    if (yes) capture = at; else other[n++ % 8] = at;
    return yes;
}

static IOReturn fillSurface(GA *g, IOBlitRectangles *r, UInt32 colour)
{
    Target t;
    IOReturn kr = openSurface(g, g->dest, &t);
    if (g->nfill++ < 8) say("fill surface %u: %x, %dx%d colour %08x count %u first %d,%d %dx%d\n", (unsigned) g->dest, kr,
        kr ? 0 : (int) t.w, kr ? 0 : (int) t.h, (unsigned) colour, (unsigned) r->count, (int) r->rects[0].x, (int) r->rects[0].y,
        (int) r->rects[0].width, (int) r->rects[0].height);
    if (kr) return kr;
    if (t.display && moveOnGPU(0, 0, 0, 0, 0)) return kIOReturnUnsupported;     /* never seen */
    for (UInt32 i = 0; i < r->count; i++) {
        SInt32 x0 = r->rects[i].x, y0 = r->rects[i].y, x1 = x0 + r->rects[i].width, y1 = y0 + r->rects[i].height;
        if (x0 < 0) x0 = 0;
        if (y0 < 0) y0 = 0;
        if (x1 > t.w) x1 = t.w;
        if (y1 > t.h) y1 = t.h;
        for (SInt32 y = y0; y < y1; y++) {
            UInt32 *row = (UInt32 *) (t.base + y * t.rowBytes);
            for (SInt32 x = x0; x < x1; x++) row[x] = colour;
        }
    }
    return kIOReturnSuccess;
}

/* The region's rectangles are where the pixels are on the screen; deltaX, deltaY is where the
 * corner of its bounds goes in the surface. */
static IOReturn copyRegion(void *p, IOOptionBits opt, IOBlitType type, IOBlitSourceType st, IOBlitOperation *op, void *src)
{
    GA *g = p;
    IOBlitCopyRegion *c = (IOBlitCopyRegion *) op;
    IOAccelDeviceRegion *rgn = c->region;
    if ((type & kIOBlitTypeVerbMask) != kIOBlitTypeCopyRegion || !g->dest || !rgn) return kIOReturnUnsupported;
    Target t;
    IOReturn kr = openSurface(g, g->dest, &t);
    if (g->nregion++ < 8) say("copy region to surface %u: %x, %dx%d, %u rects, bounds %d,%d %dx%d -> %d,%d\n", (unsigned) g->dest, kr,
        kr ? 0 : (int) t.w, kr ? 0 : (int) t.h, (unsigned) rgn->num_rects, rgn->bounds.x, rgn->bounds.y, rgn->bounds.w, rgn->bounds.h,
        (int) c->deltaX, (int) c->deltaY);
    if (kr) return kr;
    UInt32 n = rgn->num_rects ? rgn->num_rects : 1;
    const IOAccelBounds *rects = rgn->num_rects ? rgn->rect : &rgn->bounds, from = rgn->bounds;
    if (t.display && moveOnGPU(n, rects, &from, t.x + c->deltaX, t.y + c->deltaY)) return kIOReturnSuccess;
    /* the two may overlap on the display, in any order of rectangles: by way of a copy */
    if (!inside(g, from.x, from.y, from.w, from.h)) return kIOReturnUnsupported;
    UInt8 *tmp = malloc(from.w * 4 * from.h);
    if (!tmp) return kIOReturnNoMemory;
    for (SInt32 y = 0; y < from.h; y++)
        memcpy(tmp + y * from.w * 4, g->base + (from.y + y) * g->rowBytes + from.x * 4, from.w * 4);
    for (UInt32 i = 0; i < n; i++) {
        const IOAccelBounds *b = &rects[i];
        SInt32 dx = b->x - rgn->bounds.x + c->deltaX, dy = b->y - rgn->bounds.y + c->deltaY, sx = b->x, sy = b->y, w = b->w, h = b->h;
        if (dx < 0) { sx -= dx; w += dx; dx = 0; }
        if (dy < 0) { sy -= dy; h += dy; dy = 0; }
        if (w > t.w - dx) w = t.w - dx;
        if (h > t.h - dy) h = t.h - dy;
        if (w <= 0 || h <= 0 || sx < from.x || sy < from.y || sx + w > from.x + from.w || sy + h > from.y + from.h) continue;
        for (SInt32 y = 0; y < h; y++)
            memcpy(t.base + (dy + y) * t.rowBytes + dx * 4, tmp + (sy - from.y + y) * from.w * 4 + (sx - from.x) * 4, w * 4);
    }
    free(tmp);
    return kIOReturnSuccess;
}

static IOReturn fill(void *p, IOOptionBits opt, IOBlitType type, IOBlitSourceType st, IOBlitOperation *op, void *src)
{
    GA *g = p;
    IOBlitRectangles *r = (IOBlitRectangles *) op;
    UInt32 colour = (UInt32) src, verb = type & kIOBlitTypeOperationMask;
    if ((type & kIOBlitTypeVerbMask) != kIOBlitTypeRects) return kIOReturnUnsupported;
    if (g->dest && !(st & kIOBlitDestFramebuffer))
        return verb == kIOBlitCopyOperation ? fillSurface(g, r, colour) : kIOReturnUnsupported;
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
    say("release: %u fills, %u copies, %u region copies, %u other\n", (unsigned) g->nfill, (unsigned) g->ncopy, (unsigned) g->nregion,
        (unsigned) g->nother);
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
/* only a reference to a CGS surface: its ID, kept in interfaceRef */
static IOReturn allocSurface(void *p, IOOptionBits o, IOBlitSurface *s, void *id)
{
    if (!(o & kIOBlitHasCGSSurface) || !s || !id) { ((GA *) p)->nother++; return kIOReturnUnsupported; }
    memset(s, 0, sizeof *s);
    s->pixelFormat = kIO32ARGBPixelFormat;
    s->interfaceRef = (IOBlitMemoryRef) id;
    return kIOReturnSuccess;
}
static IOReturn freeSurface(void *p, IOOptionBits o, IOBlitSurface *s)
{
    if (s) s->interfaceRef = 0;
    return kIOReturnSuccess;
}
static IOReturn lockSurface(void *p, IOOptionBits o, IOBlitSurface *s, vm_address_t *a) { return kIOReturnUnsupported; }
static IOReturn unlockSurface(void *p, IOOptionBits o, IOBlitSurface *s, IOOptionBits *f) { return kIOReturnUnsupported; }
static IOReturn swapSurface(void *p, IOOptionBits o, IOBlitSurface *s, IOOptionBits *f) { return kIOReturnUnsupported; }
static IOReturn setDestination(void *p, IOOptionBits o, IOBlitSurface *s)
{
    GA *g = p;
    if (o == kIOBlitFramebufferDestination) g->dest = 0;
    else if (o == kIOBlitSurfaceDestination && s && s->interfaceRef) g->dest = (UInt32) s->interfaceRef;
    else return kIOReturnUnsupported;
    return kIOReturnSuccess;
}
static IOReturn getBlitter(void *p, IOOptionBits o, IOBlitType t, IOBlitSourceType s, IOBlitterPtr *b)
{
    IOBlitterPtr f = 0;
    if (t == kIOBlitTypeRects && s == kIOBlitSourceSolid) f = fill;
    else if (t == kIOBlitTypeCopyRects && (s == kIOBlitSourceDefault || s == kIOBlitSourceFramebuffer)) f = copy;
    else if (t == kIOBlitTypeCopyRegion && s == kIOBlitSourceFramebuffer) f = copyRegion;
    say("getBlitter type %x source %x: %s\n", (unsigned) t, (unsigned) s, f == fill ? "fill" : f == copy ? "copy" : f ? "copy region" : "unsupported");
    *b = f;
    return f ? kIOReturnSuccess : kIOReturnUnsupported;
}
static IOReturn waitComplete(void *p, IOOptionBits o)
{
    GA *g = p;
    if (g->base && forScreenshot(__builtin_frame_address(0))) {
        int (*f)(UInt8 *, UInt32, UInt32) = ofPlugin("_aokReadDisplay");
        if (f) f(g->base, g->rowBytes, g->size);
    }
    return kIOReturnSuccess;
}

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
