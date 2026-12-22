/* VirtioGPUSurface.cpp -- see VirtioGPUSurface.h */
#include "VirtioGPUSurface.h"
#include "VirtioGPU.h"
#include "VirtioGPUAccel.h"
#include <IOKit/IOLib.h>
#include <IOKit/graphics/IOGraphicsTypes.h>

#define super IOUserClient

#ifndef kIOUCVariableStructureSize
#define kIOUCVariableStructureSize 0xffffffff    /* not in the 10.4 kernel headers */
#endif
enum { kARGB32 = 0x00000020 };                     /* kIO32ARGBPixelFormat (user-side header) */
OSDefineMetaClassAndStructors(org_aokvm_VirtioGPUSurface, IOUserClient)

/* Only a surface's first few calls: the display surface is reshaped twice a frame and, on the GPU
   path, never locked, so counting locks logged every frame. */
#define SLOG(fmt, args...) do { if (fShapes < 4 && fFlushes < 4) IOLog("VirtioGPUSurface: " fmt "\n", ## args); } while (0)

/* Selector, function, kind, and the two counts, as IOKit's IOAccel*Surface calls make them. */
#define M(sel, fn, kind, c0, c1) \
    fMethods[sel].object = this; fMethods[sel].func = (IOMethod) &VirtioGPUSurface::fn; \
    fMethods[sel].flags = kind; fMethods[sel].count0 = c0; fMethods[sel].count1 = c1;

bool VirtioGPUSurface::initWithTask(task_t owningTask, void * securityID, UInt32 type)
{
    if (!super::initWithTask(owningTask, securityID, type))
        return false;
    fTask = owningTask;
    fLock = IOLockAlloc();
    if (!fLock)
        return false;
    bzero(fMethods, sizeof(fMethods));
    M(kIOAccelSurfaceReadLockOptions,   lockOptions,      kIOUCScalarIStructO, 1, kIOUCVariableStructureSize)
    M(kIOAccelSurfaceReadUnlockOptions, unlockOptions,    kIOUCScalarIScalarO, 1, 0)
    M(kIOAccelSurfaceGetState,          getState,         kIOUCScalarIScalarO, 0, 1)
    M(kIOAccelSurfaceWriteLockOptions,  lockOptions,      kIOUCScalarIStructO, 1, kIOUCVariableStructureSize)
    M(kIOAccelSurfaceWriteUnlockOptions, unlockOptions,   kIOUCScalarIScalarO, 1, 0)
    M(kIOAccelSurfaceRead,              read,             kIOUCStructIStructO, sizeof(IOAccelSurfaceReadData), 0)
    M(kIOAccelSurfaceSetShapeBacking,   setShapeBacking,  kIOUCScalarIStructI, 4, kIOUCVariableStructureSize)
    M(kIOAccelSurfaceSetIDMode,         setIDMode,        kIOUCScalarIScalarO, 2, 0)
    M(kIOAccelSurfaceSetScale,          setScale,         kIOUCScalarIStructI, 1, kIOUCVariableStructureSize)
    M(kIOAccelSurfaceSetShape,          setShape,         kIOUCScalarIStructI, 2, kIOUCVariableStructureSize)
    M(kIOAccelSurfaceFlush,             flush,            kIOUCScalarIScalarO, 2, 0)
    M(kIOAccelSurfaceQueryLock,         queryLock,        kIOUCScalarIScalarO, 0, 0)
    M(kIOAccelSurfaceReadLock,          lock,             kIOUCScalarIStructO, 0, kIOUCVariableStructureSize)
    M(kIOAccelSurfaceReadUnlock,        unlock,           kIOUCScalarIScalarO, 0, 0)
    M(kIOAccelSurfaceWriteLock,         lock,             kIOUCScalarIStructO, 0, kIOUCVariableStructureSize)
    M(kIOAccelSurfaceWriteUnlock,       unlock,           kIOUCScalarIScalarO, 0, 0)
    M(kIOAccelSurfaceControl,           control,          kIOUCScalarIScalarO, 2, 1)
    M(kIOAccelSurfaceSetShapeBackingAndLength, setShapeBackingAndLength, kIOUCScalarIStructI, 5, kIOUCVariableStructureSize)
    return true;
}

bool VirtioGPUSurface::start(IOService * provider)
{
    if (!super::start(provider))
        return false;
    fOwner = provider;
    return true;
}

void VirtioGPUSurface::free(void)
{
    VirtioGPUAccel * a = OSDynamicCast(VirtioGPUAccel, fOwner);
    if (a) a->removeSurface(this);
    dropPixels();
    if (fLock) IOLockFree(fLock);
    super::free();
}

