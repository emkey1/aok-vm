/*
 * VirtioGPU.h -- an IOFramebuffer for QEMU's virtio-gpu-pci on Mac OS X 10.4/10.5 PowerPC.
 *
 * The framebuffer is wired, physically contiguous guest RAM, attached as the backing of a
 * 2D virtio-gpu resource sized for the largest mode. A mode is a SET_SCANOUT of a
 * rectangle of it, and a timer copies the visible rectangle to the host
 * (TRANSFER_TO_HOST_2D + RESOURCE_FLUSH) at the refresh rate. The cursor is a 64x64
 * resource on the cursor queue. Every virtio command runs on the driver's own work loop,
 * behind its command gate; the cursor entry points, which IOGraphics calls under a spin
 * lock, only stage their data and wake the work loop.
 */
#ifndef VIRTIO_GPU_H
#define VIRTIO_GPU_H

#include <IOKit/graphics/IOFramebuffer.h>
#include <IOKit/IOWorkLoop.h>
#include <IOKit/IOCommandGate.h>
#include <IOKit/IOTimerEventSource.h>
#include <IOKit/IOFilterInterruptEventSource.h>
#include <IOKit/IOInterruptEventSource.h>
#include "VirtioPCI.h"
#include "VirtioGPUAccel.h"

#define VirtioGPU org_aokvm_VirtioGPU

enum { kVGPUCursorSide = 64, kShared3D = 64 };

class VirtioGPU : public IOFramebuffer
{
    OSDeclareDefaultStructors(org_aokvm_VirtioGPU)

private:
    IOPCIDevice *               fPCI;
    VirtioGPUAccel *            fAccel;
    VirtioPCI                   fVirtio;
    VirtioQueue                 fCtrlQ;
    VirtioQueue                 fCursorQ;
    bool                        fVirtioUp;
    bool                        fVirgl;         /* VIRTIO_GPU_F_VIRGL, negotiated */
    UInt32                      fCapsets;
    UInt32                      fShown;         /* a 3D resource on the scanout, or 0 for the framebuffer */
    bool                        fShownNew;      /* it has a frame the host has not been told of */
    volatile SInt32             f3DID;          /* the last context, resource or fence number given out */

    IOWorkLoop *                fWL;
    IOCommandGate *             fGate;
    IOLock *                    fShareLock;
    struct { UInt32 id, refs, size, base, row; } fShared[kShared3D];   /* 3D resources other contexts may use */
    IOTimerEventSource *        fTimer;
    IOInterruptEventSource *    fKick;
    IOFilterInterruptEventSource * fIntr;
    volatile UInt32             fISRPending;

    /* controlq request/response buffer (up to two commands in flight) */
    IOBufferMemoryDescriptor *  fCmdMem;
    UInt8 *                     fCmdVA;
    UInt32                      fCmdPA;

    /* framebuffer */
    IOBufferMemoryDescriptor *  fFBMem;
    UInt8 *                     fFBVA;
    UInt32                      fFBPA;
    UInt32                      fFBSize;
    UInt32                      fMaxW, fMaxH, fStride;
    bool                        fFBResource;
    bool                        fScanoutOn;
    UInt32                      fRefreshMS;
    UInt32                      fFlushes;

    /* modes: see modeSize() */
    bool                        fFixedModes;
    IODisplayModeID             fHostMode;
    IODisplayModeID             fCurMode;
    UInt32                      fPower;
    bool                        fPMUp;
    IODisplayModeID             fStartupMode;
    UInt32                      fHostW, fHostH;

    /* EDID from the host (VIRTIO_GPU_F_EDID), handed to IODisplay through the DDC calls */
    bool                        fEDIDOn;
    UInt8                       fEDID[1024];
    UInt32                      fEDIDLen;

    /* IOGraphics interrupt clients */
    IOFBInterruptProc           fVBLProc;
    OSObject *                  fVBLTarget;
    void *                      fVBLRef;
    bool                        fVBLOn;
    IOFBInterruptProc           fConnProc;
    OSObject *                  fConnTarget;
    void *                      fConnRef;
    bool                        fConnOn;

