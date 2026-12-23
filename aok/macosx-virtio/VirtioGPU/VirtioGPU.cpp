/*
 * VirtioGPU.cpp -- see VirtioGPU.h.
 */
#include "VirtioGPU.h"
#include <IOKit/IOLib.h>
#include <libkern/version.h>
#include <IOKit/IODeviceMemory.h>
#include <IOKit/graphics/IOFramebufferShared.h>

#define VLOG(fmt, args...) IOLog("VirtioGPU: " fmt "\n", ## args)

#undef super
#define super IOFramebuffer
OSDefineMetaClassAndStructors(org_aokvm_VirtioGPU, IOFramebuffer)

enum {
    kResFB        = 1,
    kResCursor    = 2,
    k3DFirstID    = 16,             /* contexts, resources and fences of the 3D clients follow */
    kCmdSlot      = 1024,
    kCmdRespOff   = 2048,
    kCurImgBytes  = kVGPUCursorSide * kVGPUCursorSide * 4,
    kCurSlots     = 16,
    kCurSlotBytes = 64,
    kDefaultSide  = 2048,
    kMaxSide      = 4096,
};

static const UInt16 kFixedModes[][2] = {
    { 640, 480 }, { 800, 600 }, { 1024, 768 }, { 1152, 864 }, { 1280, 720 }, { 1280, 800 },
    { 1280, 1024 }, { 1440, 900 }, { 1600, 900 }, { 1600, 1200 }, { 1680, 1050 },
    { 1920, 1080 }, { 1920, 1200 }, { 2048, 1536 }, { 2560, 1440 }, { 2560, 1600 },
};
static const UInt32 kFixedModeCount = sizeof(kFixedModes) / sizeof(kFixedModes[0]);
static const IODisplayModeID kHostModeBase = 0x100;
static const UInt32 kPowerOn = 2;       /* IOFramebuffer's highest power state */

static UInt32 propNumber(IOService * s, const char * key, UInt32 dflt)
{
    OSNumber * n = OSDynamicCast(OSNumber, s->getProperty(key));
    return n ? n->unsigned32BitValue() : dflt;
}

/* ======================================================================== */
/* Lifecycle                                                                 */

IOService * VirtioGPU::probe(IOService * provider, SInt32 * score)
{
    if (!OSDynamicCast(IOPCIDevice, provider))
        return 0;
    return super::probe(provider, score);
}

bool VirtioGPU::start(IOService * provider)
{
    fPCI = OSDynamicCast(IOPCIDevice, provider);
    if (!fPCI)
        return false;
    fRefreshMS  = 1000 / propNumber(this, "VirtioGPURefreshHz", 60);
    fHWCursor   = propNumber(this, "VirtioGPUHardwareCursor", 1) != 0;
    fEDIDOn     = propNumber(this, "VirtioGPUEDID", 1) != 0;
    fFixedModes = propNumber(this, "VirtioGPUFixedModes", 0) != 0;
    fHostMode   = kHostModeBase;
    fCurMode    = kHostModeBase;
    fPower      = kPowerOn;
    fPMUp       = false;
    fStartupMode = kHostModeBase;
    fCurLock    = IOSimpleLockAlloc();
    if (!fCurLock)
        return false;

    fWL = IOWorkLoop::workLoop();
    if (!fWL)
        return false;
    fGate  = IOCommandGate::commandGate(this);
    fShareLock = IOLockAlloc();
    fTimer = IOTimerEventSource::timerEventSource(this, &VirtioGPU::timerFired);
    fKick  = IOInterruptEventSource::interruptEventSource(this, &VirtioGPU::kickFired);
    if (!fGate || !fShareLock || !fTimer || !fKick
        || fWL->addEventSource(fGate) != kIOReturnSuccess
        || fWL->addEventSource(fTimer) != kIOReturnSuccess
        || fWL->addEventSource(fKick) != kIOReturnSuccess) {
        VLOG("work loop setup failed");
        return false;
    }

    if (!virtioStart()) {
        virtioStop();
        return false;
    }

    /* The device's INTx line: only configuration changes interrupt (used-ring
     * interrupts are switched off), and the filter reads the ISR to drop the line. */
    fIntr = IOFilterInterruptEventSource::filterInterruptEventSource(this,
                &VirtioGPU::intrFired, &VirtioGPU::intrFilter, fPCI, 0);
    if (fIntr && fWL->addEventSource(fIntr) == kIOReturnSuccess)
        fIntr->enable();
    else {
        VLOG("no interrupt source; polling for display changes");
        if (fIntr) fIntr->release();
        fIntr = 0;
    }

    setProperty("VirtioGPUMaxSize", (UInt64) ((fMaxW << 16) | fMaxH), 32);

    if (!super::start(provider)) {
        virtioStop();
        return false;
    }
    /* 0 off, 1 on, 2 automatic (what gl/install-gl.sh sets): on for Tiger and Leopard
     * with virgl. Without it GL would run on the CPU, and a compositor that does is several
     * times slower than none. */
    UInt32 accel = propNumber(this, "VirtioGPUAccelerator", 0);
    if (accel == 1 || (accel == 2 && fVirgl && (version_major == 8 || version_major == 9)))
        startAccelerator();
    VLOG("started: host %lux%lu, buffer %lux%lu, %lu modes, refresh %lu ms, cursor %s",
         fHostW, fHostH, fMaxW, fMaxH, (unsigned long) getDisplayModeCount(), fRefreshMS, fHWCursor ? "hardware" : "software");
    return true;
}

/* Stage 3: an IOAccelerator below us that names our GL plugin, found by Apple's GL stack
 * through our IOAccelTypes and IOAccelIndex (VirtioGPUAccel.h). */
void VirtioGPU::startAccelerator(void)
{
    OSString * name = OSDynamicCast(OSString, getProperty("VirtioGPUGLBundle"));
    VirtioGPUAccel * a = new VirtioGPUAccel;
    if (!a || !a->init()) {
        if (a) a->release();
        return;
    }
    if (name)
        a->setProperty("IOGLBundleName", name);
    /* WindowServer reads AccelCaps once, when its GL compositor starts, as the display's
     * caps; the display's GL path needs (caps & 3) == 3, and with no AccelCaps the display
     * is never composited with GL (Leopard CoreGraphics _CGXGLDisplayContextInitialize). */
    a->setProperty("AccelCaps", (UInt64) propNumber(this, "VirtioGPUAccelCaps", 3), 32);
    VLOG("accelerator: attach");
    if (!a->attach(this)) {
        a->release();
        return;
    }
    VLOG("accelerator: register");
    a->registerService();
    VLOG("accelerator: path");
    char path[512];
    int len = sizeof(path);
    if (a->getPath(path, &len, gIOServicePlane)) {
        setProperty("IOAccelTypes", path);
        setProperty("IOAccelIndex", (UInt64) 0, 32);
    }
    /* CoreGraphics composites a display with GL only once IOKit's IOPSAllocateBlitEngine has
     * found a 2D blit engine for it (an IOGraphicsAccelerator CFPlugIn named here, display
     * flags 0x8) and IOAccelRevision is above 1 (display flags 0x80): Tiger and Leopard
     * __MPSetDisplayFlags. Ours blits in software into the buffer, so it needs the stride. */
    OSString * ga = OSDynamicCast(OSString, getProperty("VirtioGPUBlitPlugin"));
    OSDictionary * types = ga ? OSDictionary::withCapacity(1) : 0;
    if (types) {
        types->setObject("ACCF0000-0000-0000-0000-000A2789904E", ga);
        setProperty("IOCFPlugInTypes", types);
        types->release();
        setProperty("IOAccelRevision", (UInt64) 2, 32);
        setProperty("VirtioGPURowBytes", (UInt64) fStride, 32);
    }
    fAccel = a;
    VLOG("accelerator %s, GL bundle %s, blit plugin %s", path, name ? name->getCStringNoCopy() : "(none)",
         ga ? ga->getCStringNoCopy() : "(none)");
}

