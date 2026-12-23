# A GPU for Mac OS X on the Power Mac, through virtio-gpu (2026-12-20)

A research and design note. Question: what would it take to give Mac OS X 10.4 Tiger
and 10.5 Leopard (PowerPC, 32-bit big-endian, QEMU `mac99,via=pmu`) Quartz Extreme and
hardware OpenGL with our own drivers on QEMU's virtio-gpu, reaching the iPad's GPU
through virglrenderer (ANGLE/Metal), the path Linux guests already use? This is
"Route 2". "Route 1", emulating an ATI Radeon 3D engine so Apple's own drivers run,
is compared in section 6.

Marks used below:
- **[V]** verified in this study: a symbol dump, a disassembly, a file read or a
  boot on m6. The dumps are in `macosx-virtio-gpu/` beside this file.
- **[R]** read in a public source at the cited URL, not checked further.
- **[I]** inferred. Treat as a hypothesis.

**Status, 2026-12-20 (later the same day).** The user approved stages 0–2 and settled
the decisions in section 8. The stage 2 driver exists and runs on Tiger:
`aok/macosx-virtio/README.md` covers the kext, its tests and the numbers. G0.2 and G1
have passed on Tiger 10.4.11 and Leopard 10.5.8 (the user's iPad image, copied to m6),
and so has G2.1 except sleep/wake: the virtio display runs as the main display, follows
host resizes and rotation, and has a hardware cursor. G2.2 (the app on the iPad) passed
on 2026-12-21: with two displays and no agent spice-server kept the mouse relative and passed
no resizes on, so QEMU now stands in for the agent (the README's "G2.2"). Damage tracking is
not done.

## 1. Short answer

**Feasible, but only the first half is cheap.** In order of risk:

1. **Display and transport (low risk).** A virtio-gpu device on mac99 gets its 64-bit
   modern BAR placed below 4 GB by OpenBIOS. Tiger boots with it next to the std VGA,
   and its IOPCIFamily publishes the device with that BAR [V]. Apple's kernel headers for the framebuffer, PCI and accelerator families are
   public (APSL) [R]. A virtio 1.0 transport in a PPC kext is ordinary driver work: a
   few thousand lines, byte-swapped with `lwbrx`/`stwbrx`.
2. **Window-server side of Quartz Extreme (medium risk).** The kernel interface the
   WindowServer uses is public: `IOAccelSurfaceConnect.h`, `IOAccelTypes.h` and
   IOKitUser's `IOAccelSurfaceControl.c` [R]. CoreGraphics imports exactly those
   `IOAccel*` calls [V].
3. **The GL driver plugin (high risk, the real unknown).** Mac OS X's GL stack loads a
   renderer bundle named by the accelerator's `IOGLBundleName` property. It resolves a
   fixed set of `gld*` entry points: 63 on Tiger, 66 on Leopard. Every PowerPC driver
   exports identical sets, and so does Apple's own software renderer [V]. The names
   are known. The **signatures and shared structures** (the context, pixel format,
   texture, dispatch table and renderer-info layouts that GLEngine and the plugin
   share) are not public anywhere. Two projects tried (VMsvga2's GL branch, a Panther
   Rage128 project) and left them half-decoded [R]. They have to be reverse-engineered
   from Apple's PowerPC binaries. This is months of work, and GLEngine's internal
   structures differ between 10.4 and 10.5, possibly between point releases [I].

**What a Quartz-Extreme-only milestone needs** is far less than OpenGL 2.1. The
WindowServer's compositor drives GLEngine directly through the `gli*` entry points
[V]: textured, blended quads with window-sized rectangle textures. Shaders, GLSL and
Core Image are not needed for it. A plugin that does that subset, with GLEngine's
CPU paths covering the rest, is a meaningful first GL milestone. It takes window
compositing off the emulated CPU, which is where Tiger and Leopard spend much of their
time on the iPad's interpreter [I].

**Recommendation: go, staged, with a hard checkpoint after stage 3.** Stages 0 to 2
(section 7) are cheap and useful on their own: a virtio-gpu display driver that
replaces the NDRV, with any mode, a hardware cursor and fast damage-only updates. Stage
3 is a two-to-three-week reverse-engineering spike on the `gld*` ABI, with a clear
pass/fail: a plugin of our own that GLEngine loads, that the compositor uses and that
draws one window through virgl. Commit to QE (stage 4) only if it passes. Full GL 2.1
for applications (stage 5) is a separate, much larger decision. Route 1 is not
cheaper (section 6).

## 2. What runs today, and what the guest expects

- Mac OS X on our mac99 drives QEMU's std VGA through `qemu_vga.ndrv` (aok/ndrv), under
  IOGraphics' `IONDRVFramebuffer`. There is no `IOAccelerator` in the registry, so
  CoreGraphics composites every window on the CPU. "Quartz Extreme: Not supported".
- Apple's hardware drivers split the GPU in two on the same `IOPCIDevice` [V, from the
  Info.plists of ATIRadeon8500.kext, ATIRage128.kext and GeForce.kext on Tiger 10.4.11]:
  - the **framebuffer**: the card's NDRV under `IONDRVFramebuffer`, or a native
    `IOFramebuffer` subclass;
  - the **accelerator**: a separate kext that matches the same `IOPCIDevice` with
    `IOMatchCategory = IOAccelerator` (so both attach) and `IOClass` = an `IOAccelerator`
    subclass. It publishes `IOGLBundleName` (a bundle in /System/Library/Extensions) and
    `IOCFPlugInTypes { ACCF0000-0000-0000-0000-000a2789904e = <name>GA.plugin }` (a 2D
    plugin).
- So the NDRV we have can stay the framebuffer for the first stages, while a new kext
  of ours becomes the accelerator. That is how ATI's own PowerPC drivers work.

The guest images used for the dumps: `m6:~/aok-vm-bench/macs/tiger.qcow2` (10.4.11,
`xnu-792.24.17~1/RELEASE_PPC`, IOGraphics source version 179.2.1) and
`m6:~/aok-vm-bench/leopard/leopard.qcow2` (10.5.0, `xnu-1228~1`, IOGraphics 233)
[V]. They were converted to raw copies and mounted read-only (`hdiutil attach
-readonly`, `mount -t hfs -o rdonly`). Neither image has /Developer [V].

## 3. The display driver (IOKit)

### 3.1 Device and machine

- **Device choice.** `virtio-gpu-pci` (1af4:1050) is built into our PPC engine.
  `virtio-vga` is not: it is opt-in per board in Kconfig (`config VIRTIO_VGA`,
  "enabled by specific boards", hw/display/Kconfig:107), and mac99 doesn't select it
  [V]. Two layouts work:
  - **(a) std VGA + virtio-gpu-pci**, two PCI functions. The NDRV keeps the console and
    boot picture. Our kext adds the accelerator on the virtio function, and later takes
    the display over with `SET_SCANOUT`. **Verified to boot:** Tiger 10.4.11 reaches the
    desktop with `-device VGA,edid=on -device virtio-gpu-pci`.
  - **(b) virtio-vga**: one function that is std-VGA compatible. BAR0 is VRAM. BAR2
    holds the stdvga MMIO registers, with the virtio regions moved to its end. A
    `big-endian-framebuffer` property exists (hw/display/virtio-vga.c:100-160) [V].
    Needs `imply VIRTIO_VGA` for MAC_NEWWORLD and the NDRV taught its PCI ID. It mirrors
    the ATI single-card model most closely. QEMU then switches its console from VGA to
    virtio scanout when the guest enables a scanout [R: virtio_vga_base_update].
  Start with (a): no QEMU change. Move to (b) only if two display functions confuse
  Displays or the app.
- **PCI window.** The Uni-North PCI MMIO hole is 256 MiB at 0x80000000, with no 64-bit
  window (hw/pci-host/uninorth.c:150-157) [V]. virtio-gpu-pci forces virtio 1.0
  (modern only, no legacy I/O BAR). Its modern BAR is BAR4, 64-bit prefetchable, 16 KiB
  (hw/virtio/virtio-pci.c:2116-2119) [V]. **OpenBIOS places it below 4 GB:** `info pci`
  on the running Tiger shows `BAR4: 64 bit prefetchable memory at 0x82020000`, for
  both virtio-gpu-pci and virtio-tablet-pci [V]. **Tiger's IOPCIFamily accepts it:**
  inside the guest, `ioreg -c IOPCIDevice` shows `pci1af4,1050@F` registered and
  matched, `device-id = <00001050>`, `assigned-addresses` with phys.hi `0xc3007820`
  (64-bit memory, BAR4) at 0x82020000, length 0x4000, and an `IODeviceMemory` range of
  16384 bytes at 0x82020000 [V]. (ioreg prints the address sign-extended,
  18446744071595753472 = 0xFFFFFFFF82020000, the same way as the working VGA's
  0x81000000.) Actually mapping it from a kext is check G0.2.
- **Blob resources / hostmem.** virtio-gpu's `hostmem` BAR (for blob resources and
  zero-copy mapping) is a 64-bit BAR of configurable size. It must fit in the 256 MiB
  hole beside the 16 MiB VGA VRAM [I]. 64 MiB is a sane maximum. Stage 4 can do
  without blobs (classic `TRANSFER_TO_HOST_3D` copies).