    /* hardware cursor */
    bool                        fHWCursor;
    IOSimpleLock *              fCurLock;
    UInt32 *                    fCurStage;      /* converted ARGB, host order, fCurW x fCurH */
    UInt32                      fCurW, fCurH;
    SInt32                      fCurX, fCurY;
    bool                        fCurVisible;
    bool                        fCurImgPending, fCurMovePending, fCurImgLoaded, fCurImgUnsent;
    UInt32                      fCurHotX, fCurHotY;
    IOBufferMemoryDescriptor *  fCurMem;        /* 64x64 B8G8R8A8 backing + cursorq slots */
    UInt8 *                     fCurVA;
    UInt32                      fCurPA;
    UInt16                      fCurSlot;

    /* work-loop side */
    static IOReturn gatedEnable(OSObject * o, void *, void *, void *, void *);
    static IOReturn gatedSetMode(OSObject * o, void * mode, void *, void *, void *);
    static void     timerFired(OSObject * o, IOTimerEventSource * t);
    static void     kickFired(OSObject * o, IOInterruptEventSource * s, int count);
    static bool     intrFilter(OSObject * o, IOFilterInterruptEventSource * s);
    static void     intrFired(OSObject * o, IOInterruptEventSource * s, int count);

    bool     virtioStart(void);
    void     virtioStop(void);
    IOReturn ctrlSubmit(UInt32 n, const UInt32 * reqLen, const UInt32 * respLen, UInt32 * respType);
    IOReturn ctrlWait(UInt32 n, UInt32 * respType);
    IOReturn ctrlCmd(UInt32 reqLen, UInt32 respLen, UInt32 * respType);
    IOReturn getDisplayInfo(UInt32 * w, UInt32 * h);
    void     fetchEDID(void);
    IOReturn createResource(UInt32 id, UInt32 format, UInt32 w, UInt32 h);
    IOReturn attachBacking(UInt32 id, UInt32 pa, UInt32 len);
    IOReturn setScanout(UInt32 resource, UInt32 w, UInt32 h);
    IOReturn transferAndFlush(UInt32 resource, UInt32 w, UInt32 h, bool flush);
    void startAccelerator(void);
    static IOReturn gatedCommand3D(OSObject * o, void * req, void *, void *, void *);
    static IOReturn gatedPresent3D(OSObject * o, void * id, void * show, void *, void *);
    IOReturn flushResource(UInt32 resource, UInt32 w, UInt32 h);
    bool     cursorSubmit(UInt32 type, bool visible);
    void     cursorWork(void);
    void     checkDisplayChange(void);
    void     setPower(UInt32 state);
    void     initPower(void);
    bool     modeSize(IODisplayModeID mode, UInt32 * w, UInt32 * h);
    void     drawTestPattern(UInt32 w, UInt32 h);

public:
    /* the whole buffer the display shows a rectangle of (VirtioGPUBufferClient) */
    IOMemoryDescriptor * buffer(void) { return fFBMem; }
    /* where the current mode's pixels are, for surface flushes (VirtioGPUSurface) */
    bool displayGeometry(UInt8 ** base, UInt32 * stride, UInt32 * w, UInt32 * h)
    {
        if (!fFBVA || !modeSize(fCurMode, w, h)) return false;
        *base = fFBVA; *stride = fStride;
        return true;
    }
    /* virgl, for VirtioGPUContextClient. command3D sends one control command and waits for
     * its answer: req (reqLen bytes), then dataLen bytes at physical address dataPA (0 for
     * none), then respLen bytes of answer, copied to resp if it is not 0. */
    bool has3D(void) { return fVirgl && fVirtioUp; }
    UInt32 capsetCount(void) { return fCapsets; }
    UInt32 new3DID(void) { return (UInt32) OSIncrementAtomic((SInt32 *) &f3DID) + 1; }
    IOReturn command3D(const void * req, UInt32 reqLen, UInt32 dataPA, UInt32 dataLen, void * resp, UInt32 respLen);
    IOReturn present3D(UInt32 id) { return fGate->runAction(&gatedPresent3D, (void *) id, (void *) 1); }
    bool shown3D(void) { return fShown != 0; }
    /* A resource with more than one user: the last to let go destroys it on the host, since a
     * context whose commands name a resource that is gone is dead from then on. */
    bool share3D(UInt32 id, UInt32 size, UInt32 base, UInt32 row);     /* its owner */
    bool find3D(UInt32 address, UInt32 * id, UInt32 * base, UInt32 * row, UInt32 * size);
    bool retain3D(UInt32 id);
    bool release3D(UInt32 id);                          /* true: that was the last */
    void hide3D(UInt32 id) { fGate->runAction(&gatedPresent3D, (void *) id, 0); }
    virtual IOService * probe(IOService * provider, SInt32 * score);
    virtual bool start(IOService * provider);
    virtual void stop(IOService * provider);
    virtual void free(void);
    virtual IOReturn setProperties(OSObject * properties);