/* Where the pixels are in the client's own memory, if it gave them (SetShapeBacking); 0 if they are ours.
 * The address means something in that task only. Such a surface is not a place on the display. */
IOReturn VirtioGPUSurface::clientAddress(task_t task, UInt32 * address)
{
    IOLockLock(fLock);
    *address = fClientMem ? fClientAddr : 0;
    IOReturn r = *address && task != fTask ? kIOReturnNotPermitted : kIOReturnSuccess;
    if (r) *address = 0;
    IOLockUnlock(fLock);
    return r;
}

bool VirtioGPUSurface::geometry(IOAccelBounds * b, UInt32 * rowBytes)
{
    IOLockLock(fLock);
    *b = fBounds; *rowBytes = fRowBytes;
    /* a client pads its own buffer; what is drawn there is as large as the region's one rectangle */
    if (fClientMem && fNumRects == 1 && fRects[0].x == fBounds.x && fRects[0].y == fBounds.y &&
        fRects[0].w > 0 && fRects[0].h > 0 && fRects[0].w <= fBounds.w && fRects[0].h <= fBounds.h)
        *b = fRects[0];
    bool ok = fBacking || fClientMem;
    IOLockUnlock(fLock);
    return ok;
}

IOMemoryDescriptor * VirtioGPUSurface::copyBacking(void)
{
    IOLockLock(fLock);
    IOMemoryDescriptor * m = fBacking;
    if (m) m->retain();
    IOLockUnlock(fLock);
    return m;
}

IOReturn VirtioGPUSurface::clientClose(void)
{
    VirtioGPUAccel * a = OSDynamicCast(VirtioGPUAccel, fOwner);
    if (a) a->removeSurface(this);
    IOLog("VirtioGPUSurface: close id %lu, %lu locks, %lu flushes\n", (unsigned long) fID,
          (unsigned long) fLocks, (unsigned long) fFlushes);
    if (!isInactive())
        terminate();
    return kIOReturnSuccess;
}

IOExternalMethod * VirtioGPUSurface::getTargetAndMethodForIndex(IOService ** target, UInt32 index)
{
    if (index >= kIOAccelNumSurfaceMethods || !fMethods[index].func)
        return 0;
    *target = this;
    return &fMethods[index];
}

VirtioGPU * VirtioGPUSurface::display(void)
{
    return fOwner ? OSDynamicCast(VirtioGPU, fOwner->getProvider()) : 0;
}

void VirtioGPUSurface::dropPixels(void)
{
    if (fClientMap) { fClientMap->release(); fClientMap = 0; }
    if (fKernelMap) { fKernelMap->release(); fKernelMap = 0; }
    if (fClientMem) { fClientMem->complete(); fClientMem->release(); fClientMem = 0; }
    if (fBacking)   { fBacking->release(); fBacking = 0; }
    fPixels = 0;
    fClientAddr = 0;
    fRowBytes = fWidth = fHeight = fCapacity = 0;
}

/* The region: bounds and visible rectangles in device (framebuffer) coordinates. */
IOReturn VirtioGPUSurface::setRegion(IOAccelDeviceRegion * rgn, IOByteCount size)
{
    if (size < sizeof(IOAccelDeviceRegion) || size < IOACCEL_SIZEOF_DEVICE_REGION(rgn))
        return kIOReturnBadArgument;
    fBounds = rgn->bounds;
    fComplex = rgn->num_rects > kMaxRects;
    fNumRects = fComplex ? 0 : rgn->num_rects;
    if (fNumRects)
        bcopy(rgn->rect, fRects, fNumRects * sizeof(IOAccelBounds));
    return kIOReturnSuccess;
}

IOReturn VirtioGPUSurface::setIDMode(UInt32 wID, UInt32 mode)
{
    VirtioGPUAccel * a = OSDynamicCast(VirtioGPUAccel, fOwner);
    if (a) a->removeSurface(this);
    fID = wID;
    fMode = mode;
    if (a) a->addSurface(this);
    IOLog("VirtioGPUSurface: id %lu mode 0x%lx\n", (unsigned long) wID, (unsigned long) mode);
    return kIOReturnSuccess;
}

/* A new shape. Our own backing is reused, mapping and all, while the bounds fit in it: the
 * WindowServer reshapes the display surface twice a frame (to the update's bounds, then to 1x1),
 * and a new zeroed buffer each time cost 40% of its time on an A10X. Contents are kept when the
 * size is the same and zeroed otherwise, as before: flush() copies them onto the framebuffer, and
 * stale rows at the old stride ended up in the GPU path's render target. */
