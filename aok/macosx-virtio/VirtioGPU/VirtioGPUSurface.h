/*
 * VirtioGPUSurface.h -- the IOAccel surface client (kIOAccelSurfaceClientType) of our accelerator.
 *
 * The WindowServer makes one of these for each display it composites with GL (CoreGraphics
 * MPAccessSurfaceForDisplayDevice: without one it clears the display's accelerated-surface
 * flag and never composites with GL) and for GL windows. The protocol is IOKit's public
 * IOAccelSurfaceConnect.h, reached through IOKit's IOAccel*Surface calls; the selectors and
 * argument shapes below are those Tiger's and Leopard's IOKit use.
 *
 * A surface here is memory: a backing buffer of its own (32-bit ARGB, mapped into the client
 * when it locks the surface) or one the client hands over (SetShapeBacking). A flush copies
 * its visible rectangles into the framebuffer, which the driver's timer sends to the host.
 */
#ifndef _VIRTIOGPUSURFACE_H
#define _VIRTIOGPUSURFACE_H

#include <IOKit/IOUserClient.h>
#include <IOKit/IOBufferMemoryDescriptor.h>
#include <IOKit/IOLocks.h>
#include <IOKit/graphics/IOAccelSurfaceConnect.h>

#define VirtioGPUSurface org_aokvm_VirtioGPUSurface

class org_aokvm_VirtioGPU;

class VirtioGPUSurface : public IOUserClient
{
    OSDeclareDefaultStructors(org_aokvm_VirtioGPUSurface)

private:
    enum { kMaxRects = 64 };
    task_t                  fTask;
    IOLock *                fLock;
    IOService *             fOwner;
    IOExternalMethod        fMethods[kIOAccelNumSurfaceMethods];
    UInt32                  fID, fMode;
    IOAccelBounds           fBounds;
    UInt32                  fNumRects;
    IOAccelBounds           fRects[kMaxRects];
    bool                    fComplex;           /* more rectangles than kMaxRects: flush the bounds */
    /* the pixels: our buffer, or the client's (SetShapeBacking) */
    IOBufferMemoryDescriptor * fBacking;
    IOMemoryDescriptor *    fClientMem;
    IOMemoryMap *           fKernelMap;         /* of fClientMem, for flushes */
    IOMemoryMap *           fClientMap;         /* of fBacking, in the client */
    UInt8 *                 fPixels;            /* kernel address of the pixels */
    vm_address_t            fClientAddr;        /* the client's own backing, if it gave one */
    UInt32                  fRowBytes, fWidth, fHeight;
    UInt32                  fCapacity;          /* bytes in fBacking: a shape that fits reuses it */
    UInt32                  fLocks, fFlushes, fShapes;

    org_aokvm_VirtioGPU * display(void);
    void dropPixels(void);
    IOReturn setRegion(IOAccelDeviceRegion * rgn, IOByteCount size);

public:
    UInt32 surfaceID(void) { return fID; }
    /* for the GL plugin (VirtioGPUBufferClient): bounds, row bytes, and the pixels: our own
     * backing, or where they are in the client */
    bool geometry(IOAccelBounds * b, UInt32 * rowBytes);
    IOReturn clientAddress(task_t task, UInt32 * address);
    IOMemoryDescriptor * copyBacking(void);
    virtual bool initWithTask(task_t owningTask, void * securityID, UInt32 type);
    virtual bool start(IOService * provider);
    virtual void free(void);
    virtual IOReturn clientClose(void);
    virtual IOExternalMethod * getTargetAndMethodForIndex(IOService ** target, UInt32 index);

    IOReturn lockOptions(UInt32 options, IOAccelSurfaceInformation * info, IOByteCount * size);
    IOReturn lock(IOAccelSurfaceInformation * info, IOByteCount * size);
    IOReturn unlockOptions(UInt32 options);
    IOReturn unlock(void);
    IOReturn getState(UInt32 * state);
    IOReturn read(IOAccelSurfaceReadData * p, void * out, IOByteCount inSize, IOByteCount * outSize);
    IOReturn setShapeBacking(UInt32 options, UInt32 fbIndex, UInt32 backing, UInt32 rowBytes,
                             IOAccelDeviceRegion * rgn, IOByteCount size);
    IOReturn setShapeBackingAndLength(UInt32 options, UInt32 fbIndex, UInt32 backing, UInt32 rowBytes,
                                      UInt32 length, IOAccelDeviceRegion * rgn, IOByteCount size);
    IOReturn setIDMode(UInt32 wID, UInt32 mode);
    IOReturn setScale(UInt32 options, IOAccelSurfaceScaling * s, IOByteCount size);
    IOReturn setShape(UInt32 options, UInt32 fbIndex, IOAccelDeviceRegion * rgn, IOByteCount size);
    IOReturn flush(UInt32 fbMask, UInt32 options);
    IOReturn queryLock(void);
    IOReturn control(UInt32 selector, UInt32 arg, UInt32 * result);
};

#endif
