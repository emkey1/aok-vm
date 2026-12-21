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

#define VirtioGPUAccel org_aokvm_VirtioGPUAccel

class VirtioGPUAccel : public IOAccelerator
{
    OSDeclareDefaultStructors(org_aokvm_VirtioGPUAccel)
};

#endif