### 3.2 virtio from a big-endian PPC kext

- **Transport.** Virtio 1.0 PCI: find the vendor capabilities (common, notify, ISR,
  device config) in config space through `IOPCIDevice::configRead32`, then map BAR4
  with `IOPCIDevice::mapDeviceMemoryWithRegister(kIOPCIConfigBaseAddress4)`. Two
  virtqueues: controlq and cursorq. Split rings (the packed ring is optional).
  - All ring and config fields are little-endian. Use `OSSwapHostToLittleInt32`/
    `OSReadLittleInt32` (libkern/OSByteOrder.h, in xnu-792 and xnu-1228), which compile
    to `lwbrx`/`stwbrx` on PPC [I].
  - The command structs in `virtio_gpu.h` are LE. Build them with explicit swaps;
    never cast a host struct.
- **DMA.** Descriptors need physical addresses. Use `IOBufferMemoryDescriptor` with
  `kIOMemoryPhysicallyContiguous` for the rings, and `IOMemoryDescriptor::prepare()` plus
  `getPhysicalSegment()` for resource backing (`RESOURCE_ATTACH_BACKING` takes a scatter
  list, so the backing need not be contiguous). mac99 has no IOMMU in QEMU, so physical
  equals bus address [I]. On 10.4 `getPhysicalSegment` returns 32-bit addresses, which
  is fine with ≤2 GB of guest RAM.
- **Interrupts.** INTx through `IOInterruptEventSource` on the PCI nub. Read the ISR
  register to acknowledge. MSI-X is not available to Tiger's IOPCIFamily [I] and isn't
  needed.