IOReturn VirtioGPUSurface::setShape(UInt32 options, UInt32 fbIndex, IOAccelDeviceRegion * rgn, IOByteCount size)
{
    IOLockLock(fLock);
    IOReturn r = setRegion(rgn, size);
    fShapes++;
    if (r == kIOReturnSuccess) {
        UInt32 w = fBounds.w > 0 ? fBounds.w : 0, h = fBounds.h > 0 ? fBounds.h : 0;
        UInt32 rb = (w * 4 + 31) & ~31;
        if (!fClientMem && fBacking && w && h && rb * h <= fCapacity) {
            if (w != fWidth || h != fHeight)
                bzero(fPixels, rb * h);         /* as a new buffer would be: a flush copies it out */
            fRowBytes = rb; fWidth = w; fHeight = h;
        } else if (fClientMem || w != fWidth || h != fHeight) {
            dropPixels();
            if (w && h) {
                fRowBytes = rb;
                fBacking = IOBufferMemoryDescriptor::withOptions(kIODirectionInOut | kIOMemoryKernelUserShared,
                                                                 fRowBytes * h, PAGE_SIZE);
                if (fBacking) {
                    fPixels = (UInt8 *) fBacking->getBytesNoCopy();
                    fCapacity = fRowBytes * h;
                    bzero(fPixels, fCapacity);
                    fWidth = w; fHeight = h;
                } else {
                    fRowBytes = 0;
                    r = kIOReturnNoMemory;
                }
            }
        }
    }
    SLOG("shape id %lu options 0x%lx fb %lu bounds %d,%d %dx%d rects %lu: 0x%x", (unsigned long) fID,
         (unsigned long) options, (unsigned long) fbIndex, fBounds.x, fBounds.y, fBounds.w, fBounds.h,
         (unsigned long) fNumRects, r);
    IOLockUnlock(fLock);
    return r;
}

/* A shape whose pixels are the client's own memory. */
IOReturn VirtioGPUSurface::setShapeBackingAndLength(UInt32 options, UInt32 fbIndex, UInt32 backing, UInt32 rowBytes,
                                                    UInt32 length, IOAccelDeviceRegion * rgn, IOByteCount size)
{
    IOLockLock(fLock);
    IOReturn r = setRegion(rgn, size);
    if (r == kIOReturnSuccess) {
        dropPixels();
        UInt32 h = fBounds.h > 0 ? fBounds.h : 0, w = fBounds.w > 0 ? fBounds.w : 0;
        if (!length) length = rowBytes * h;
        if (!backing || rowBytes < w * 4 || length < rowBytes * h)
            r = kIOReturnBadArgument;
        else {
            fClientMem = IOMemoryDescriptor::withAddress((vm_address_t) backing, length, kIODirectionInOut, fTask);
            if (!fClientMem || fClientMem->prepare() != kIOReturnSuccess) {
                if (fClientMem) fClientMem->release();
                fClientMem = 0;
                r = kIOReturnVMError;
            } else if (!(fKernelMap = fClientMem->map())) {
                r = kIOReturnVMError;
            } else {
                fPixels = (UInt8 *) fKernelMap->getVirtualAddress();
                fRowBytes = rowBytes; fWidth = w; fHeight = h;
                fClientAddr = backing;
            }
        }
        if (r != kIOReturnSuccess)
            dropPixels();
    }
    SLOG("shape+backing id %lu bounds %d,%d %dx%d, %lu rects, first %d,%d %dx%d, rowbytes %lu: 0x%x", (unsigned long) fID,
         fBounds.x, fBounds.y, fBounds.w, fBounds.h, (unsigned long) fNumRects,
         fRects[0].x, fRects[0].y, fRects[0].w, fRects[0].h, (unsigned long) rowBytes, r);
    IOLockUnlock(fLock);
    return r;
}

IOReturn VirtioGPUSurface::setShapeBacking(UInt32 options, UInt32 fbIndex, UInt32 backing, UInt32 rowBytes,
                                           IOAccelDeviceRegion * rgn, IOByteCount size)
{
    return setShapeBackingAndLength(options, fbIndex, backing, rowBytes, 0, rgn, size);
}

IOReturn VirtioGPUSurface::lockOptions(UInt32 options, IOAccelSurfaceInformation * info, IOByteCount * size)
{
    if (*size < sizeof(IOAccelSurfaceInformation))
        return kIOReturnBadArgument;
    IOLockLock(fLock);
    IOReturn r = kIOReturnNotReady;
    vm_address_t a = 0;
    if (fBacking && !fClientMap)
        fClientMap = fBacking->map(fTask, 0, kIOMapAnywhere);
    if (fBacking && fClientMap)
        a = fClientMap->getVirtualAddress();
    else if (fClientMem && fKernelMap)
        a = fClientAddr;
    if (a) {
        bzero(info, sizeof(*info));
        info->address[0] = a;
        info->rowBytes = fRowBytes;
        info->width = fWidth;
        info->height = fHeight;
        info->pixelFormat = kARGB32;
        *size = sizeof(*info);
        fLocks++;
        r = kIOReturnSuccess;
    }
    SLOG("lock id %lu options 0x%lx: at 0x%lx %lux%lu rowbytes %lu: 0x%x", (unsigned long) fID, (unsigned long) options,
         (unsigned long) a, (unsigned long) fWidth, (unsigned long) fHeight, (unsigned long) fRowBytes, r);
    IOLockUnlock(fLock);
    return r;
}

