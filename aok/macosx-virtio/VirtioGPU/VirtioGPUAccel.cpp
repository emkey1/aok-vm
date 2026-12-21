/* VirtioGPUAccel.cpp -- see VirtioGPUAccel.h */
#include "VirtioGPUAccel.h"
#include "VirtioGPU.h"
#include "VirtioGPUSurface.h"

#define super IOAccelerator
OSDefineMetaClassAndStructors(org_aokvm_VirtioGPUAccel, IOAccelerator)

IOReturn VirtioGPUAccel::newUserClient(task_t owningTask, void * securityID, UInt32 type, IOUserClient ** handler)
{
    IOUserClient * c;
    if (type == kIOAccelSurfaceClientType)
        c = new VirtioGPUSurface;
    else if (type == kVirtioGPUBufferClientType)
        c = new VirtioGPUBufferClient;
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

IOReturn VirtioGPUBufferClient::clientMemoryForType(UInt32 type, IOOptionBits * options, IOMemoryDescriptor ** memory)
{
    IOService * accel = getProvider();
    VirtioGPU * fb = accel ? OSDynamicCast(VirtioGPU, accel->getProvider()) : 0;
    IOMemoryDescriptor * m = fb ? fb->buffer() : 0;
    if (type != 0 || !m)
        return kIOReturnBadArgument;
    m->retain();
    *memory = m;
    *options = 0;
    return kIOReturnSuccess;
}