void VirtioGPU::stop(IOService * provider)
{
    if (fAccel) {
        removeProperty("IOAccelTypes");
        removeProperty("IOAccelIndex");
        removeProperty("IOCFPlugInTypes");
        removeProperty("IOAccelRevision");
        fAccel->terminate();
        fAccel->release();
        fAccel = 0;
    }
    if (fTimer) fTimer->cancelTimeout();
    if (fIntr) fIntr->disable();
    virtioStop();
    super::stop(provider);
}

void VirtioGPU::free(void)
{
    if (fWL) {
        if (fIntr)  fWL->removeEventSource(fIntr);
        if (fKick)  fWL->removeEventSource(fKick);
        if (fTimer) fWL->removeEventSource(fTimer);
        if (fGate)  fWL->removeEventSource(fGate);
    }
    if (fIntr)  fIntr->release();
    if (fKick)  fKick->release();
    if (fTimer) fTimer->release();
    if (fGate)  fGate->release();
    if (fWL)    fWL->release();
    if (fCurLock) IOSimpleLockFree(fCurLock);
    if (fShareLock) IOLockFree(fShareLock);
    super::free();
}

/* Run-time tuning from user space (IORegistryEntrySetCFProperties, as root):
 * VirtioGPURefreshHz = 1..120. */
IOReturn VirtioGPU::setProperties(OSObject * properties)
{
    OSDictionary * d = OSDynamicCast(OSDictionary, properties);
    if (!d)
        return kIOReturnBadArgument;
    OSNumber * n = OSDynamicCast(OSNumber, d->getObject("VirtioGPURefreshHz"));
    if (n && n->unsigned32BitValue() >= 1 && n->unsigned32BitValue() <= 120) {
        fRefreshMS = 1000 / n->unsigned32BitValue();
        setProperty("VirtioGPURefreshHz", n);
        VLOG("refresh %lu ms", fRefreshMS);
        return kIOReturnSuccess;
    }
    n = OSDynamicCast(OSNumber, d->getObject("VirtioGPUAccelerator"));
    if (n) {
        if (n->unsigned32BitValue() && !fAccel)
            startAccelerator();
        return fAccel ? kIOReturnSuccess : kIOReturnError;
    }
    return super::setProperties(properties);
}

/* ======================================================================== */
/* virtio-gpu device setup                                                   */

bool VirtioGPU::virtioStart(void)
{
    if (!fVirtio.init(fPCI))
        return false;

    fVirtio.reset();
    fVirtio.setStatus(kVStatusAcknowledge);
    fVirtio.setStatus(kVStatusDriver);

    UInt32 f0 = fVirtio.deviceFeatures(0);
    UInt32 f1 = fVirtio.deviceFeatures(1);
    VLOG("device features 0x%08lx:%08lx%s%s", (unsigned long) f1, (unsigned long) f0,
         (f0 & kVirtioGPUFVirgl) ? " virgl" : "", (f0 & kVirtioGPUFEDID) ? " edid" : "");
    setProperty("VirtioGPUFeatures", (UInt64) f0, 32);
    if (!(f1 & kVirtioFVersion1Bit)) {
        VLOG("device does not offer VIRTIO_F_VERSION_1");
        return false;
    }
    if (!(f0 & kVirtioGPUFEDID))
        fEDIDOn = false;
    fVirgl = (f0 & kVirtioGPUFVirgl) && propNumber(this, "VirtioGPUVirgl", 1);
    f3DID = k3DFirstID;
    fVirtio.driverFeatures(0, (fEDIDOn ? kVirtioGPUFEDID : 0) | (fVirgl ? kVirtioGPUFVirgl : 0));
    fVirtio.driverFeatures(1, kVirtioFVersion1Bit);
    fVirtio.setStatus(kVStatusFeaturesOK);
    if (!(fVirtio.status() & kVStatusFeaturesOK)) {
        VLOG("device refused the features");
        return false;
    }

    if (!fVirtio.setupQueue(&fCtrlQ, 0, 64) || !fVirtio.setupQueue(&fCursorQ, 1, kCurSlots))
        return false;

    fCmdMem = IOBufferMemoryDescriptor::inTaskWithOptions(kernel_task,
                kIODirectionInOut | kIOMemoryPhysicallyContiguous, PAGE_SIZE, PAGE_SIZE);
    if (!fCmdMem || fCmdMem->prepare() != kIOReturnSuccess)
        return false;
    IOByteCount len;
    fCmdVA = (UInt8 *) fCmdMem->getBytesNoCopy();
    fCmdPA = fCmdMem->getPhysicalSegment(0, &len);

    fVirtio.setStatus(kVStatusDriverOK);
    fVirtioUp = true;

    UInt32 nscan = fVirtio.cfgRead32(kVGPUCfgNumScanouts);
    fCapsets = fVirgl ? fVirtio.cfgRead32(kVGPUCfgNumCapsets) : 0;
    setProperty("VirtioGPUVirglContexts", fVirgl);
    UInt32 ev = fVirtio.cfgRead32(kVGPUCfgEventsRead);
    if (ev)
        fVirtio.cfgWrite32(kVGPUCfgEventsClear, ev);

    fHostW = 1024; fHostH = 768;
    if (getDisplayInfo(&fHostW, &fHostH) != kIOReturnSuccess)
        VLOG("GET_DISPLAY_INFO failed; assuming 1024x768");
    VLOG("%lu scanout(s); host display %lux%lu", (unsigned long) nscan, fHostW, fHostH);
    fetchEDID();

    /* One resource big enough for every mode, square so that a rotated host display fits. */
    UInt32 side = propNumber(this, "VirtioGPUBufferSide", 0);
    if (!side) {
        side = kDefaultSide;
        if (fHostW > side) side = fHostW;
        if (fHostH > side) side = fHostH;
    }
    side = (side + 15) & ~15;
    if (side > kMaxSide) side = kMaxSide;
    for (; side >= 1024; side -= 256) {
        fFBSize = side * side * 4;
        fFBMem = IOBufferMemoryDescriptor::inTaskWithOptions(kernel_task,
                    kIODirectionInOut | kIOMemoryPhysicallyContiguous, fFBSize, PAGE_SIZE);
        if (fFBMem && fFBMem->prepare() == kIOReturnSuccess)
            break;
        if (fFBMem) fFBMem->release();
        fFBMem = 0;
    }
    if (!fFBMem) {
        VLOG("cannot allocate a framebuffer");
        return false;
    }
    fMaxW = fMaxH = side;
    fStride = side * 4;
    fFBVA = (UInt8 *) fFBMem->getBytesNoCopy();
    fFBPA = fFBMem->getPhysicalSegment(0, &len);
    /* getPhysicalSegment may report a contiguous buffer in pieces; check they join. */
    for (UInt32 off = len; off < fFBSize; off += len) {
        IOPhysicalAddress pa = fFBMem->getPhysicalSegment(off, &len);
        if (!pa || !len || pa != fFBPA + off) {
            VLOG("framebuffer is not contiguous at offset 0x%lx", (unsigned long) off);
            return false;
        }
    }
    bzero(fFBVA, fFBSize);

    if (createResource(kResFB, VIRTIO_GPU_FORMAT_X8R8G8B8_UNORM, fMaxW, fMaxH) != kIOReturnSuccess
        || attachBacking(kResFB, fFBPA, fFBSize) != kIOReturnSuccess) {
        VLOG("framebuffer resource setup failed");
        return false;
    }
    fFBResource = true;

    /* Cursor image backing (16 KiB) followed by the cursor queue's command slots. */
    fCurMem = IOBufferMemoryDescriptor::inTaskWithOptions(kernel_task,
                kIODirectionInOut | kIOMemoryPhysicallyContiguous,
                kCurImgBytes + kCurSlots * kCurSlotBytes, PAGE_SIZE);
    fCurStage = (UInt32 *) IOMalloc(kCurImgBytes);
    if (!fCurMem || fCurMem->prepare() != kIOReturnSuccess || !fCurStage) {
        fHWCursor = false;
    } else {
        fCurVA = (UInt8 *) fCurMem->getBytesNoCopy();
        fCurPA = fCurMem->getPhysicalSegment(0, &len);
        bzero(fCurVA, kCurImgBytes + kCurSlots * kCurSlotBytes);
        if (createResource(kResCursor, VIRTIO_GPU_FORMAT_B8G8R8A8_UNORM,
                           kVGPUCursorSide, kVGPUCursorSide) != kIOReturnSuccess
            || attachBacking(kResCursor, fCurPA, kCurImgBytes) != kIOReturnSuccess)
            fHWCursor = false;
    }

    return true;
}

