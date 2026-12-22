/* VirtioGPUAccel.cpp -- see VirtioGPUAccel.h */
#include "VirtioGPUAccel.h"
#include "VirtioGPU.h"
#include "VirtioGPUSurface.h"
#include "VirtioGPU3D.h"

#define super IOAccelerator
OSDefineMetaClassAndStructors(org_aokvm_VirtioGPUAccel, IOAccelerator)

bool VirtioGPUAccel::init(OSDictionary * dict)
{
    if (!super::init(dict))
        return false;
    bzero(fSurfaces, sizeof(fSurfaces));
    fSurfLock = IOLockAlloc();
    return fSurfLock != 0;
}

void VirtioGPUAccel::free(void)
{
    if (fSurfLock) IOLockFree(fSurfLock);
    super::free();
}

void VirtioGPUAccel::addSurface(VirtioGPUSurface * s)
{
    IOLockLock(fSurfLock);
    for (int i = 0; i < kMaxSurfaces; i++)
        if (!fSurfaces[i]) { fSurfaces[i] = s; break; }
    IOLockUnlock(fSurfLock);
}

void VirtioGPUAccel::removeSurface(VirtioGPUSurface * s)
{
    IOLockLock(fSurfLock);
    for (int i = 0; i < kMaxSurfaces; i++)
        if (fSurfaces[i] == s) fSurfaces[i] = 0;
    IOLockUnlock(fSurfLock);
}

VirtioGPUSurface * VirtioGPUAccel::copySurface(UInt32 id)
{
    VirtioGPUSurface * s = 0;
    IOLockLock(fSurfLock);
    for (int i = 0; i < kMaxSurfaces && !s; i++)
        if (fSurfaces[i] && fSurfaces[i]->surfaceID() == id) { s = fSurfaces[i]; s->retain(); }
    IOLockUnlock(fSurfLock);
    return s;
}

IOReturn VirtioGPUAccel::newUserClient(task_t owningTask, void * securityID, UInt32 type, IOUserClient ** handler)
{
    IOUserClient * c;
    if (type == kIOAccelSurfaceClientType)
        c = new VirtioGPUSurface;
    else if (type == kVirtioGPUBufferClientType)
        c = new VirtioGPUBufferClient;
    else if (type == kVirtioGPUContextClientType)
        c = new VirtioGPUContextClient;
    else
        return kIOReturnUnsupported;
    if (!c || !c->initWithTask(owningTask, securityID, type) || !c->attach(this)) {
        if (c) c->release();
        return kIOReturnNoMemory;
    }
    if (!c->start(this)) {
        c->detach(this);
        c->release();
        return kIOReturnNoDevice;
    }
    *handler = c;
    return kIOReturnSuccess;
}

#undef super
#define super IOUserClient
OSDefineMetaClassAndStructors(org_aokvm_VirtioGPUBufferClient, IOUserClient)

IOReturn VirtioGPUBufferClient::clientClose(void)
{
    if (!isInactive())
        terminate();
    return kIOReturnSuccess;
}

bool VirtioGPUBufferClient::initWithTask(task_t owningTask, void * securityID, UInt32 type)
{
    fTask = owningTask;
    return super::initWithTask(owningTask, securityID, type);
}

bool VirtioGPUBufferClient::start(IOService * provider)
{
    if (!super::start(provider))
        return false;
    bzero(fMethods, sizeof(fMethods));
    fMethods[0].object = this;
    fMethods[0].func = (IOMethod) &VirtioGPUBufferClient::surfaceInfo;
    fMethods[0].flags = kIOUCScalarIScalarO;
    fMethods[0].count0 = 1; fMethods[0].count1 = 5;
    fMethods[1].object = this;
    fMethods[1].func = (IOMethod) &VirtioGPUBufferClient::flushSurface;
    fMethods[1].flags = kIOUCScalarIScalarO;
    fMethods[1].count0 = 1; fMethods[1].count1 = 0;
    fMethods[2].object = this;
    fMethods[2].func = (IOMethod) &VirtioGPUBufferClient::surfaceClientAddress;
    fMethods[2].flags = kIOUCScalarIScalarO;
    fMethods[2].count0 = 1; fMethods[2].count1 = 1;
    return true;
}

IOExternalMethod * VirtioGPUBufferClient::getTargetAndMethodForIndex(IOService ** target, UInt32 index)
{
    if (index >= 3)
        return 0;
    *target = this;
    return &fMethods[index];
}

IOReturn VirtioGPUBufferClient::surfaceInfo(UInt32 id, UInt32 * x, UInt32 * y, UInt32 * w, UInt32 * h, UInt32 * rowBytes)
{
    VirtioGPUAccel * a = OSDynamicCast(VirtioGPUAccel, getProvider());
    VirtioGPUSurface * s = a ? a->copySurface(id) : 0;
    if (!s)
        return kIOReturnNotFound;
    IOAccelBounds b;
    bool ok = s->geometry(&b, rowBytes);
    s->release();
    *x = b.x; *y = b.y; *w = b.w; *h = b.h;
    return ok ? kIOReturnSuccess : kIOReturnNotReady;
}

/* Leopard's WindowServer gives its own memory for what it draws off the display (the menu bar's backdrop, the
 * Dock's reflection) and reads it there afterwards, so the plugin draws right there, with no
 * mapping of ours. */
IOReturn VirtioGPUBufferClient::surfaceClientAddress(UInt32 id, UInt32 * address)
{
    VirtioGPUAccel * a = OSDynamicCast(VirtioGPUAccel, getProvider());
    VirtioGPUSurface * s = a ? a->copySurface(id) : 0;
    if (!s)
        return kIOReturnNotFound;
    IOReturn r = s->clientAddress(fTask, address);
    s->release();
    return r;
}

IOReturn VirtioGPUBufferClient::flushSurface(UInt32 id)
{
    VirtioGPUAccel * a = OSDynamicCast(VirtioGPUAccel, getProvider());
    VirtioGPUSurface * s = a ? a->copySurface(id) : 0;
    if (!s)
        return kIOReturnNotFound;
    IOReturn r = s->flush(1, 0);
    s->release();
    return r;
}

IOReturn VirtioGPUBufferClient::clientMemoryForType(UInt32 type, IOOptionBits * options, IOMemoryDescriptor ** memory)
{
    IOService * accel = getProvider();
    IOMemoryDescriptor * m = 0;
    if (type >= kVirtioGPUSurfaceMemory) {
        VirtioGPUAccel * a = OSDynamicCast(VirtioGPUAccel, accel);
        VirtioGPUSurface * s = a ? a->copySurface(type - kVirtioGPUSurfaceMemory) : 0;
        if (s) { m = s->copyBacking(); s->release(); }
        if (!m)
            return kIOReturnNotFound;
        *memory = m;            /* copyBacking retained it for us */
        *options = 0;
        return kIOReturnSuccess;
    }
    VirtioGPU * fb = accel ? OSDynamicCast(VirtioGPU, accel->getProvider()) : 0;
    m = fb ? fb->buffer() : 0;
    if (type != 0 || !m)
        return kIOReturnBadArgument;
    m->retain();
    *memory = m;
    *options = 0;
    return kIOReturnSuccess;
}
