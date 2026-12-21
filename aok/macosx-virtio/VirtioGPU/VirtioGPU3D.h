/*
 * VirtioGPU3D.h -- a virgl context for one process (stage 4).
 *
 * Opened on the accelerator as kVirtioGPUContextClientType. It owns one virgl context on
 * the host and the 3D resources made in it. The GL plugin writes virgl commands into the
 * shared command buffer (memory type 0) and submits them; a resource's guest backing is
 * memory type = its ID. Commands, vertices and constants are little-endian, which is the
 * writer's job (stwbrx); pixels stay in the guest's own order, because the host knows them
 * as A8R8G8B8/X8R8G8B8 and reorders them in the transfer.
 *
 * This header is shared with user space: the part above KERNEL is the interface.
 */
#ifndef _VIRTIOGPU3D_H
#define _VIRTIOGPU3D_H

#ifdef KERNEL
#include <IOKit/IOUserClient.h>
#include <IOKit/IOBufferMemoryDescriptor.h>
#endif

enum { kVirtioGPUContextClientType = 0x200 };

enum {                              /* external methods */
    kVGPU3DInfo     = 0,            /* struct out: VGPU3DInfo */
    kVGPU3DCreate   = 1,            /* struct in: VGPU3DCreate, struct out: VGPU3DResource */
    kVGPU3DDestroy  = 2,            /* scalar in: resource ID */
    kVGPU3DTransfer = 3,            /* struct in: VGPU3DTransfer */
    kVGPU3DSubmit   = 4,            /* scalars in: bytes of the command buffer, wait for the GPU */
    kVGPU3DPresent  = 5,            /* scalar in: resource ID to show on the display, 0 = the framebuffer */
    kVGPU3DMethods  = 6
};

enum { kVGPU3DCommandBytes = 256 * 1024, kVGPU3DMaxResources = 2048 };

struct VGPU3DInfo {
    UInt32 context;                 /* the virgl context ID */
    UInt32 capset, capsetVersion;   /* what the host offers (2 = virgl2), 0 = none */
    UInt32 capsetBytes;
    UInt32 commandBytes;            /* size of memory type 0 */
    UInt32 displayWidth, displayHeight; /* the display mode now */
};

struct VGPU3DCreate {               /* as RESOURCE_CREATE_3D */
    UInt32 target, format, bind, width, height, depth, arraySize, lastLevel, samples, flags;
    UInt32 backingBytes;            /* guest memory to attach, 0 = none */
};

struct VGPU3DResource { UInt32 id, backingBytes; };

struct VGPU3DTransfer {             /* as TRANSFER_TO_HOST_3D / TRANSFER_FROM_HOST_3D */
    UInt32 id, fromHost, level, x, y, z, w, h, d, offset, stride, layerStride;
};

#ifdef KERNEL
#define VirtioGPUContextClient org_aokvm_VirtioGPUContextClient
class org_aokvm_VirtioGPU;

class VirtioGPUContextClient : public IOUserClient
{
    OSDeclareDefaultStructors(org_aokvm_VirtioGPUContextClient)
    IOExternalMethod            fMethods[kVGPU3DMethods];
    org_aokvm_VirtioGPU *       fGPU;
    IOLock *                    fLock;
    UInt32                      fContext;       /* 0 = none (or closed) */
    VGPU3DInfo                  fInfo;
    IOBufferMemoryDescriptor *  fCommands;
    struct { UInt32 id; IOBufferMemoryDescriptor * mem; } fRes[kVGPU3DMaxResources];

    IOReturn simple(UInt32 type, UInt32 ctx, UInt32 id);
    IOReturn attach(UInt32 id, IOBufferMemoryDescriptor * mem);
    void     destroySlot(UInt32 slot);
    void     closeContext(void);
public:
    virtual bool start(IOService * provider);
    virtual void stop(IOService * provider);
    virtual void free(void);
    virtual IOReturn clientClose(void);
    virtual IOReturn clientMemoryForType(UInt32 type, IOOptionBits * options, IOMemoryDescriptor ** memory);
    virtual IOExternalMethod * getTargetAndMethodForIndex(IOService ** target, UInt32 index);

    IOReturn info(void * out, IOByteCount * outSize);
    IOReturn create(void * in, void * out, IOByteCount inSize, IOByteCount * outSize);
    IOReturn destroy(UInt32 id);
    IOReturn transfer(void * in, IOByteCount inSize);
    IOReturn submit(UInt32 bytes, UInt32 wait);
    IOReturn present(UInt32 id);
};
#endif /* KERNEL */
#endif