void VirtioGPU::virtioStop(void)
{
    if (fVirtioUp)
        fVirtio.reset();          /* stops the device using our memory */
    fVirtioUp = false;
    fScanoutOn = false;
    fFBResource = false;
    fVirtio.teardownQueue(&fCtrlQ);
    fVirtio.teardownQueue(&fCursorQ);
    fVirtio.free();
    if (fCmdMem) { fCmdMem->complete(); fCmdMem->release(); fCmdMem = 0; }
    if (fFBMem)  { fFBMem->complete();  fFBMem->release();  fFBMem = 0; }
    if (fCurMem) { fCurMem->complete(); fCurMem->release(); fCurMem = 0; }
    if (fCurStage) { IOFree(fCurStage, kCurImgBytes); fCurStage = 0; }
}

/* ======================================================================== */
/* Control queue: one synchronous command at a time (callers hold the gate)  */

/* Up to two commands per kick: request i at fCmdVA + i * kCmdSlot, its response at
 * kCmdRespOff + i * kCmdSlot, descriptors 2i and 2i+1. */
IOReturn VirtioGPU::ctrlSubmit(UInt32 n, const UInt32 * reqLen, const UInt32 * respLen, UInt32 * respType)
{
    if (!fVirtioUp)
        return kIOReturnNotReady;
    for (UInt32 i = 0; i < n; i++) {
        UInt32 req = fCmdPA + i * kCmdSlot, resp = fCmdPA + kCmdRespOff + i * kCmdSlot;
        bzero(fCmdVA + kCmdRespOff + i * kCmdSlot, respLen[i]);
        fCtrlQ.setDesc(2 * i, req, reqLen[i], kVRingDescFNext, 2 * i + 1);
        fCtrlQ.setDesc(2 * i + 1, resp, respLen[i], kVRingDescFWrite, 0);
        fCtrlQ.publish(2 * i);
    }
    return ctrlWait(n, respType);
}

/* Kick n published commands and wait for all their answers. */
IOReturn VirtioGPU::ctrlWait(UInt32 n, UInt32 * respType)
{
    UInt16 want = fCtrlQ.usedSeen + n;
    fCtrlQ.kick();

    /* QEMU answers from its main loop; spin briefly, then back off. */
    for (UInt32 t = 0; t < 200000; t++) {
        if (fCtrlQ.usedIdx() == want) {
            fCtrlQ.usedSeen = want;
            IOReturn r = kIOReturnSuccess;
            for (UInt32 i = 0; i < n; i++) {
                UInt32 type = OSReadLittleInt32(fCmdVA + kCmdRespOff + i * kCmdSlot, 0);
                if (respType) respType[i] = type;
                if (type >= VIRTIO_GPU_RESP_ERR_UNSPEC) {
                    VLOG("command 0x%lx failed: 0x%lx",
                         (unsigned long) OSReadLittleInt32(fCmdVA + i * kCmdSlot, 0), (unsigned long) type);
                    r = kIOReturnError;
                }
            }
            return r;
        }
        if (t < 1000)
            IODelay(1);
        else
            IOSleep(1);
    }
    VLOG("control command 0x%lx timed out", (unsigned long) OSReadLittleInt32(fCmdVA, 0));
    fVirtioUp = false;        /* the ring state is unknown now */
    return kIOReturnTimeout;
}

IOReturn VirtioGPU::ctrlCmd(UInt32 reqLen, UInt32 respLen, UInt32 * respType)
{
    return ctrlSubmit(1, &reqLen, &respLen, respType);
}

struct Command3D { const void * req; UInt32 reqLen, dataPA, dataLen; void * resp; UInt32 respLen; };

IOReturn VirtioGPU::gatedCommand3D(OSObject * o, void * arg, void *, void *, void *)
{
    VirtioGPU * me = (VirtioGPU *) o;
    Command3D * c = (Command3D *) arg;
    if (!me->fVirtioUp)
        return kIOReturnNotReady;
    bcopy(c->req, me->fCmdVA, c->reqLen);
    bzero(me->fCmdVA + kCmdRespOff, c->respLen);
    UInt16 d = 0;
    me->fCtrlQ.setDesc(0, me->fCmdPA, c->reqLen, kVRingDescFNext, 1);
    if (c->dataLen) {
        d = 1;
        me->fCtrlQ.setDesc(1, c->dataPA, c->dataLen, kVRingDescFNext, 2);
    }
    me->fCtrlQ.setDesc(d + 1, me->fCmdPA + kCmdRespOff, c->respLen, kVRingDescFWrite, 0);
    me->fCtrlQ.publish(0);
    IOReturn r = me->ctrlWait(1, 0);
    if (c->resp)
        bcopy(me->fCmdVA + kCmdRespOff, c->resp, c->respLen);
    return r;
}