- **Precedent.** classicvirtio (Elliot Nunn, MIT) drives virtio-pci from Classic Mac OS
  PPC drivers. Its GPU NDRV was removed in favour of another approach, and it has no Mac
  OS X kext [R: https://github.com/elliotnunn/classicvirtio]. Its virtqueue code is a
  useful reference for the PPC/LE handling. No virtio driver of any kind is known for
  PowerPC Mac OS X [R: absence, not exhaustive].

### 3.3 The framebuffer itself (stage 2)

An `IOFramebuffer` subclass in its own kext, matched on the virtio-gpu `IOPCIDevice`
(`IOPCIMatch 0x10501af4`), or on the `display` node OpenBIOS makes for it. The methods
a Tiger/Leopard `IOFramebuffer` must implement are in IOGraphics'
`IOKit/graphics/IOFramebuffer.h` [R: IOGraphics-179, apple-oss-distributions on GitHub]:

- `enableController`, `getApertureRange` (the framebuffer memory: here a wired,
  guest-RAM `IOBufferMemoryDescriptor`, attached as the backing of a 2D virtio-gpu
  resource), `getVRAMRange`, `getPixelFormats`, `getDisplayModeCount`/`getDisplayModes`,
  `getInformationForDisplayMode`, `getPixelInformation`, `getCurrentDisplayMode`,
  `setDisplayMode`, `getStartupDisplayMode`, `setAttribute`/`getAttribute`
  (power, `kIOVRAMSaveAttribute`), `getAttributeForConnection`/`setAttributeForConnection`
  (`kConnectionEnable`, `kConnectionSupportsHLDDCSense`, EDID through
  `hasDDCConnect`/`getDDCBlock`), `setGammaTable`, `setCLUTWithEntries` (8-bit modes).
- **Modes:** from `VIRTIO_GPU_CMD_GET_DISPLAY_INFO` (the host's preferred size) plus
  `GET_EDID`. Any size, so the iPad-shaped screen that aok/ndrv needed EDID tricks for
  comes for free. Re-read on `VIRTIO_GPU_EVENT_DISPLAY` (config-change interrupt) to
  follow the iPad's rotation.
- **Pixel format:** Mac OS X wants 32-bit big-endian xRGB in memory (bytes x,R,G,B) [I:
  as the NDRV's `kIO32ARGBPixelFormat`]. virtio-gpu's format names are in memory
  order: QEMU maps `VIRTIO_GPU_FORMAT_X8R8G8B8_UNORM` to `PIXMAN_BE_x8r8g8b8`
  (include/hw/virtio/virtio-gpu-pixman.h:28) [V], which is exactly bytes x,R,G,B. So
  the 2D path needs no swizzle. The virgl path must pick the matching Gallium format
  (check G1 tests colours with a pattern).
- **Updates:** the framebuffer is guest RAM, so a change needs `TRANSFER_TO_HOST_2D` plus
  `RESOURCE_FLUSH`. Without a damage source, run it on a 60 Hz timer for the whole
  screen first. Then add dirty rectangles: IOGraphics doesn't give a damage callback, but
  the stage-4 accelerator's `IOAccelFlushSurfaceOnFramebuffers` path and the
  WindowServer's flushes are natural hooks [I]. QEMU's VGA does the same dirty-tracking
  on the host today with page-dirty logging, so full-screen 60 Hz is the cost baseline.
- **Cursor:** `setCursorImage`/`setCursorState` (hardware cursor through IOGraphics'
  `IOHardwareCursorDescriptor`/`convertCursorImage`) mapped to the cursorq's
  `UPDATE_CURSOR`/`MOVE_CURSOR`. That cures the software-cursor redraw cost.
- **VBL:** IOFramebuffer's VBL interrupt (`registerForInterruptType(kIOFBVBLInterruptType)`)
  is used for beam-sync and the cursor. virtio-gpu has no vblank, so emulate it with a
  60 Hz `IOTimerEventSource`. Fence completion can pace swaps in stage 4.
- **Open Firmware matching:** with layout (a), OpenBIOS creates a node for the
  virtio function. The kext matches by `IOPCIMatch` on the nub, so no NDRV and no
  `display` device type are needed. OpenBIOS's own console stays on the std VGA. If the
  std VGA is later dropped, the boot picture goes, unless OpenBIOS learns virtio-gpu
  (out of scope) [I].

### 3.4 Sources and toolchain

- **Public sources** (APSL; apple-oss-distributions on GitHub. The old
  opensource.apple.com/source paths 404 now) [R]:
  - xnu: `xnu-792.24.17` matches our Tiger kernel exactly [V: kernel version string].
    Apple's manifest for 10.4.11 lists xnu-792.25.20 (Intel) [R:
    https://raw.githubusercontent.com/apple-oss-distributions/distribution-macOS/rel/macOS-10.4/release.json].
    Leopard: `xnu-1228` (10.5.0) to `xnu-1228.15.4` (10.5.8) [R, same manifest for 10.5].
  - IOGraphics: Tiger's kext reports source version 179.2.1 [V]; the 10.4.11 manifest
    lists IOGraphics-193.2.2 [R]. Leopard 10.5.0 ships 233 [V], 10.5.8 ships 305.14 [R].
    Each includes IOFramebuffer.h, IONDRVFramebuffer, IOGraphicsInterface.h (the GA
    plugin interface), IOAccelerator.h, IOAccelClientConnect.h, IOAccelSurfaceConnect.h,
    IOAccelTypes.h [R:
    https://github.com/apple-oss-distributions/IOGraphics/tree/IOGraphics-179/IOGraphicsFamily/IOKit/graphics].
  - IOPCIFamily (the PCI nub API), and IOKitUser-297.13 / 388.x `graphics.subproj`
    (IOAccelSurfaceControl.c, the user side of surfaces, and IOFramebuffer's user
    library) [R: https://github.com/apple-oss-distributions/IOKitUser/tree/IOKitUser-297.13/graphics.subproj].
  - VMsvga2 (Zenith432, MIT-style headers; SourceForge SVN r166): a complete
    `IOFramebuffer` + `IOAccelerator` + surface + 2D-context + GA-plugin implementation
    for Mac OS X 10.5–10.8 on Intel, structurally the closest model for everything
    except GL [R: https://sourceforge.net/p/vmsvga2/code/HEAD/tree/VMsvga2/trunk/].
- **Toolchain.** A PPC kext needs Apple's GCC 4.0/4.2 (`-fapple-kext`, the kext C++
  ABI) and Apple's old linker with PPC support. Options:
  1. **Xcode 2.5 in a Tiger guest or Xcode 3.1.4 in a Leopard guest** (3.1.4 has the
     10.4u and 10.5 SDKs, so one build serves both). This is the known-good route, but it
    is slow: a C++ kext compile on emulated PPC takes minutes on m6's TCG [I]. The Xcode
    images come from Apple's developer downloads and need the user's Apple account (a
    decision for the user; see section 8).
  2. **Cross-building on the Mac:** Apple's cctools/ld64-97 and GCC 4.2 (Apple's
     gcc-5666 sources) built as a `powerpc-apple-darwin8` cross toolchain, with the
     10.4u SDK's Kernel.framework. Community recipes exist (e.g. iains' darwin
     toolchains for PPC) [I: not tried]. Faster to iterate, a week to stand up and
     risky.
  3. Retro68's GCC (aok/ndrv) builds PEF/XCOFF for Classic, **not** Mach-O kexts. It is
     useless here except for an NDRV variant.
  Start with option 1 plus distcc or a shared folder to edit on the Mac, and move to 2 if
  build times hurt.

## 4. Apple's private OpenGL driver interface

### 4.1 How the stack reaches a renderer [V unless marked]

```
 application ──► OpenGL.framework (CGL, libGL: API entry points, dispatch)
                    │ gli* (17 entry points)
                    ▼
 WindowServer ──► GLEngine.bundle (Apple's GL state machine, validation, CPU
 (CoreGraphics      │               T&L and pixel paths; Leopard: LLVM-based "glvm")
  dlopens it)       │ gld* (63 on 10.4, 66 on 10.5), by dlsym on the bundle
                    ▼
            <IOGLBundleName>.bundle in /System/Library/Extensions
            (ATIRadeon8500GLDriver, GeForceFXGLDriver, ... or the built-in
             GLRendererFloat / Tiger's GLDriver)
                    │ IOServiceOpen(accelerator, type N), IOConnectMapMemory,
                    │ io_connect_method_* (vendor-private selectors)
                    ▼
            vendor IOAccelerator kext: surface, GL-context, 2D-context,
            DVD/VA user clients
```

- **GLEngine selects the plugin by `IOGLBundleName`.** Its strings are `IOGLBundleName`,
  `/System/Library/Extensions/`, `.bundle/Contents/MacOS/`, `GLDriver`,
  `GLRendererFloat` and the full list of `_gld*` names. It imports
  `IORegistryEntryCreateCFProperty` and no other IOKit call. So GLEngine itself never
  talks to the kernel: the plugin does. (`strings`/`nm` of
  OpenGL.framework/Resources/GLEngine.bundle/GLEngine, 10.4.11 and 10.5.0.)
- **GLEngine exports `gli*`:** `gliAttachDrawable[WithOptions]`, `gliChoosePixelFormat`,
  `gliCopyAttributes`, `gliCreateContext`, `gliDestroyContext`, `gliDestroyPixelFormat`,
  `gliDestroyRendererInfo`, `gliGetAttribute`, `gliGetInteger`, `gliGetVersion`,
  `gliInitializeLibrary`, `gliQueryRendererInfo`, `gliSetAttribute`, `gliSetInteger`,
  `gliSwapBuffers`, `gliTerminateLibrary`. The WindowServer's CoreGraphics names 14 of
  them and the path `.../OpenGL.framework/Resources/GLEngine.bundle/GLEngine`. **The
  window compositor uses GLEngine directly, below CGL.**
- **The `gld*` set** (10.4.11, identical in all seven PPC GL drivers and in
  GLRendererFloat and GLDriver; dump in `macosx-virtio-gpu/gld-exports.txt`):
  `gldInitializeLibrary gldTerminateLibrary gldGetVersion gldGetRendererInfo
  gldChoosePixelFormat gldDestroyPixelFormat gldCreateShared gldDestroyShared
  gldCreateContext gldReclaimContext gldDestroyContext gldAttachDrawable gldInitDispatch
  gldUpdateDispatch gldGetString gldGetError gldSetInteger gldGetInteger gldFlush
  gldFinish gldTestObject gldFinishObject gldCreateTexture gldCreateTextureLevel
  gldModifyTexture gldModifyTextureLevel gldGetTextureLevel gldGetTextureLevelInfo
  gldIsTextureResident gldReclaimTexture gldDeleteTexture gldDeleteTextureLevel
  gldCreateBuffer gldFlushBuffer gldPageoffBuffer gldReclaimBuffer gldDestroyBuffer
  gldAllocVertexBuffer gldCompleteVertexBuffer gldFreeVertexBuffer gldCreateVertexArray
  gldModifyVertexArray gldFlushVertexArray gldReclaimVertexArray gldDestroyVertexArray
  gldCreateFramebuffer gldReclaimFramebuffer gldDestroyFramebuffer
  gldCreatePipelineProgram gldModifyPipelineProgram gldRelatePipelineProgram
  gldGetPipelineProgramInfo gldDestroyPipelineProgram gldCreateQuery gldGetQueryInfo
  gldDestroyQuery gldCreateFence gldDestroyFence gldGetMemoryPluginData
  gldSetMemoryPluginData gldTestMemoryPluginData gldFinishMemoryPluginData
  gldDestroyMemoryPluginData`.
  **10.5.0** adds `gldCreateProgram gldDestroyProgram gldObjectPurgeable
  gldObjectUnpurgeable` and drops `gldRelatePipelineProgram`. VMsvga2's later
  (10.6–10.8) list renames several (`gldGetMemoryPlugin`, `gldLoadTexture`,
  `gldUnbindTexture`, ...) [R]. **The ABI moves between major releases, so a driver must
  be built per OS version.**
- **`gldGetVersion(int*, int*, int*, int*)`** stores four words. Disassembled with a
  small decoder (`macosx-virtio-gpu/ppcdis.py`):

  | binary | words | returns |
  | --- | --- | --- |
  | GLRendererFloat 10.4.11 and 10.5.0 | 2, 4, 11, 1024 | 1 |
  | Tiger GLDriver | 2, 4, 11, 512 | 1 |
  | ATIRadeon8500GLDriver 10.4.11 | 2, 4, 11, … (0 if not initialised) | |
  | ATIRadeon8500GLDriver 10.5.0 | 2, 4, 11, 5632 | 1 |

  The first three look like the interface version (2.4.11). It did not change from
  10.4.11 to 10.5.0 even though the export list did. The fourth is the driver's own
  version. [V for the values; their meaning is I.]
- **`gldGetRendererInfo`** fills a structure of about 56 bytes (GLRendererFloat 10.5.0
  writes offsets 0–52: words such as 1024, 1629, 0x08008000, 13, 0x20000000, 4097, 129,
  16, plus halfwords and a byte) [V for the stores]. Correlating these fields with the
  `kCGLRP*` properties that `CGLDescribeRenderer` reports for each renderer is a small,
  mechanical RE job.
- **Extension strings come from GLEngine, not the plugin.** No PPC driver contains a
  `GL_ARB_*` string. They hold only `GL_REJECT_HW`, their renderer names ("ATI Radeon
  9200 OpenGL Engine") and vendor. So the plugin reports capability bits (through
  renderer info and `gldGetInteger`), and GLEngine builds the extension list and
  supplies CPU fallbacks for what the hardware lacks [V for the strings; the mechanism is
  I].
- **Shaders reach the plugin as Apple's internal "PP" program form.** The drivers that
  support programmable hardware (ATIRadeon9700, GeForceFX, X1000) import
  `glpPPShaderLinearize`, `glpPPShaderToProgram`, `glpFreePPShader*` and
  `glpUniformToFloat` from libGLProgrammability. The fixed-function drivers (R100, R200,
  Rage128, GeForce2MX/3) import none [V]. libGLProgrammability contains `!!ARBvp1.0`,
  `!!ARBfp1.0`, `!!ARBvertexshader` and `!!ARBfragmentshader` (10.4) plus
  `!!EXTgeometryshader` (10.5) [V]. So Apple compiles GLSL and ARB programs into one IR
  and hands drivers a linearised stream. Its layout is private [I].
- **What the plugin talks to below.** ATIRadeon8500GLDriver imports only
  `IOServiceOpen`, `IOServiceClose`, `IOConnectAddClient`, `IOConnectMapMemory` and
  `io_connect_method_scalarI_scalarO`/`_scalarI_structureI`/`_structureI_structureO`,
  plus CoreFoundation, libGLImage (`glgProcessPixels`, `glgConvertType`) and libc [V].
  The kernel protocol under the plugin is the vendor's own. **Since we would write both
  the plugin and the kext, that protocol is ours to define.** It does not need
  reverse-engineering.
- **The software renderer is a reference implementation of the same interface.**
  GLRendererFloat (131 KB on 10.4, 573 KB on 10.5) implements all 63/66 `gld*`
  functions. Tiger rasterises through `PPEmulator*`/`PPStream*` (libGLProgrammability)
  and CGS window bits. Leopard rasterises through GLEngine's LLVM `glvm*` functions [V].
  Tiger's `GLDriver.bundle` (126 KB) is a second, simpler plugin built on libGLSystem's
  `gls*` raster API (`glsConnectRenderer`, `glsSwapBuffers`, `glsAttachColorBuffer`) and
  the `GLRaster*` bundles [V]. Both are small enough to disassemble completely: **they
  are the Rosetta stone for the plugin ABI.**

### 4.2 The kernel side Apple's code needs from us

- **`IOAccelerator`** in IOGraphicsFamily is a stub: `createAccelID`, `retainAccelID`,
  `releaseAccelID`, plus `IOAccelerationUserClient` (`extCreate`/`extDestroy` for IDs)
  [V: nm of Tiger's IOGraphicsFamily; header public]. Everything else is the vendor's.
- **Surfaces: public interface.** WindowServer (CoreGraphics) calls the IOKitUser
  library: `IOAccelCreateSurface`, `IOAccelDestroySurface`,
  `IOAccelSetSurfaceFramebufferShape[WithBackingAndLength]`,
  `IOAccelFlushSurfaceOnFramebuffers`, `IOAccel{Read,Write}{Lock,Unlock}Surface[WithOptions]`,
  `IOAccelReadSurface`, `IOAccelQueryLockSurface`, `IOAccelWaitForSurface`,
  `IOAccelSurfaceControl`, `IOAccelSetSurfaceScale`, `IOAccelFindAccelerator`,
  `IOAccelCreateAccelID` [V: Leopard CoreGraphics imports; Tiger's has the same names in
  its log strings]. Those become calls on user-client type 0 (`kIOAccelSurfaceClientType`)
  with the selectors in `IOAccelSurfaceConnect.h` [R]. ATI's surface class implements
  them under the matching names (`surface_read_lock_options`, `set_shape_backing_length_ext`,
  `set_id_mode`, `surface_query_lock`, `surface_flush`, `surface_control`, …) [V: nm of
  ATIRadeon8500.kext]. VMsvga2's `VMsvga2Surface` is an open implementation [R].
- **Client types 1+ are private:** ATI's R200 kext has `IOATIR200GLContext`,
  `IOATIR2002DContext`, `IOATIR200DVDContext`, `IOATIR200Surface`, `IOATIR200Shared` [V].
  VMsvga2 uses type 1 GL, 2 2D, 3 DVD [R]. Ours: type 1 GL context, spoken only by our
  plugin. The GL context needs to locate the window's surface by the ID the WindowServer
  gave it (ATI: `set_surface`, `get_surface_info`) [V names, I semantics].
- **The 2D "GA" plugin** (`IOCFPlugInTypes` above) is a CFPlugIn implementing
  `IOGraphicsAcceleratorInterface` from the public IOGraphicsInterface.h [R]. ATI's R200
  one is tiny: `_Probe`, `_SetSurface`, `_SetDestination`, `_LockSurface`,
  `_UnlockSurface`, `_SwapSurface` and a factory [V]. Optional.
- **IOSurface** (the 10.6 framework) does not exist on 10.4/10.5 [V: absent from both
  images]. IOAccelSurface is the whole story.

### 4.3 Quartz Extreme's switch

- CoreGraphics strings show the gate [V]: `GLCompositorMinimumVRAM`, "Closed clamshell
  Quartz Extreme %s; min VRAM %d Mb", "%d bytes VRAM; %s for OpenGL window accel", and
  on 10.5 "GLCompositor: GL renderer id 0x%08lx, GL mask …, accelerator …, caps …, vram
  %ld MB" plus "…texture units %ld, texture max %ld, viewport max {%ld, %ld}
  extensions 0x%08lx". So QE wants an accelerated GL renderer on the display's mask,
  an accelerator, VRAM above a minimum (16 MB on Tiger per Apple's requirements [R:
  https://mynameisideal.blogspot.com/2009/02/mac-os-x-104-requirements-for-quartz.html]),
  texture size and viewport limits, and some extension bits.
- `GL_ARB_fragment_program`, `GL_ARB_texture_non_power_of_two` and
  `GL_APPLE_float_pixels` also appear. Per Apple, QuartzGL (Quartz 2D Extreme) needs the
  first two [R: https://developer.apple.com/library/archive/qa/qa1536/_index.html] and
  Core Image needs ARB fragment programs [R: QA1416]. Plain QE does not [I: QE ran on
  the R100 and GeForce2MX, which have neither].
- The criteria, read from Leopard 10.5.8's CoreGraphics (stage 3) [V]:
  - The compositor tile size comes from `GLCompositorConfiguration` (tileWidth/tileHeight
    256 in CoreGraphics' Configuration.plist). With no tile size there is no compositor.
  - `_CGXGLDisplayContextInitialize` runs once per WindowServer, lazily: the first
    `_CGXGLDisplayContextForDisplayDevice` call starts it. Plain window updates never make
    that call. The first caller is usually a client's `CGSGetDisplayMaxOpenGLSurfaceSize`
    (QuartzCore's `CAViewUpdate`). Transitions and display surfaces also lead there.
  - It needs `CGSCPUSupportsOpenGL` (a vector unit). For each display with an accelerator
    (`IOAccelFindAccelerator` through the framebuffer's `IOAccelTypes`/`IOAccelIndex`),
    it reads the accelerator's `AccelCaps` property into the display's caps word. The
    display GL paths need `(caps & 3) == 3`. If no display has nonzero caps, an AGP
    "ATY,Rage128" disables QE.
  - It calls `cglsChoosePixelFormat({0x50 Window, 0x14 8, 0x15 8, 0x16 8, 0x0c 0, 0x0d 0})`.
    That list has no RGBA attribute (4). Hardware drivers take RGBA as the default;
    GLRendererFloat looks for a colour-index format instead and finds none.
  - The display's first renderer must have VRAM ≥ `GLCompositorMinimumVRAM` (16 MB).
    Renderer flag 0x1000 sets caps bit 0, which is required. Then it needs a pixel format
    with flags & (Window|Accelerated), colour 0x8000 or 0x4000, no depth, no stencil and
    no aux buffers, and display depth ≥ `GLCompositorMinimumDisplayDepth`. Finally
    `cglsCreateContext`.
  - With all of that, `CGDisplayUsesOpenGLAcceleration` reports 1.
- *Corrected 2026-12-22 [V]:* with the accelerator and the blit engine present from boot,
  10.5.8 composites ordinary window updates with GL too. What follows was read and seen
  with the accelerator turned on after login, without a blit engine.
- What QE does on 10.5 [V]: ordinary window updates are composited in software
  (`CGLayerComposite`). `CGXAcquireDisplayDeviceSurface` routes a display through GL in
  two cases. One is a virtual framebuffer. The other needs the display's flags word to
  have 0x80 and 0x8 and the Quartz Debug option 0x2000 (`_CGSDebugOptionFlags_`) to be
  set. The flags word comes from `__MPSetDisplayFlags`. It has 0x8 only if
  `IOPSAllocateBlitEngine` found a 2D blit engine, which is an IOGraphicsAccelerator
  CFPlugIn (type `ACCF0000-0000-0000-0000-000A2789904E`, through the framebuffer's
  `IOCFPlugInTypes`). It has 0x80 only if the framebuffer's `IOAccelRevision` > 1.
  Transitions (`CGSNewTransition`) capture the screen into GL textures. Without the
  blit-engine flags the capture gets no texture, and `CGXMarkTransitionStart` fails
  with 1004.

### 4.4 Prior art, and what it got

| project | what it did | GL? |
| --- | --- | --- |
| VMsvga2 (10.5–10.8, Intel) | IOFramebuffer, IOAccelerator, surfaces, 2D, GA plugin, video; QE behind `-vmw_qe` | No. Trunk GLD forwards to Apple's GMA950 and GLRendererFloat bundles. The `branches/GL` attempt impersonated a GMA950 and replayed i915 command buffers in the kernel; `GLDTypes.h` has half-decoded `gld_context_t`, `gld_shared_t`, `gld_texture_t`, `PixelFormat`, `RendererInfo`. Never finished. [R: https://sourceforge.net/p/vmsvga2/code/HEAD/tree/VMsvga2/branches/GL/GLD/GLDTypes.h] |
| RageProLT_PatherDriver (10.3) | RE notes on Panther's Rage128 GL plugin: gldCreateContext opens user client type 1, maps types 0/1/2/4; GL-context selectors 0–16 (set_surface … delete_vertex_buffer) | Skeleton only [R: https://github.com/ChrisBushman/RageProLT_PatherDriver/blob/master/docs/re-notes/ABI.md] |
| Natit, Titan, NVinject, Callisto, GMA950 QE kits | device-property / device-ID injection so Apple's own kexts and GL bundles load on real cards | No [R: forum descriptions] |
| VirtualBox, Parallels (pre-macOS 11) | no 3D or QE for Mac OS X guests; Parallels cites the lack of a public driver API | No [R: Oracle known issues; Parallels KB 124095] |
| VMware VMwareGfx.kext (Fusion 7+) | Apple-era Intel guests, said to cover VMsvga2's features | closed |

Nobody has published a working third-party GL plugin for Mac OS X. We would be first.
VMsvga2's own conclusion was to impersonate a real GPU rather than write a GLD.

### 4.5 Known, guessed, to reverse-engineer

| item | status |
| --- | --- |
| How GLEngine finds the plugin (`IOGLBundleName`, path, dlsym of `_gld*`) | **known** [V] |
| The 63/66 entry-point names per OS version | **known** [V] |
| `gldGetVersion` values | **known** [V]; output 4 is the plugin's renderer ID, which every pixel format must carry |
| IOAccelerator, surface user client, selectors, IOAccel* user library | **known** (public headers and source) [R] |
| GA plugin interface | **known** (public header) [R] |
| Registry properties: `IOGLBundleName`, `IOMatchCategory`, `IOCFPlugInTypes`, `IOVABundleName`, `VRAM,totalMB`, `PerformanceStatistics` | **known** [V, R] |
| Kernel protocol between our plugin and our kext | **ours to define** |
| Signatures of the 63 `gld*` functions | **guessed** from names; VMsvga2 GLDTypes.h and the Panther notes give a start; RE from GLRendererFloat, GLDriver and the ATI plugins |
| `GLDRendererInfo`, `GLDPixelFormat` layouts | **known** for 10.5 [V] (stage 3; `aok/macosx-virtio/gl/`) |
| `gldInitDispatch`/`gldUpdateDispatch`: GLEngine's dispatch table layout, which entries a driver may override | layout **known**: public `gliDispatch.h` [V]; which entries a driver may override **to RE** |
| The GLEngine context state the plugin reads (enables, bound objects, vertex arrays, matrices) | **partly known** for 10.4 [V]: renderer context word 0 = unit 0's bound texture record, word 8 = "none"; +0xd8 = GLEngine state, blend factors u16 at +0x2d68..+0x2d6e, unit 0 texture env mode u16 at +0x31d8 (+0x7c a unit). For 10.5.8 [V]: state at +0x2b8 (GLEngine's context + 0x780), bound texture records at +0x2bc (unit*5 + target); in the state, blend factors +0x2e48, blend on +0x2e64, alpha test +0x2e40..+0x2e46, scissor box +0x3294 and on +0x32a4 (take both at `gldUpdateDispatch`: quads still queued belong to the old box), unit u at +0x32f4+0x78u (targets on, env mode +4, combine from +8), env colour +0x32e4, fragment program on +0x4ec6. Vertex arrays and matrices are not needed: GLEngine transforms on the CPU |
| Texture/buffer/vertex-array object structs GLEngine passes in | textures **known** for 10.4 [V]: `gldCreateTexture(share, &rec, obj)`; level n at obj+0xa0+24n = u16 width/height/depth +4/+6/+8, border byte +0xa, row length +0xc, format +0x10, type +0x12, data +0x14; internal format u16 at obj+0x54; wrap S/T/R u16 at obj+0x10/+0x12/+0x14, min and mag filter at +0x16/+0x18. **Known** for 10.5.8 [V] too: the renderer gets GLEngine's object + 0x28; wrap +0x14/+0x16/+0x18, min +0x1a, mag +0x1c, internal format +0x58, level 0 at +0xb0 (0x1c a level: width +8, height +0xa, row length +0x10, format +0x14, type +0x16, data +0x18). Buffers and vertex arrays **to RE** |
| How a drawable (CGS surface ID) reaches `gldAttachDrawable`, and swap via `gldFlush`/`gliSwapBuffers` | **known** for 10.4 [V]: `gldAttachDrawable(ctx, 0x50, {connection, window, surface ID})`; offscreen 0x35 is `{w, h, rowBytes, base}` and 4 bytes a pixel. The compositor re-attaches the display surface (ID 1) at each update's bounds; CoreGraphics flushes through the context's own dispatch table (`flush` at GLI context +0x16c), not `gldFlush` |
| PP shader stream layout (`glpPPShaderLinearize` output) | **to RE**, only for GLSL/ARB programs (stage 5) |
| QE enabling criteria in CoreGraphics | **known** for 10.5 and 10.4 [V], section 4.3; both also need a GA blit engine and a working `IOAccelCreateSurface` |
| How GLEngine hands primitives to the renderer | **known** for 10.4 [V]: `gldInitDispatch`'s first table holds renderer procedures; the compositor uses [14] `gldRenderQuads(ctx, verts, count, flags)` and [18] `gldRenderPolygonPtr(ctx, vertex pointers, count, flags)`. A vertex is 64 floats: window x,y,z,w [0..3], NDC [4..7], object [8..11], colour [12..15], unit 0 s,t,r,q [32..35]. 10.5.8 [V]: procedures 14 and 22; a vertex is 76 floats, unit u's s,t,r,q at [44+4u] |

The method: run Tiger on m6 with QEMU's gdbstub, put breakpoints on every `gld*` entry
in GLRendererFloat while a compositor and a GL test run, log arguments and the memory
they point to, and diff against the disassembly. A PPC disassembler is needed: the
Mac's llvm-objdump and otool have no PowerPC backend [V]. Binutils
`powerpc-apple-darwin` or Ghidra would do; the `ppcdis.py` here covers only a handful of
opcodes.

## 5. Mapping to virgl

- **What the plugin must produce:** virgl's command stream (`VIRGL_CCMD_*`: create
  objects, bind, set states, `DRAW_VBO`, `RESOURCE_COPY_REGION`, `BLIT`, `CLEAR`, set
  framebuffer, shaders as TGSI text) inside `VIRTIO_GPU_CMD_SUBMIT_3D`, with resources
  from `RESOURCE_CREATE_3D` and data through `TRANSFER_TO_HOST_3D` [R: virglrenderer
  `virgl_protocol.h`]. It is Gallium's state model, so the plugin is in effect a
  Gallium driver whose front end is GLEngine, not Mesa.
- **Endianness.** virgl's stream is LE dwords, and Mesa's encoder writes host-order
  dwords with no swap [R]. A BE guest must swap every dword, and float vertex data and
  16-bit indices too. Linux gates virgl off on big-endian guests for exactly this
  reason [R: https://lkml.iu.edu/hypermail/linux/kernel/1701.3/00376.html]. **We own the
  QEMU and virglrenderer forks**, so a cheaper alternative is a host-side flag
  ("guest is big-endian") that byte-swaps command dwords and declared vertex/index
  buffers on the host, where the CPU is native ARM rather than emulated PPC [I]. Pixel
  data needs no swap if formats are chosen by memory order: Mac OS X's x,R,G,B bytes are
  Gallium's `A8R8G8B8`/`X8R8G8B8` array-order formats. **Settled (2026-12-21) [V]:** no
  host flag is needed. The guest writes the stream little-endian itself (one `stwbrx` per dword),
  and virglrenderer needed only those two formats on GLES, which it rejected
  (`aok/macosx-virtio/host/`).
- **Reusing Mesa's virgl driver.** Mesa's `src/gallium/drivers/virgl` plus a winsys is
  the encoder we need, and the `vtest` winsys shows a non-DRM transport (resource create,
  transfer, submit, fence wait) [R]. But it is a Gallium driver: it wants Mesa's
  state tracker on top, not GLEngine. Options:
  1. **Port only the encoder** (`virgl_encode.c`, `virgl_hw.h`, `virgl_protocol.h`, about
     3–4 kLOC of C) into our plugin, with our own small state layer. GCC 4.0 builds it
     with little work. **Recommended.**
  2. **All of Mesa (classic st_mesa + virgl) for PPC Darwin as the plugin's back end.**
     The last Mesa that Apple's GCC 4.x can build is about 11.x–19.x [R: MacPorts tickets
     24393, 64783, 72409]. It would bring GLSL→TGSI and ARB→TGSI compilers (useful in
     stage 5). But Mesa wants to own GL state, and GLEngine already does, so the two
     would fight [I]. Only worth considering for its shader compilers.
  3. **Bypass Apple's stack for applications:** ship our own `libGL` (Mesa + virgl) that
     apps link against. Useless for QE, which uses GLEngine, and Mac apps link
     OpenGL.framework. Not recommended.
- **Quartz Extreme's subset.** The compositor needs: create/destroy context on a
  full-screen drawable, rectangle textures (`GL_EXT_texture_rectangle`) of window size
  sourced from IOAccel surfaces or uploaded with `glTexSubImage2D`, textured quads with
  alpha blending (window shadows and translucency), maybe scissor, `glFlush`, and swap.
  In virgl terms: one framebuffer surface (the scanout resource), a few blend states, one
  fixed vertex shader and one or two TGSI fragment shaders (texture × color, texture ×
  alpha), `DRAW_VBO` with a small vertex buffer, `TRANSFER_TO_HOST_3D` for window
  contents and `SET_SCANOUT` + `RESOURCE_FLUSH` to present [I; confirm with the gdb trace
  in stage 3]. **A plugin that does this and declines everything else is a few thousand
  lines, not tens of thousands.** It is a meaningful milestone because the
  WindowServer is the one client every user runs.
  - The catch: even a narrow plugin implements all 63/66 entry points, and their
    signatures and GLEngine's state layout have to be right for the calls the
    compositor makes. The narrowness cuts the implementation, not the reverse
    engineering of the core structures.
  - Window contents still move to the host each time a window redraws, on the CPU of an
    emulated machine. QE's win is that moving, resizing, Exposé, Dashboard and
    translucency become GPU work instead of full CPU recomposites. Blob resources and
    shared mappings (hostmem BAR) could later avoid the copy.
- **Full GL (stage 5).** OpenGL 2.0/2.1 for apps: everything GLEngine can push to the
  plugin. Fixed-function T&L can stay on GLEngine's CPU path at first (it does that for
  Rage128-class drivers), so the plugin starts as a rasteriser. Then vertex/fragment
  programs: translate the PP stream to TGSI, or take the ARB program text and use
  Mesa's ARB parser and `st_mesa_to_tgsi` (from a Darwin-buildable Mesa). Core Image's
  GPU path needs ARB fragment programs, so it comes only in this stage.

## 6. Route 1: emulate a Radeon for Apple's drivers

**What exists.** QEMU's `ati-vga` (2628 lines, built into our engine [V]) is "very
incomplete … 2D only at first … No 3D at all yet" (hw/display/ati.c:10-16) [V]. Its
`rv100` model has PCI ID 0x5159, and **0x51591002 is in Tiger's ATIRadeon.kext
`IOPCIMatch` list** [V], so Apple's R100 accelerator would at least probe it. Getting a
picture from Mac OS X on ati-vga needed a ROM-extracted NDRV and failed with "ATY: not
usable" and an assertion in 2019 [R: qemu-ppc 2019-07/msg00449]. Out-of-tree patches add
the R100 CP ring, indirect buffers and type-0/1/2 packets, "Type-3 packet processing …
left for a future series", tested only with Linux UMS, unmerged as of July 2026 [R:
https://patchew.org/QEMU/20260719161536.774061-1-chad@jablonski.xyz/].

**The work.**
- CP engine with type-3 packets.
- The whole R100 3D state machine: TCL (or software T&L, which the Mac driver may not
  allow), the rasteriser, texture units and formats, blending, Z/stencil, the R100
  memory controller and GART (the kext has `configureAGP`, `addToGART`, `reserveInGART`
  [V], so PCI-GART at least), interrupts, scratch registers, fences and the exact
  register behaviour a closed driver probes.
- Rendering it on the host: translate R100 state to virgl/GL or rasterise in software.
- Debugging a closed driver with no source, through register traces.
- R100 docs are partial; Mesa's `radeon`/`r200` classic drivers and the Linux `radeon`
  DRM are the de-facto specification [I].

**What it gets.** Apple's R100 driver (Radeon 7000/7500 class): QE, GL 1.3 with ATI
extensions, no ARB fragment programs, so no QuartzGL and no Core Image on the GPU.
R200 (`ATIRadeon8500.kext`: 8500/9000/9200) adds ATI_fragment_shader, still no ARB_fp
and no CI [I]. CI and GLSL would need the R300 driver (ATIRadeon9700), an emulation
far bigger again. One driver works for Tiger, Leopard and, via its NDRV, Mac OS 9.

| | Route 1 (emulated R100) | Route 2 (virtio-gpu, own drivers) |
| --- | --- | --- |
| Guest code to write | none (Apple's) | kext, GA plugin, GL plugin, per OS version |
| Host code to write | large: R100 CP + 3D state → GL, in our QEMU | small: maybe a BE flag in virglrenderer |
| Unknowns | undocumented R100 behaviour that Apple's driver relies on; no source to read for it | GLEngine ↔ plugin ABI, structures and dispatch |
| Debuggability | register traces against a closed driver | our own driver code; Apple's side via gdb |
| Display/modes | Radeon NDRV/kext modes, fixed timings | any size, rotation, hardware cursor |
| Ceiling | GL 1.3, QE only (R100/R200) | whatever virgl gives: GL 2.1, CI with ARB_fp |
| Performance | per-register MMIO traps on emulated PPC for every command | batched command buffers, one virtqueue kick per flush |
| Mac OS 9 | yes (RAVE/GL via ATI's OS 9 drivers) [I] | no, unless an NDRV/RAVE driver is written too |
| Size (rough) | 6–12 months to QE | 3–5 months to QE (if the stage-3 spike passes) |
| Risk shape | steady slog, unknown end | front-loaded: a two-to-three-week spike decides it |

Route 1's register-level MMIO traffic is a structural cost in our setting: each R100
register write from the guest is an MMIO exit in an already-emulated CPU, while virgl
batches a frame into one buffer. Route 1's real advantage is that a finished emulation
needs no per-OS driver work and also helps Mac OS 9 and MorphOS.

## 7. Staged plan

Sizes are rough calendar estimates for one focused developer with agent help. Each stage
ends in a check that is a go/no-go.

**Stage 0: groundwork (2–4 days).**
- Set up the guest toolchain (Xcode 3.1.4 in Leopard or 2.5 in Tiger; user decision),
  a hello-world kext loaded by `kextload` on Tiger and Leopard, and gdbstub debugging
  of the guest kernel (QEMU `-s`, Apple's Kernel Debug Kit symbols if the user can get
  them; without them, the `nm` of mach_kernel).
- A real PPC disassembler on the Mac (binutils or Ghidra).
- G0.1 [**passed** 2026-12-20, m6, build-doze engine, tiger.qcow2 with
  snapshot=on]: Tiger 10.4.11 boots to the desktop with `-device VGA,edid=on -device
  virtio-gpu-pci`. OpenBIOS assigns the virtio-gpu's 64-bit BAR4 at 0x82020000, and
  the guest's registry has the `IOPCIDevice` with that range as `IODeviceMemory`.
- G0.2: a kext maps BAR4 and reads the virtio common config (device feature bits,
  including `VIRTIO_GPU_F_VIRGL` with `-device virtio-gpu-gl-pci`). Repeat G0.1 on
  Leopard. **Passed on Tiger and Leopard 10.5.8** (features `0x101:30000002`).

**Stage 1: virtio transport + accelerator skeleton (2–3 weeks).**
- A `VirtioPCI` helper (capabilities, feature negotiation, split virtqueues, INTx) and
  a `VirtioGPU` kext that sends `GET_DISPLAY_INFO`, creates a 2D resource, attaches
  guest-RAM backing, `SET_SCANOUT`, `TRANSFER_TO_HOST_2D`, `RESOURCE_FLUSH`.
- G1: the kext draws a test pattern on the virtio scanout from inside running Mac OS X
  (visible in QEMU's second console) with correct colours on both 10.4 and 10.5.
  **Passed on 10.4 and 10.5.8**, with the whole desktop rather than just a test pattern.

**Stage 2: a virtio-gpu framebuffer (3–4 weeks).** Useful on its own.
- The `IOFramebuffer` subclass of 3.3: modes from the host (any size, follows rotation),
  hardware cursor on the cursorq, emulated VBL, gamma, EDID, sleep/wake.
- Then drop the std VGA from the app's mac99 configuration for Mac OS X, or keep it
  for the boot picture only.
- G2.1: WindowServer runs on it, Displays lists the host's sizes, the cursor is the
  hardware one, and a full-screen redraw costs no more than the NDRV path (measure with
  the existing bench). **Passed on 10.4 and 10.5.8**, except sleep/wake (not tried). Findings:
  offering a fixed mode list stops the desktop from following the host (the
  WindowServer goes back to the size it remembers whenever that size is offered), so
  by default only the host's size is offered; and the always-on 60 Hz copy costs about
  6% of a host core more than VGA when idle, while a full-screen redraw costs the same.
- G2.2: it works in AOK VM on the iPad (ANGLE/Metal virglrenderer, 2D only) as well as
  on macOS QEMU. **Passed on the iPad (Leopard 10.5.8), 2026-12-21**: pointer and
  rotation work on the virtio display through a SPICE agent stand-in in QEMU; the VGA has
  to stay as OpenBIOS's boot screen.

Stage 2 alone fixes display problems aok/ndrv worked around (fixed mode lists, EDID
detail timings) and gets a hardware cursor. If the GL stages fail, it still ships.

**Stage 3: the ABI spike (2–3 weeks; the decision point).**
- Disassemble GLRendererFloat and Tiger's GLDriver fully. Trace the WindowServer's and
  a test app's calls through every `gld*` entry with gdb. Write `gld.h` for 10.4.11 and
  for 10.5.x, with renderer info, pixel format and the context structures as far as
  the compositor uses them.
- Build a **pass-through plugin**: our bundle, named by an `IOGLBundleName` that our
  accelerator kext publishes, which forwards every entry to GLRendererFloat and logs.
  (VMsvga2's trunk did this.) Then replace forwards one by one.
- Read the QE criteria out of CoreGraphics.
- **G3 (go/no-go for everything after):** with our accelerator and plugin, the system
  reports Quartz Extreme supported, the WindowServer composites through our plugin
  (still forwarding to the software renderer), and at least texture creation and one
  draw path are our own code, with the arguments understood. If after three weeks the
  context/state structures are still opaque, stop: ship stage 2, and reconsider Route 1
  only if Mac OS 9 or MorphOS acceleration becomes a goal.
- *Stage 3 so far (2026-12-21, Leopard 10.5.8 on m6) [V]:* The kext's accelerator
  (`VirtioGPUAccelerator`, off at boot, `vgset VirtioGPUAccelerator 1` turns it on)
  publishes `IOGLBundleName` and `AccelCaps`. The logging pass-through plugin
  (`aok/macosx-virtio/gl/`) is then the only renderer for apps and for the WindowServer.
  It runs under its own renderer ID with the QE flag and 64 MB. After the first
  `CGSGetDisplayMaxOpenGLSurfaceSize`, CoreGraphics reports QE on both displays. The
  WindowServer then makes its GL context, textures, pipeline programs and drawable
  through the plugin. Section 4.3 has the criteria.
  The WindowServer does not draw through that context in normal use. On 10.5 window
  compositing is software, and its GL effects need a 2D blit-engine CFPlugIn first. So
  "the WindowServer composites through our plugin" needs either that blit plugin (a
  software one would do) or Tiger, where QE composites every window with GL [I].
  Open: the hang at boot with the accelerator on; our own texture creation and draw path.
- ***G3 passed (2026-12-21, Tiger 10.4.11 on m6) [V].*** QE is reported (`gl-accel 1`).
  Tiger's WindowServer composites with GL through our plugin, forwarding to its private
  GLRendererFloat; a switch that sends GL's output to scratch memory freezes the
  screen. Texture creation and the compositor's draw path are our own code: our texture
  objects are built from GLEngine's, and our rasterizer takes over Float's quad and
  polygon procedures, with Float's output blinded. That gives nearly the same screen as
  Float (17 of 985,600 pixels differ, 13 of them the blinking text cursor). What Tiger needed first: a GA blit-engine CFPlugIn (a
  software one) and an IOAccel surface client, without which CoreGraphics clears QE; and
  window drawables attached without CoreGraphics client calls, which deadlock inside the
  WindowServer. Details are in `aok/macosx-virtio/README.md` and the layouts in section
  4.5. The structures were not opaque: GLRendererFloat keeps its local symbols
  (`gldRenderQuads`, `gldLoadTextureLevelBuffer`, ...), which made them readable in about
  a day. Leopard 10.5.8 composites through the plugin as well since 2026-12-22 (README,
  "Leopard's desktop"), and draws on the GPU as Tiger does. Stage 4 started from Tiger. Its test bed exists: m6's macOS QEMU builds have no GL,
  but the iOS Simulator PowerPC engine links virglrenderer and has `virtio-gpu-gl-pci`,
  and Tiger boots on it.

**Stage 4: Quartz Extreme through virgl (2–3 months).**
- Kernel: `IOAccelerator` subclass, surface user client (public selectors), GL-context
  user client (our protocol: submit a virgl command buffer, create/transfer resources,
  wait fences, bind the surface by ID), VRAM accounting and `PerformanceStatistics`.
- Plugin: the compositor subset of section 5, emitting virgl commands. Decide the
  endianness split (guest swap or host flag).
- Present: the compositor's drawable is the scanout resource; `SET_SCANOUT` it and
  `RESOURCE_FLUSH`.
- *First step done (2026-12-21, Tiger on m6) [V]:* the kext's virgl context client, and
  clears, uploads, GPU copies and readbacks that are exact to the pixel from the
  big-endian guest. Next: the plugin's compositor subset as virgl draws, and the GL
  device's display seen in the app. `aok/macosx-virtio/README.md` has the details.
- G4: QE on, window moves, Exposé and Dashboard ripple on the GPU, no corruption after
  sleep/wake and resolution changes, measurably lower guest CPU while dragging windows
  than without QE, on m6 and on the A10X iPad.
- *Stage 4 so far (2026-12-21, Tiger 10.4.11, app in the iPad simulator on m6) [V]:* the
  WindowServer's draws go to the host's GPU as virgl and its render target is the scanout.
  Window moves, Expose and Dashboard work with no draw left undone. The picture matches
  Float's except 106 pixels (71 are the clock). 200 window moves take 0.4 s of WindowServer CPU against
  Float's 1.5 s. Resolution changes and sleep/wake work too.
- *On the A10X iPad (2026-12-22, Tiger, test app with emkey1/qemu 4a00fb471a and virglrenderer
  with the two `host/` patches) [V]:* Quartz Extreme is on after a plain boot, with no draw left
  undone and a right picture. 200 window moves take 1.4-1.8 s of WindowServer CPU against about
  10 s without it, and QEDemo's 8 moving windows run at 23-28 frames/s against 5.5.
  Expose, Dashboard, resolution changes, turning the iPad and sleep/wake work there too. What is left
  of G4 is the Dashboard ripple, which does not appear (a Core Image filter, so probably stage 5).
  Waking took 32-41 s because the app put the CD drive behind the disk on one IDE bus; it now gets the other
  one (5 s on m6, about 3 s on the A10X).
  Details and open problems: `aok/macosx-virtio/README.md`.

**Stage 5: OpenGL for applications (6–12 months, separate decision).**
- Fixed-function rasterisation first (GLEngine keeps T&L on the CPU), then vertex and
  fragment programs (PP stream or ARB text → TGSI), GLSL, FBOs, then QuartzGL and Core
  Image's GPU path. Every Leopard point release may need its structures rechecked.
- *First test (2026-12-23, Leopard, m6) [V]:* fixed-function triangles of an application, drawn on the
  host's GPU with GLEngine's geometry, give Apple's picture (3 of 307200 pixels differ by more than 2)
  at 1.8 to 8 times the speed.
- *Fixed function (2026-12-23, Leopard, m6) [V]:* stencil, scissor, fog, mipmaps, lines, points, anti-aliased
  formats and several contexts too. Chess and the Flurry screen saver draw wholly on the GPU, Flurry 3.6 times
  as fast. The WindowServer takes a program's picture on the GPU, without a copy through guest memory.
  Still off by default, and Leopard only. What is left and the figures: `aok/macosx-virtio/README.md`.
- G5 milestones: the GL screensavers, then a Tiger-era game, then Core Image filters.

**Optional, any time after stage 2:** the GA 2D plugin (blits, fills) through virgl
`RESOURCE_COPY_REGION`/`CLEAR`. Small, but its benefit without QE is unclear [I].

## 8. Decisions and resources needed from the user

1. **Go/no-go on stages 0–2** (about two months for a better display driver), and
   whether stage 3's spike follows straight on. **Go on 0–2 (2026-12-20).**
2. **Toolchain source:** Xcode 2.5 / 3.1.4 disk images are Apple downloads that need an
   Apple developer account. The user would fetch them; nothing here downloads them.
   **The user has both.** Xcode 2.5 is installed in the Tiger test machine on m6.
   Kernel Debug Kits for 10.4.11/10.5.x, if available, help stage 3 a lot.
3. **Which Leopard:** our image is 10.5.0. The plugin ABI may differ by point release, so
   pick one (10.5.8 is the usual target) and stick to it. Same for Tiger (10.4.11).
   **10.5.8**, from the user's iPad VM, which already has the combo update and Xcode
   3.1.4. The user supplied the combo update too; it was not needed.
4. **Device layout:** std VGA + virtio-gpu-pci (no QEMU change), or virtio-vga
   (needs `imply VIRTIO_VGA` for mac99 and an NDRV ID change). **Two devices.**
   Arguments against, none decisive: the guest sees two displays until the virtio one
   is made main (Mac OS X remembers that per display, and the driver keeps it across
   resizes); the app has to show the virtio console rather than console 0 once the
   driver runs; the VGA's 16 MiB of VRAM stays allocated. For it: Open Firmware, the
   boot picture and safe boot (`-x` skips our kext) keep working through the NDRV, and
   no OpenBIOS or NDRV change is needed, which virtio-vga would need.
5. **Endianness split:** byte-swap in the guest plugin (portable to stock QEMU) or a
   big-endian guest mode in our virglrenderer fork (faster, ours only).
   **The host-side big-endian mode (2026-12-20).** It is the faster one, for the data
   rather than the commands. Command dwords cost almost nothing to swap in the guest:
   under TCG on a little-endian host, a byte-reversed store (`stwbrx`) is a plain host
   store. Bulk data is where the guest pays: vertex arrays, 16-bit indices, float
   constants and 16-bit pixel formats would each cost extra emulated loads and stores
   per element, against one native pass on the host during the transfer. The host flag
   also lets Mesa's virgl encoder be ported unchanged. Stages 0–2 need no swapping
   beyond the virtio structs.
6. **Machine time:** the RE spike needs long gdb sessions of Tiger/Leopard under TCG.
   m6 is shared, so these runs have to avoid timing sessions there. **m6.**
7. **Licensing:** our kexts and plugin are new code. Anything copied from VMsvga2 is
   MIT-style per its headers (the SourceForge page says Simple Public License 2.0, so
   check). Anything from Mesa is MIT. Apple's headers are APSL, compatible with
   building against them. Apple's binaries are only studied, never shipped.

## 9. Files

- `macosx-virtio-gpu/gld-exports.txt`: the `gld*` export lists, 10.4.11 and 10.5.0, and
  the `gli*` list.
- `macosx-virtio-gpu/apple-accel-classes.txt`: ATI R200 accelerator kext classes and
  user-client method names, IOGraphicsFamily's IOAccelerator, the GA plugin symbols,
  the personality keys, and the CoreGraphics IOAccel imports.
- `macosx-virtio-gpu/ppcdis.py`: the tiny PowerPC decoder used for `gldGetVersion` and
  `gldGetRendererInfo`.
- The full `nm` dumps (every GL bundle's exports and imports, both OS versions) are
  in the session notes folder, not in the repository.
