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

class org_aokvm_VirtioGPUSurface;

class VirtioGPUAccel : public IOAccelerator
{
    OSDeclareDefaultStructors(org_aokvm_VirtioGPUAccel)
    enum { kMaxSurfaces = 128 };
    IOLock *                    fSurfLock;
    org_aokvm_VirtioGPUSurface * fSurfaces[kMaxSurfaces];
public:
    virtual bool init(OSDictionary * dict = 0);
    virtual void free(void);
    virtual IOReturn newUserClient(task_t owningTask, void * securityID, UInt32 type, IOUserClient ** handler);
    /* surfaces by their ID (the CGS surface ID SetIDMode gives), for the GL plugin */
    void addSurface(org_aokvm_VirtioGPUSurface * s);
    void removeSurface(org_aokvm_VirtioGPUSurface * s);
    org_aokvm_VirtioGPUSurface * copySurface(UInt32 id);       /* retained, or 0 */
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
    IOExternalMethod fMethods[3];
    task_t fTask;
public:
    /* memory type 0: the framebuffer's buffer; kVirtioGPUSurfaceMemory + ID: that surface's backing */
    enum { kVirtioGPUSurfaceMemory = 0x10000 };
    virtual bool initWithTask(task_t owningTask, void * securityID, UInt32 type);
    virtual bool start(IOService * provider);
    virtual IOReturn clientClose(void);
    virtual IOReturn clientMemoryForType(UInt32 type, IOOptionBits * options, IOMemoryDescriptor ** memory);
    virtual IOExternalMethod * getTargetAndMethodForIndex(IOService ** target, UInt32 index);
    /* method 0: a surface's bounds and row bytes; method 1: flush a surface to the display;
     * method 2: where its pixels are in the caller's own memory, or 0 */
    IOReturn surfaceInfo(UInt32 id, UInt32 * x, UInt32 * y, UInt32 * w, UInt32 * h, UInt32 * rowBytes);
    IOReturn flushSurface(UInt32 id);
    IOReturn surfaceClientAddress(UInt32 id, UInt32 * address);
};

#endif