IOReturn VirtioGPU::command3D(const void * req, UInt32 reqLen, UInt32 dataPA, UInt32 dataLen, void * resp, UInt32 respLen)
{
    Command3D c = { req, reqLen, dataPA, dataLen, resp, respLen };
    if (reqLen > kCmdSlot || respLen > PAGE_SIZE - kCmdRespOff)
        return kIOReturnBadArgument;
    return fGate->runAction(&VirtioGPU::gatedCommand3D, &c);
}

bool VirtioGPU::share3D(UInt32 id, UInt32 size, UInt32 base, UInt32 row)
{
    int at = -1, f = -1;
    IOLockLock(fShareLock);
    for (int i = 0; i < kShared3D; i++) {
        if (fShared[i].refs && fShared[i].id == id) at = i;
        else if (fShared[i].refs && base && fShared[i].base == base) fShared[i].base = 0;       /* that buffer is another picture's now */
        else if (!fShared[i].refs && f < 0) f = i;
    }
    if (at < 0 && f >= 0) { at = f; fShared[f].id = id; fShared[f].refs = 1; }
    if (at >= 0) { fShared[at].size = size; fShared[at].base = base; fShared[at].row = row; }
    IOLockUnlock(fShareLock);
    return at >= 0;
}

bool VirtioGPU::find3D(UInt32 address, UInt32 * id, UInt32 * base, UInt32 * row, UInt32 * size)
{
    bool ok = false;
    IOLockLock(fShareLock);
    for (int i = 0; i < kShared3D && !ok; i++)
        if (fShared[i].refs && fShared[i].base && address >= fShared[i].base
            && address - fShared[i].base < fShared[i].row * 4 * (fShared[i].size & 0xffff)) {
            *id = fShared[i].id; *base = fShared[i].base; *row = fShared[i].row; *size = fShared[i].size; ok = true;
        }
    IOLockUnlock(fShareLock);
    return ok;
}

bool VirtioGPU::retain3D(UInt32 id)
{
    bool ok = false;
    IOLockLock(fShareLock);
    for (int i = 0; i < kShared3D && !ok; i++)
        if (fShared[i].refs && fShared[i].id == id) { fShared[i].refs++; ok = true; }
    IOLockUnlock(fShareLock);
    return ok;
}

bool VirtioGPU::release3D(UInt32 id)
{
    bool last = false;
    IOLockLock(fShareLock);
    for (int i = 0; i < kShared3D; i++)
        if (fShared[i].refs && fShared[i].id == id) { last = --fShared[i].refs == 0; break; }
    IOLockUnlock(fShareLock);
    return last;
}

static void hdrInit(void * buf, UInt32 len, UInt32 type)
{
    bzero(buf, len);
    ((struct vgpu_ctrl_hdr *) buf)->type = VLE32(type);
}

IOReturn VirtioGPU::getDisplayInfo(UInt32 * w, UInt32 * h)
{
    hdrInit(fCmdVA, sizeof(struct vgpu_ctrl_hdr), VIRTIO_GPU_CMD_GET_DISPLAY_INFO);
    UInt32 t = 0;
    IOReturn r = ctrlCmd(sizeof(struct vgpu_ctrl_hdr), sizeof(struct vgpu_resp_display_info), &t);
    if (r != kIOReturnSuccess || t != VIRTIO_GPU_RESP_OK_DISPLAY_INFO)
        return kIOReturnError;
    struct vgpu_resp_display_info * di = (struct vgpu_resp_display_info *) (fCmdVA + kCmdRespOff);
    UInt32 pw = OSSwapLittleToHostInt32(di->pmodes[0].r.width);
    UInt32 ph = OSSwapLittleToHostInt32(di->pmodes[0].r.height);
    UInt32 en = OSSwapLittleToHostInt32(di->pmodes[0].enabled);
    if (!pw || !ph)
        return kIOReturnError;
    *w = pw & ~7;             /* keep rows a multiple of 32 bytes */
    *h = ph;
    if (!en)
        VLOG("host reports scanout 0 disabled (%lux%lu)", (unsigned long) pw, (unsigned long) ph);
    return kIOReturnSuccess;
}

void VirtioGPU::fetchEDID(void)
{
    fEDIDLen = 0;
    if (!fEDIDOn)
        return;
    struct vgpu_get_edid * c = (struct vgpu_get_edid *) fCmdVA;
    hdrInit(c, sizeof(*c), VIRTIO_GPU_CMD_GET_EDID);
    c->scanout = 0;
    UInt32 t = 0;
    if (ctrlCmd(sizeof(*c), sizeof(struct vgpu_resp_edid), &t) != kIOReturnSuccess
        || t != VIRTIO_GPU_RESP_OK_EDID)
        return;
    struct vgpu_resp_edid * r = (struct vgpu_resp_edid *) (fCmdVA + kCmdRespOff);
    UInt32 len = OSSwapLittleToHostInt32(r->size);
    if (len > sizeof(fEDID))
        len = sizeof(fEDID);
    len &= ~127;
    bcopy(r->edid, fEDID, len);
    fEDIDLen = len;
    VLOG("EDID: %lu bytes", (unsigned long) len);
}

IOReturn VirtioGPU::createResource(UInt32 id, UInt32 format, UInt32 w, UInt32 h)
{
    struct vgpu_resource_create_2d * c = (struct vgpu_resource_create_2d *) fCmdVA;
    hdrInit(c, sizeof(*c), VIRTIO_GPU_CMD_RESOURCE_CREATE_2D);
    c->resource_id = VLE32(id);
    c->format = VLE32(format);
    c->width  = VLE32(w);
    c->height = VLE32(h);
    return ctrlCmd(sizeof(*c), sizeof(struct vgpu_ctrl_hdr), 0);
}

IOReturn VirtioGPU::attachBacking(UInt32 id, UInt32 pa, UInt32 len)
{
    struct vgpu_resource_attach_backing * c = (struct vgpu_resource_attach_backing *) fCmdVA;
    hdrInit(c, sizeof(*c), VIRTIO_GPU_CMD_RESOURCE_ATTACH_BACKING);
    c->resource_id = VLE32(id);
    c->nr_entries  = VLE32(1);
    c->entry[0].addr   = VLE64((UInt64) pa);
    c->entry[0].length = VLE32(len);
    return ctrlCmd(sizeof(*c), sizeof(struct vgpu_ctrl_hdr), 0);
}