IOReturn VirtioGPUSurface::lock(IOAccelSurfaceInformation * info, IOByteCount * size)
{
    return lockOptions(0, info, size);
}

IOReturn VirtioGPUSurface::unlockOptions(UInt32 options) { return kIOReturnSuccess; }
IOReturn VirtioGPUSurface::unlock(void) { return kIOReturnSuccess; }
IOReturn VirtioGPUSurface::queryLock(void) { return kIOReturnSuccess; }
IOReturn VirtioGPUSurface::setScale(UInt32 options, IOAccelSurfaceScaling * s, IOByteCount size) { return kIOReturnSuccess; }

IOReturn VirtioGPUSurface::getState(UInt32 * state)
{
    *state = kIOAccelSurfaceStateIdleBit;
    return kIOReturnSuccess;
}

IOReturn VirtioGPUSurface::control(UInt32 selector, UInt32 arg, UInt32 * result)
{
    *result = 0;
    return kIOReturnSuccess;
}

/* Copy the visible rectangles (or the bounds) into the framebuffer. */
IOReturn VirtioGPUSurface::flush(UInt32 fbMask, UInt32 options)
{
    VirtioGPU * fb = display();
    UInt8 * base; UInt32 stride, dw, dh;
    IOLockLock(fLock);
    if (!fb || !fPixels || !fb->displayGeometry(&base, &stride, &dw, &dh)) {
        IOLockUnlock(fLock);
        return kIOReturnSuccess;
    }
    UInt32 n = fNumRects ? fNumRects : 1;
    for (UInt32 i = 0; i < n; i++) {
        IOAccelBounds b = fNumRects ? fRects[i] : fBounds;
        SInt32 x0 = b.x, y0 = b.y, x1 = b.x + b.w, y1 = b.y + b.h;
        /* clip to the surface and to the display */
        if (x0 < fBounds.x) x0 = fBounds.x;
        if (y0 < fBounds.y) y0 = fBounds.y;
        if (x1 > fBounds.x + (SInt32) fWidth) x1 = fBounds.x + fWidth;
        if (y1 > fBounds.y + (SInt32) fHeight) y1 = fBounds.y + fHeight;
        if (x0 < 0) x0 = 0;
        if (y0 < 0) y0 = 0;
        if (x1 > (SInt32) dw) x1 = dw;
        if (y1 > (SInt32) dh) y1 = dh;
        if (x0 >= x1 || y0 >= y1)
            continue;
        for (SInt32 y = y0; y < y1; y++)
            bcopy(fPixels + (y - fBounds.y) * fRowBytes + (x0 - fBounds.x) * 4,
                  base + y * stride + x0 * 4, (x1 - x0) * 4);
    }
    fFlushes++;
    static UInt32 nlog;
    if (nlog++ < 16)
        IOLog("VirtioGPUSurface: flush id %lu bounds %d,%d %dx%d, %lu rects, first word %08lx\n", (unsigned long) fID,
              fBounds.x, fBounds.y, fBounds.w, fBounds.h, (unsigned long) n, (unsigned long) *(UInt32 *) fPixels);
    IOLockUnlock(fLock);
    return kIOReturnSuccess;
}

/* Copy a rectangle of the surface (surface coordinates) out to the client. */
IOReturn VirtioGPUSurface::read(IOAccelSurfaceReadData * p, void * out, IOByteCount inSize, IOByteCount * outSize)
{
    if (inSize < sizeof(*p))
        return kIOReturnBadArgument;
    IOLockLock(fLock);
    IOReturn r = kIOReturnSuccess;
    if (!fPixels || p->x < 0 || p->y < 0 || p->w <= 0 || p->h <= 0 ||
        (UInt32) (p->x + p->w) > fWidth || (UInt32) (p->y + p->h) > fHeight)
        r = kIOReturnBadArgument;
    else
        for (long y = 0; y < p->h && r == kIOReturnSuccess; y++)
            if (copyout(fPixels + (p->y + y) * fRowBytes + p->x * 4,
                        (user_addr_t) ((UInt8 *) p->client_addr + y * p->client_row_bytes), p->w * 4))
                r = kIOReturnVMError;
    IOLockUnlock(fLock);
    return r;
}