    virtual IOReturn enableController(void);
    virtual bool isConsoleDevice(void);

    virtual IODeviceMemory * getApertureRange(IOPixelAperture aperture);
    virtual const char * getPixelFormats(void);
    virtual IOItemCount getDisplayModeCount(void);
    virtual IOReturn getDisplayModes(IODisplayModeID * allDisplayModes);
    virtual IOReturn getInformationForDisplayMode(IODisplayModeID mode, IODisplayModeInformation * info);
    virtual UInt64 getPixelFormatsForDisplayMode(IODisplayModeID mode, IOIndex depth);
    virtual IOReturn getPixelInformation(IODisplayModeID mode, IOIndex depth,
                                         IOPixelAperture aperture, IOPixelInformation * info);
    virtual IOReturn getCurrentDisplayMode(IODisplayModeID * mode, IOIndex * depth);
    virtual IOReturn setDisplayMode(IODisplayModeID mode, IOIndex depth);
    virtual IOReturn setStartupDisplayMode(IODisplayModeID mode, IOIndex depth);
    virtual IOReturn getStartupDisplayMode(IODisplayModeID * mode, IOIndex * depth);
    virtual IOReturn getTimingInfoForDisplayMode(IODisplayModeID mode, IOTimingInformation * info);

    virtual unsigned long maxCapabilityForDomainState(IOPMPowerFlags domain);
    virtual unsigned long initialPowerStateForDomainState(IOPMPowerFlags domain);
    virtual unsigned long powerStateForDomainState(IOPMPowerFlags domain);
    virtual IOReturn setAttribute(IOSelect attribute, UInt32 value);
    virtual IOReturn getAttribute(IOSelect attribute, UInt32 * value);
    virtual IOItemCount getConnectionCount(void);
    virtual IOReturn setAttributeForConnection(IOIndex connect, IOSelect attribute, UInt32 value);
    virtual IOReturn getAttributeForConnection(IOIndex connect, IOSelect attribute, UInt32 * value);

    virtual bool hasDDCConnect(IOIndex connect);
    virtual IOReturn getDDCBlock(IOIndex connect, UInt32 blockNumber, IOSelect blockType,
                                 IOOptionBits options, UInt8 * data, IOByteCount * length);

    virtual IOReturn setGammaTable(UInt32 channelCount, UInt32 dataCount, UInt32 dataWidth, void * data);
    virtual IOReturn setCLUTWithEntries(IOColorEntry * colors, UInt32 index, UInt32 numEntries,
                                        IOOptionBits options);

    virtual IOReturn setCursorImage(void * cursorImage);
    virtual IOReturn setCursorState(SInt32 x, SInt32 y, bool visible);

    virtual IOReturn registerForInterruptType(IOSelect interruptType, IOFBInterruptProc proc,
                                              OSObject * target, void * ref, void ** interruptRef);
    virtual IOReturn unregisterInterrupt(void * interruptRef);
    virtual IOReturn setInterruptState(void * interruptRef, UInt32 state);
};

#endif