IOReturn VirtioGPU::setScanout(UInt32 resource, UInt32 w, UInt32 h)
{
    struct vgpu_set_scanout * c = (struct vgpu_set_scanout *) fCmdVA;
    hdrInit(c, sizeof(*c), VIRTIO_GPU_CMD_SET_SCANOUT);
    c->r.width  = VLE32(w);
    c->r.height = VLE32(h);
    c->scanout_id  = 0;
    c->resource_id = VLE32(resource);
    IOReturn r = ctrlCmd(sizeof(*c), sizeof(struct vgpu_ctrl_hdr), 0);
    if (resource == kResFB || r == kIOReturnSuccess)
        fShown = resource == kResFB ? 0 : resource;
    return r;
}

IOReturn VirtioGPU::flushResource(UInt32 resource, UInt32 w, UInt32 h)
{
    struct vgpu_resource_flush * f = (struct vgpu_resource_flush *) fCmdVA;
    hdrInit(f, sizeof(*f), VIRTIO_GPU_CMD_RESOURCE_FLUSH);
    f->r.width  = VLE32(w);
    f->r.height = VLE32(h);
    f->resource_id = VLE32(resource);
    return ctrlCmd(sizeof(*f), sizeof(struct vgpu_ctrl_hdr), 0);
}

/* show: put resource id on the display, or mark its new frame for the next refresh.
 * Otherwise: go back to the framebuffer if id is the one shown. */
IOReturn VirtioGPU::gatedPresent3D(OSObject * o, void * idp, void * show, void *, void *)
{
    VirtioGPU * me = (VirtioGPU *) o;
    UInt32 id = (UInt32) idp, w, h;
    if (!me->fVirtioUp || !me->fScanoutOn || !me->modeSize(me->fCurMode, &w, &h))
        return kIOReturnNotReady;
    if (!show)
        return id == me->fShown ? me->setScanout(kResFB, w, h) : kIOReturnSuccess;
    if (id != me->fShown) {
        IOReturn r = me->setScanout(id, w, h);
        if (r != kIOReturnSuccess)
            return r;
        VLOG("showing resource %lu", (unsigned long) id);
    }
    me->fShownNew = true;
    return kIOReturnSuccess;
}

IOReturn VirtioGPU::transferAndFlush(UInt32 resource, UInt32 w, UInt32 h, bool flush)
{
    struct vgpu_transfer_to_host_2d * t = (struct vgpu_transfer_to_host_2d *) fCmdVA;
    hdrInit(t, sizeof(*t), VIRTIO_GPU_CMD_TRANSFER_TO_HOST_2D);
    t->r.width  = VLE32(w);
    t->r.height = VLE32(h);
    t->offset   = 0;
    t->resource_id = VLE32(resource);
    if (!flush)
        return ctrlCmd(sizeof(*t), sizeof(struct vgpu_ctrl_hdr), 0);

    struct vgpu_resource_flush * f = (struct vgpu_resource_flush *) (fCmdVA + kCmdSlot);
    hdrInit(f, sizeof(*f), VIRTIO_GPU_CMD_RESOURCE_FLUSH);
    f->r.width  = VLE32(w);
    f->r.height = VLE32(h);
    f->resource_id = VLE32(resource);
    UInt32 req[2]  = { sizeof(*t), sizeof(*f) };
    UInt32 resp[2] = { sizeof(struct vgpu_ctrl_hdr), sizeof(struct vgpu_ctrl_hdr) };
    return ctrlSubmit(2, req, resp, 0);
}

/* ======================================================================== */
/* Work loop events                                                          */

void VirtioGPU::timerFired(OSObject * o, IOTimerEventSource * t)
{
    VirtioGPU * me = (VirtioGPU *) o;
    UInt32 w, h;

    if (me->fScanoutOn && me->modeSize(me->fCurMode, &w, &h)) {
        /* a GPU picture is on the host already: only new frames need telling */
        IOReturn r = kIOReturnSuccess;
        if (!me->fShown)
            r = me->transferAndFlush(kResFB, w, h, true);
        else if (me->fShownNew) {
            me->fShownNew = false;
            r = me->flushResource(me->fShown, w, h);
        }
        if (r == kIOReturnSuccess)
            me->fFlushes++;
    }
    if (!me->fIntr || me->fISRPending) {
        me->fISRPending = 0;
        if (!me->fIntr)
            (void) me->fVirtio.readISR();
        me->checkDisplayChange();
    }
    if (me->fCurMovePending)
        me->cursorWork();
    if (me->fVBLOn && me->fVBLProc)
        (*me->fVBLProc)(me->fVBLTarget, me->fVBLRef);
    if (me->fVirtioUp)
        t->setTimeoutMS(me->fRefreshMS);
}

bool VirtioGPU::intrFilter(OSObject * o, IOFilterInterruptEventSource * s)
{
    VirtioGPU * me = (VirtioGPU *) o;
    if (!me->fVirtioUp)
        return false;
    UInt8 isr = me->fVirtio.readISR();       /* reading the ISR lowers the line */
    if (!isr)
        return false;                        /* not ours: the line may be shared */
    me->fISRPending |= isr;
    return true;
}

void VirtioGPU::intrFired(OSObject * o, IOInterruptEventSource * s, int count)
{
    VirtioGPU * me = (VirtioGPU *) o;
    if (me->fISRPending & 2) {
        me->fISRPending = 0;
        me->checkDisplayChange();
    }
}

void VirtioGPU::checkDisplayChange(void)
{
    UInt32 ev = fVirtio.cfgRead32(kVGPUCfgEventsRead);
    if (!(ev & kVGPUEventDisplay))
        return;
    fVirtio.cfgWrite32(kVGPUCfgEventsClear, ev);
    UInt32 w = fHostW, h = fHostH;
    if (getDisplayInfo(&w, &h) != kIOReturnSuccess || (w == fHostW && h == fHostH))
        return;
    VLOG("host display now %lux%lu", w, h);
    fHostW = w; fHostH = h;
    fetchEDID();
    /* A new ID for the new size: the WindowServer keeps what it learnt about a mode ID,
     * so reusing the old one would leave it drawing at the old size. */
    bool wasHost = (fCurMode == fHostMode);
    fHostMode = (fHostMode >= kHostModeBase + 0x7000) ? kHostModeBase : fHostMode + 1;
    /* The WindowServer falls back to the startup mode when its mode goes away; after a
     * host resize (the window, or the iPad turning) that should be the host's size. */
    fStartupMode = fHostMode;
    if (wasHost && fScanoutOn) {
        UInt32 mw = 0, mh = 0;
        fCurMode = fHostMode;
        modeSize(fCurMode, &mw, &mh);
        setScanout(kResFB, mw, mh);
    }
    if (fConnOn && fConnProc)
        (*fConnProc)(fConnTarget, fConnRef);
}

/* ======================================================================== */
/* Modes                                                                     */

/* Mode IDs: the host's preferred size is fHostMode (kHostModeBase and up, a new ID each
 * time the host's size changes); the fixed list is 1..kFixedModeCount. A fixed mode the
 * size of the host's is left out, and so is any mode larger than the buffer.
 *
 * The fixed list is off by default (VirtioGPUFixedModes): the WindowServer goes back to
 * the resolution it remembers for a display whenever a mode of that size is offered, so
 * with the list on, the desktop stops following the host's window or the iPad's turn. */
