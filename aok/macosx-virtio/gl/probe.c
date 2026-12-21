/* probe.c -- in the guest: each renderer's CGL properties beside GLEngine's raw gli renderer
 * info record, to name the fields CoreGraphics' compositor tests.
 * cc -o probe probe.c -framework OpenGL -framework ApplicationServices */
#include <stdio.h>
#include <stdint.h>
#include <dlfcn.h>
#include <OpenGL/OpenGL.h>
#include <ApplicationServices/ApplicationServices.h>

static const struct { int p; const char *n; } props[] = {
    {kCGLRPRendererID, "RendererID"}, {kCGLRPAccelerated, "Accelerated"},
    {kCGLRPOffScreen, "OffScreen"}, {kCGLRPFullScreen, "FullScreen"}, {kCGLRPWindow, "Window"},
    {kCGLRPBackingStore, "BackingStore"}, {kCGLRPRobust, "Robust"}, {kCGLRPCompliant, "Compliant"},
    {kCGLRPMultiScreen, "MultiScreen"}, {kCGLRPMPSafe, "MPSafe"}, {kCGLRPDisplayMask, "DisplayMask"},
    {kCGLRPBufferModes, "BufferModes"}, {kCGLRPColorModes, "ColorModes"},
    {kCGLRPAccumModes, "AccumModes"}, {kCGLRPDepthModes, "DepthModes"},
    {kCGLRPStencilModes, "StencilModes"}, {kCGLRPMaxAuxBuffers, "MaxAuxBuffers"},
    {kCGLRPMaxSampleBuffers, "MaxSampleBuffers"}, {kCGLRPMaxSamples, "MaxSamples"},
    {kCGLRPSampleModes, "SampleModes"}, {kCGLRPSampleAlpha, "SampleAlpha"},
    {kCGLRPVideoMemory, "VideoMemory"}, {kCGLRPTextureMemory, "TextureMemory"},
    {kCGLRPGPUVertProcCapable, "GPUVertProc"}, {kCGLRPGPUFragProcCapable, "GPUFragProc"},
    {kCGLRPRendererCount, "RendererCount"},
};

int main(void)
{
    CGDirectDisplayID d[8]; CGDisplayCount n = 0;
    CGGetActiveDisplayList(8, d, &n);
    GLuint all = 0;
    for (unsigned i = 0; i < n; i++) {
        GLuint m = CGDisplayIDToOpenGLDisplayMask(d[i]); all |= m;
        printf("display %u id 0x%x mask 0x%x main %d gl-accel %d\n", i, d[i], m,
               CGDisplayIsMain(d[i]), CGDisplayUsesOpenGLAcceleration(d[i]));
    }
    CGLRendererInfoObj ri; GLint nr = 0;
    CGLError e = CGLQueryRendererInfo(all, &ri, &nr);
    printf("CGLQueryRendererInfo(0x%x) = %d, %d renderers\n", all, e, nr);
    for (int r = 0; r < nr; r++) {
        printf("renderer %d:", r);
        for (unsigned k = 0; k < sizeof props / sizeof props[0]; k++) {
            GLint v = 0;
            if (CGLDescribeRenderer(ri, r, props[k].p, &v) == 0) printf(" %s=0x%x", props[k].n, v);
        }
        printf("\n");
    }
    void *h = dlopen("/System/Library/Frameworks/OpenGL.framework/Resources/GLEngine.bundle/GLEngine", RTLD_LAZY);
    int (*q)(void **, uint32_t) = h ? dlsym(h, "gliQueryRendererInfo") : 0;
    if (q) {
        void *info = 0; int r = q(&info, all);
        printf("gliQueryRendererInfo = %d\n", r);
        for (uint32_t *p = info; p; p = (uint32_t *)p[0]) {
            printf("gli record %p:", p);
            for (int w = 0; w < 24; w++) printf(" %02x:%08x", w * 4, p[w]);
            printf("\n");
        }
    }
    return 0;
}
