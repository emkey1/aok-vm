/*
 * VirtioGPUAccel.h -- the IOAccelerator that names our OpenGL plugin (stage 3).
 *
 * Apple's GL stack finds a display's renderer plugin this way: the framebuffer's
 * IOAccelTypes property is the registry path of an IOAccelerator and IOAccelIndex its
 * index (IOKit's IOAccelFindAccelerator), and GLEngine loads
 * /System/Library/Extensions/<IOGLBundleName>.bundle/Contents/MacOS/<IOGLBundleName>
 * for the display, IOGLBundleName read from that accelerator. Nothing here talks to the
 * device yet; the GL plugin forwards to Apple's software renderer.
 */
#ifndef _VIRTIOGPUACCEL_H
#define _VIRTIOGPUACCEL_H

#include <IOKit/graphics/IOAccelerator.h>
#include <IOKit/IOUserClient.h>

#define VirtioGPUAccel org_aokvm_VirtioGPUAccel

class VirtioGPUAccel : public IOAccelerator
{
    OSDeclareDefaultStructors(org_aokvm_VirtioGPUAccel)
public:
    virtual IOReturn newUserClient(task_t owningTask, void * securityID, UInt32 type, IOUserClient ** handler);
};

/* A private client type on the accelerator (type 0 is IOAccel's surface client) */
enum { kVirtioGPUBufferClientType = 0x100 };

/* Opened on the accelerator as kVirtioGPUBufferClientType: maps the framebuffer's whole buffer (memory type 0)
 * for the 2D blit plugin, AOKVirtioGA, which blits in software inside the WindowServer.
 * IOFramebuffer's own server connection is the WindowServer's alone, and its shared one
 * maps no VRAM. */
#define VirtioGPUBufferClient org_aokvm_VirtioGPUBufferClient

class VirtioGPUBufferClient : public IOUserClient
{
    OSDeclareDefaultStructors(org_aokvm_VirtioGPUBufferClient)
public:
    virtual IOReturn clientClose(void);
    virtual IOReturn clientMemoryForType(UInt32 type, IOOptionBits * options, IOMemoryDescriptor ** memory);
};

#endif