bool VirtioGPU::modeSize(IODisplayModeID mode, UInt32 * w, UInt32 * h)
{
    UInt32 hw = fHostW < fMaxW ? fHostW : fMaxW;
    UInt32 hh = fHostH < fMaxH ? fHostH : fMaxH;
    UInt32 mw, mh;
    if (mode == fHostMode) {
        mw = hw; mh = hh;
    } else if (fFixedModes && mode >= 1 && (UInt32) mode <= kFixedModeCount) {
        mw = kFixedModes[mode - 1][0];
        mh = kFixedModes[mode - 1][1];
        if (mw > fMaxW || mh > fMaxH || (mw == hw && mh == hh))
            return false;
    } else
        return false;
    *w = mw;
    *h = mh;
    return true;
}

IOItemCount VirtioGPU::getDisplayModeCount(void)
{
    IOItemCount n = 1;
    UInt32 w, h;
    for (UInt32 i = 1; i <= kFixedModeCount; i++)
        if (modeSize(i, &w, &h))
            n++;
    return n;
}

IOReturn VirtioGPU::getDisplayModes(IODisplayModeID * all)
{
    UInt32 w, h;
    *all++ = fHostMode;
    for (UInt32 i = 1; i <= kFixedModeCount; i++)
        if (modeSize(i, &w, &h))
            *all++ = i;
    return kIOReturnSuccess;
}

IOReturn VirtioGPU::getInformationForDisplayMode(IODisplayModeID mode, IODisplayModeInformation * info)
{
    UInt32 w, h;
    if (!modeSize(mode, &w, &h))
        return kIOReturnUnsupportedMode;
    bzero(info, sizeof(*info));
    info->nominalWidth  = w;
    info->nominalHeight = h;
    info->refreshRate   = 60 << 16;
    info->maxDepthIndex = 0;
    info->flags = kDisplayModeValidFlag | kDisplayModeSafeFlag;
    if (mode == fHostMode)
        info->flags |= kDisplayModeDefaultFlag;
    return kIOReturnSuccess;
}

const char * VirtioGPU::getPixelFormats(void)
{
    static const char formats[] = IO32BitDirectPixels "\0";
    return formats;
}

UInt64 VirtioGPU::getPixelFormatsForDisplayMode(IODisplayModeID, IOIndex)
{
    return 0;
}

IOReturn VirtioGPU::getPixelInformation(IODisplayModeID mode, IOIndex depth,
                                        IOPixelAperture aperture, IOPixelInformation * info)
{
    UInt32 w, h;
    if (aperture != kIOFBSystemAperture || depth != 0 || !modeSize(mode, &w, &h))
        return kIOReturnUnsupportedMode;
    bzero(info, sizeof(*info));
    info->bytesPerRow   = fStride;
    info->bytesPerPlane = 0;
    info->bitsPerPixel  = 32;
    info->pixelType     = kIORGBDirectPixels;
    info->componentCount   = 3;
    info->bitsPerComponent = 8;
    info->componentMasks[0] = 0x00ff0000;
    info->componentMasks[1] = 0x0000ff00;
    info->componentMasks[2] = 0x000000ff;
    strcpy(info->pixelFormat, IO32BitDirectPixels);
    info->activeWidth  = w;
    info->activeHeight = h;
    return kIOReturnSuccess;
}

IOReturn VirtioGPU::getCurrentDisplayMode(IODisplayModeID * mode, IOIndex * depth)
{
    if (mode)  *mode = fCurMode;
    if (depth) *depth = 0;
    return kIOReturnSuccess;
}

IOReturn VirtioGPU::gatedSetMode(OSObject * o, void * modep, void *, void *, void *)
{
    VirtioGPU * me = (VirtioGPU *) o;
    IODisplayModeID mode = (IODisplayModeID) modep;
    UInt32 w, h;
    if (!me->modeSize(mode, &w, &h))
        return kIOReturnUnsupportedMode;
    IOReturn r = me->setScanout(kResFB, w, h);
    if (r == kIOReturnSuccess) {
        me->fCurMode = mode;
        me->fScanoutOn = true;
        me->transferAndFlush(kResFB, w, h, true);
        VLOG("mode %ld: %lux%lu", (long) mode, w, h);
    }
    return r;
}

IOReturn VirtioGPU::setDisplayMode(IODisplayModeID mode, IOIndex depth)
{
    if (depth != 0)
        return kIOReturnUnsupportedMode;
    return fGate->runAction(&VirtioGPU::gatedSetMode, (void *) mode);
}

IOReturn VirtioGPU::setStartupDisplayMode(IODisplayModeID mode, IOIndex depth)
{
    UInt32 w, h;
    if (depth != 0 || !modeSize(mode, &w, &h))
        return kIOReturnUnsupportedMode;
    fStartupMode = mode;
    VLOG("startup mode %ld", (long) mode);
    return kIOReturnSuccess;
}

IOReturn VirtioGPU::getStartupDisplayMode(IODisplayModeID * mode, IOIndex * depth)
{
    UInt32 w, h;
    if (!modeSize(fStartupMode, &w, &h))
        fStartupMode = fHostMode;
    if (mode)  *mode = fStartupMode;
    if (depth) *depth = 0;
    return kIOReturnSuccess;
}

IOReturn VirtioGPU::getTimingInfoForDisplayMode(IODisplayModeID mode, IOTimingInformation * info)
{
    UInt32 w, h;
    if (!modeSize(mode, &w, &h))
        return kIOReturnUnsupportedMode;
    info->appleTimingID = kIOTimingIDApple_FixedRateLCD;
    info->flags = 0;          /* no detailed timing */
    return kIOReturnSuccess;
}

/* ======================================================================== */
/* Controller                                                                */

void VirtioGPU::drawTestPattern(UInt32 w, UInt32 h)
{
    /* Eight vertical bars: white, yellow, cyan, green, magenta, red, blue, black (xRGB). */
    static const UInt32 bars[8] = { 0x00ffffff, 0x00ffff00, 0x0000ffff, 0x0000ff00,
                                    0x00ff00ff, 0x00ff0000, 0x000000ff, 0x00000000 };
    for (UInt32 y = 0; y < h; y++) {
        UInt32 * row = (UInt32 *) (fFBVA + y * fStride);
        for (UInt32 x = 0; x < w; x++)
            row[x] = (y < h / 8) ? ((x * 256 / w) * 0x010101) : bars[x * 8 / w];
    }
}

IOReturn VirtioGPU::gatedEnable(OSObject * o, void *, void *, void *, void *)
{
    VirtioGPU * me = (VirtioGPU *) o;
    UInt32 w = 0, h = 0;
    if (!me->fVirtioUp)
        return kIOReturnNotReady;
    if (!me->modeSize(me->fCurMode, &w, &h)) {
        me->fCurMode = me->fHostMode;
        me->modeSize(me->fCurMode, &w, &h);
    }
    if (propNumber(me, "VirtioGPUTestPattern", 0))
        me->drawTestPattern(w, h);
    IOReturn r = me->setScanout(kResFB, w, h);
    if (r != kIOReturnSuccess)
        return r;
    me->fScanoutOn = true;
    me->transferAndFlush(kResFB, w, h, true);
    me->fTimer->setTimeoutMS(me->fRefreshMS);
    VLOG("enabled at %lux%lu", w, h);
    return kIOReturnSuccess;
}

IOReturn VirtioGPU::enableController(void)
{
    IOReturn r = fGate->runAction(&VirtioGPU::gatedEnable);
    if (r == kIOReturnSuccess)
        initPower();
    return r;
}

bool VirtioGPU::isConsoleDevice(void)
{
    return false;
}

IODeviceMemory * VirtioGPU::getApertureRange(IOPixelAperture aperture)
{
    if (aperture != kIOFBSystemAperture || !fFBMem)
        return 0;
    return IODeviceMemory::withRange(fFBPA, fFBSize);
}

/* IOGraphics holds every call from outside (the WindowServer's too) from the start of a sleep
 * until the driver reports kIOFBNotifyDidPowerOn. The order is IONDRVFramebuffer's. The host
 * keeps the device's state, so there is nothing else to do. */
void VirtioGPU::setPower(UInt32 state)
{
    if (state > kPowerOn)
        state = kPowerOn;
    if (state == fPower)
        return;
    VLOG("power %lu -> %lu", fPower, state);
    bool wasOn = (fPower == kPowerOn);
    fPower = state;
    if (wasOn) {
        handleEvent(kIOFBNotifyWillPowerOff);
        handleEvent(kIOFBNotifyDidPowerOff);
    } else if (state == kPowerOn) {
        handleEvent(kIOFBNotifyWillPowerOn);
        handleEvent(kIOFBNotifyDidPowerOn);
    }
}

/* A framebuffer driver registers itself for power changes: IOFramebuffer only joins the power
 * tree. Unregistered, it is never told that a sleep is over (see setPower). The states and
 * the calls are IONDRVFramebuffer's; kIOPMPreventSystemSleep is what that uses for a
 * card that cannot really sleep, and makes the Mac doze instead. */
void VirtioGPU::initPower(void)
{
    static IOPMPowerState states[kPowerOn + 1] = {
        { 1, kIOPMPreventSystemSleep, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 },
        { 1, kIOPMPreventSystemSleep, 0, IOPMPowerOn, 0, 0, 0, 0, 0, 0, 0, 0 },
        { 1, kIOPMPreventSystemSleep | IOPMDeviceUsable, IOPMPowerOn, IOPMPowerOn, 0, 0, 0, 0, 0, 0, 0, 0 }
    };
    if (fPMUp)
        return;
    fPMUp = true;
    registerPowerDriver(this, states, kPowerOn + 1);
    makeUsable();
    changePowerStateTo(1);
}

unsigned long VirtioGPU::maxCapabilityForDomainState(IOPMPowerFlags domain)
{
    return (domain & IOPMPowerOn) ? kPowerOn : 0;
}

unsigned long VirtioGPU::initialPowerStateForDomainState(IOPMPowerFlags domain)
{
    return (domain & IOPMPowerOn) ? kPowerOn : 0;
}

unsigned long VirtioGPU::powerStateForDomainState(IOPMPowerFlags domain)
{
    return (domain & IOPMPowerOn) ? fPower : 0;
}

IOReturn VirtioGPU::setAttribute(IOSelect attribute, UInt32 value)
{
    switch (attribute) {
    case kIOPowerAttribute:
        setPower(value);
        return kIOReturnSuccess;
    default:
        return super::setAttribute(attribute, value);
    }
}

IOReturn VirtioGPU::getAttribute(IOSelect attribute, UInt32 * value)
{
    switch (attribute) {
    case kIOHardwareCursorAttribute:
        if (!fHWCursor)
            return kIOReturnUnsupported;
        if (value) *value = 1;     /* kIOFBHWCursorSupported (IOGraphics private header) */
        return kIOReturnSuccess;
    default:
        return super::getAttribute(attribute, value);
    }
}

IOItemCount VirtioGPU::getConnectionCount(void)
{
    return 1;
}

IOReturn VirtioGPU::setAttributeForConnection(IOIndex connect, IOSelect attribute, UInt32 value)
{
    switch (attribute) {
    case kConnectionEnable:
    case kConnectionChanged:
        return kIOReturnSuccess;
    default:
        return super::setAttributeForConnection(connect, attribute, value);
    }
}

IOReturn VirtioGPU::getAttributeForConnection(IOIndex connect, IOSelect attribute, UInt32 * value)
{
    switch (attribute) {
    case kConnectionEnable:
        if (value) *value = 1;
        return kIOReturnSuccess;
    case kConnectionSupportsHLDDCSense:
        return fEDIDLen ? kIOReturnSuccess : kIOReturnUnsupported;
    case kConnectionChanged:
        /* IOGraphicsLib reuses the mode list it cached in IOFBConfig unless the driver
         * drops it here (IONDRVFramebuffer::processConnectChange does the same). */
        if (value)
            removeProperty(kIOFBConfigKey);
        return kIOReturnSuccess;
    default:
        return super::getAttributeForConnection(connect, attribute, value);
    }
}

bool VirtioGPU::hasDDCConnect(IOIndex connect)
{
    return connect == 0 && fEDIDLen != 0;
}

IOReturn VirtioGPU::getDDCBlock(IOIndex connect, UInt32 blockNumber, IOSelect blockType,
                                IOOptionBits options, UInt8 * data, IOByteCount * length)
{
    if (connect != 0 || blockType != kIODDCBlockTypeEDID || blockNumber < 1
        || blockNumber * 128 > fEDIDLen || !length || *length < 128)
        return kIOReturnUnsupported;
    bcopy(fEDID + (blockNumber - 1) * 128, data, 128);
    *length = 128;
    return kIOReturnSuccess;
}

IOReturn VirtioGPU::setGammaTable(UInt32, UInt32, UInt32, void *)
{
    return kIOReturnSuccess;
}

IOReturn VirtioGPU::setCLUTWithEntries(IOColorEntry *, UInt32, UInt32, IOOptionBits)
{
    return kIOReturnSuccess;
}

/* ======================================================================== */
/* IOGraphics interrupt clients: VBL from the refresh timer, connect changes */

IOReturn VirtioGPU::registerForInterruptType(IOSelect type, IOFBInterruptProc proc,
                                             OSObject * target, void * ref, void ** interruptRef)
{
    if (type == kIOFBVBLInterruptType) {
        fVBLProc = proc; fVBLTarget = target; fVBLRef = ref; fVBLOn = true;
        *interruptRef = (void *) &fVBLProc;
        return kIOReturnSuccess;
    }
    if (type == kIOFBConnectInterruptType) {
        fConnProc = proc; fConnTarget = target; fConnRef = ref; fConnOn = true;
        *interruptRef = (void *) &fConnProc;
        return kIOReturnSuccess;
    }
    return kIOReturnUnsupported;
}

IOReturn VirtioGPU::unregisterInterrupt(void * ref)
{
    if (ref == (void *) &fVBLProc)  { fVBLOn = false;  fVBLProc = 0;  return kIOReturnSuccess; }
    if (ref == (void *) &fConnProc) { fConnOn = false; fConnProc = 0; return kIOReturnSuccess; }
    return kIOReturnBadArgument;
}

IOReturn VirtioGPU::setInterruptState(void * ref, UInt32 state)
{
    if (ref == (void *) &fVBLProc)  { fVBLOn = (state != 0);  return kIOReturnSuccess; }
    if (ref == (void *) &fConnProc) { fConnOn = (state != 0); return kIOReturnSuccess; }
    return kIOReturnBadArgument;
}

/* ======================================================================== */
/* Hardware cursor                                                           */

IOReturn VirtioGPU::setCursorImage(void * cursorImage)
{
    if (!fHWCursor || !fCurStage)
        return kIOReturnUnsupported;

    IOHardwareCursorDescriptor desc;
    IOHardwareCursorInfo info;
    bzero(&desc, sizeof(desc));
    bzero(&info, sizeof(info));
    desc.majorVersion = kHardwareCursorDescriptorMajorVersion;
    desc.minorVersion = kHardwareCursorDescriptorMinorVersion;
    desc.height   = kVGPUCursorSide;
    desc.width    = kVGPUCursorSide;
    desc.bitDepth = 32;
    info.majorVersion = kHardwareCursorInfoMajorVersion;
    info.minorVersion = kHardwareCursorInfoMinorVersion;

    /* Called under IOGraphics' cursor spin lock: convert into the staging buffer
     * and leave the device work to the work loop. */
    IOSimpleLockLock(fCurLock);
    info.hardwareCursorData = (UInt8 *) fCurStage;
    bool ok = convertCursorImage(cursorImage, &desc, &info);
    if (ok) {
        fCurW = info.cursorWidth;
        fCurH = info.cursorHeight;
        fCurImgPending = true;
    }
    IOSimpleLockUnlock(fCurLock);
    if (!ok)
        return kIOReturnUnsupported;
    fKick->interruptOccurred(0, 0, 0);
    return kIOReturnSuccess;
}

IOReturn VirtioGPU::setCursorState(SInt32 x, SInt32 y, bool visible)
{
    if (!fHWCursor)
        return kIOReturnUnsupported;
    IOSimpleLockLock(fCurLock);
    fCurX = x;
    fCurY = y;
    fCurVisible = visible;
    fCurMovePending = true;
    IOSimpleLockUnlock(fCurLock);
    fKick->interruptOccurred(0, 0, 0);
    return kIOReturnSuccess;
}

void VirtioGPU::kickFired(OSObject * o, IOInterruptEventSource *, int)
{
    ((VirtioGPU *) o)->cursorWork();
}

bool VirtioGPU::cursorSubmit(UInt32 type, bool visible)
{
    /* Async on the cursor queue: reclaim what the device has used; the caller retries if full. */
    UInt16 used = fCursorQ.usedIdx();
    if ((UInt16) (fCursorQ.availIdx - used) >= fCursorQ.size)
        return false;
    fCursorQ.usedSeen = used;
    UInt16 slot = fCurSlot++ % fCursorQ.size;
    UInt8 * va = fCurVA + kCurImgBytes + slot * kCurSlotBytes;
    struct vgpu_update_cursor * c = (struct vgpu_update_cursor *) va;
    hdrInit(c, sizeof(*c), type);
    c->pos.scanout_id = 0;
    c->pos.x = VLE32((UInt32) fCurX);           /* the image's corner; QEMU adds the hot spot */
    c->pos.y = VLE32((UInt32) fCurY);
    c->resource_id = VLE32(visible && fCurImgLoaded ? kResCursor : 0);
    c->hot_x = VLE32(fCurHotX);
    c->hot_y = VLE32(fCurHotY);
    fCursorQ.setDesc(slot, fCurPA + kCurImgBytes + slot * kCurSlotBytes, sizeof(*c), 0, 0);
    fCursorQ.publish(slot);
    fCursorQ.kick();
    return true;
}

void VirtioGPU::cursorWork(void)
{
    if (!fVirtioUp || !fHWCursor)
        return;
    bool img = false, move = false, visible;

    IOSimpleLockLock(fCurLock);
    if (fCurImgPending) {
        /* host-order ARGB to bytes B,G,R,A in a 64x64 image */
        UInt32 * dst = (UInt32 *) fCurVA;
        bzero(dst, kCurImgBytes);
        for (UInt32 y = 0; y < fCurH && y < kVGPUCursorSide; y++)
            for (UInt32 x = 0; x < fCurW && x < kVGPUCursorSide; x++)
                dst[y * kVGPUCursorSide + x] = OSSwapInt32(fCurStage[y * fCurW + x]);
        fCurImgPending = false;
        img = true;
    }
    if (fCurMovePending) {
        fCurMovePending = false;
        move = true;
    }
    visible = fCurVisible;
    IOSimpleLockUnlock(fCurLock);

    if (img) {
        if (transferAndFlush(kResCursor, kVGPUCursorSide, kVGPUCursorSide, false) == kIOReturnSuccess) {
            if (!fCurImgLoaded)
                VLOG("cursor image %lux%lu at phys 0x%08lx", fCurW, fCurH, (unsigned long) fCurPA);
            fCurImgLoaded = true;
            fCurImgUnsent = true;
        }
        move = true;
    }
    if (!move)
        return;
    /* QEMU reads the image only in an UPDATE that names the resource, so one sent while the
     * pointer is hidden (resource 0) loses it, and the MOVE that shows the pointer brings back the old
     * image, or none. Mac OS X often sets the image while hidden: keep it for the show. */
    bool update = visible && fCurImgUnsent;
    if (update) {
        /* The hot spot is for hosts that place the pointer themselves (a touch, a trackpad): they
         * put this point under the finger. Worked out from the pointer's place, as the image can have
         * a wider margin than the WindowServer's own (hotSpot says 1,1 for Tiger's arrow, 4,4 here). */
        SInt32 hx = 0, hy = 0;
        if (priv) {
            hx = priv->cursorLoc.x - priv->screenBounds.minx - fCurX;
            hy = priv->cursorLoc.y - priv->screenBounds.miny - fCurY;
        }
        bool ok = hx >= 0 && hy >= 0 && hx < (SInt32) fCurW && hy < (SInt32) fCurH;
        fCurHotX = ok ? hx : 0;
        fCurHotY = ok ? hy : 0;
    }
    if (cursorSubmit(update ? VIRTIO_GPU_CMD_UPDATE_CURSOR : VIRTIO_GPU_CMD_MOVE_CURSOR, visible)) {
        if (update)
            fCurImgUnsent = false;
    } else
        fCurMovePending = true;     /* the refresh timer tries again */
}
