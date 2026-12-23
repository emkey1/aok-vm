# VirtioGPU: a virtio-gpu display driver for Mac OS X 10.4/10.5 on PowerPC (2026-12-20)

Stages 0–2 of `../docs/macosx-virtio-gpu.md`: an `IOFramebuffer` kext for QEMU's
`virtio-gpu-pci` on the mac99 machine. It gives Mac OS X a display of any size that
follows the host window (or the iPad turning), and a hardware cursor. The user chose two
display devices: std VGA stays for Open Firmware, the boot picture and the NDRV console;
this driver adds the virtio-gpu display beside it.

`VirtioGPU/` is the kext. `tools/dispctl.c` is a guest-side test tool: it lists displays
and modes, switches modes, makes a display the main one, moves the pointer, times
full-screen redraws and sets the driver's properties. `test/` holds the scripts that run
the test machine on m6.

## How it works

- **Transport** (`VirtioPCI.cpp`): virtio 1.0 over PCI. The vendor capabilities are found
  in config space, and BAR4 (64-bit, put at 0x82020000 by OpenBIOS) is mapped with
  `mapDeviceMemoryWithRegister`. It negotiates `VIRTIO_F_VERSION_1` and
  `VIRTIO_GPU_F_EDID`, and sets up split virtqueues: controlq with 64 entries and cursorq with 16. Every
  device-visible field is little-endian, written with `OSWriteLittleInt*` (stwbrx and
  sthbrx on PowerPC). The structs are packed and their sizes checked at compile time.
  Used-ring interrupts are off (`VRING_AVAIL_F_NO_INTERRUPT`) and completions are polled.
  The INTx line is taken by a filter interrupt source, only for configuration changes.
- **Framebuffer** (`VirtioGPU.cpp`): one wired, physically contiguous buffer in guest
  RAM, square (2048×2048 by default, or larger when the host display is), is the backing
  of a 2D resource in `X8R8G8B8` format. That is bytes x,R,G,B: Mac OS X's own order, so
  nothing is swizzled. A mode is a `SET_SCANOUT` of a rectangle of it, with a fixed row
  stride. A 60 Hz timer on the driver's own work loop sends `TRANSFER_TO_HOST_2D` and
  `RESOURCE_FLUSH` in one kick, and calls IOGraphics' VBL handler.
- **Modes**: by default only the host's size, read with `GET_DISPLAY_INFO`. When QEMU
  reports a display change, the driver gives the new size a new mode ID and drops the
  cached `IOFBConfig`, as IONDRVFramebuffer does. It then raises IOGraphics'
  connect-change interrupt, and the WindowServer rebuilds its mode list and switches.
  The fixed list (`VirtioGPUFixedModes`=1) is off by default. When the WindowServer
  re-probes a display it goes back to the resolution it remembers for it, whenever that
  size is still offered, so with the list on the desktop stops following the host.
- **EDID** comes from `GET_EDID` and goes to IODisplay through `hasDDCConnect`/`getDDCBlock`.
  The display then shows up as QEMU's monitor (vendor 0x4914, product 0x1234).
- **Cursor**: IOGraphics calls `setCursorImage`/`setCursorState` under its cursor spin
  lock. The driver converts the image into a staging buffer (`convertCursorImage`, 32-bit
  ARGB) and wakes its work loop. The work loop copies the image byte-swapped into a
  64×64 `B8G8R8A8` resource (the byte order QEMU's cursor wants), sends
  `TRANSFER_TO_HOST_2D` and then `UPDATE_CURSOR`, and sends `MOVE_CURSOR` for moves (resource 0
  hides the cursor).

Properties in the personality (Info.plist): `VirtioGPURefreshHz` (60), `VirtioGPUHardwareCursor`
(1), `VirtioGPUEDID` (1), `VirtioGPUFixedModes` (0), `VirtioGPUTestPattern` (0),
`VirtioGPUBufferSide` (0 = automatic). `VirtioGPURefreshHz` can also be changed while
running: `sudo dispctl set VirtioGPURefreshHz 30`.

## Building and installing

It is built inside the guest with Xcode 2.5 on Tiger or Xcode 3.1.4 on Leopard (gcc 4.0,
10.4u SDK either way; the two builds come out the same size, and one binary runs on both).
The flags are those of Xcode 2.5's IOKit Driver template, put in a Makefile:

    cd VirtioGPU && make            # build/VirtioGPU.kext
    sudo cp -R build/VirtioGPU.kext /System/Library/Extensions/
    sudo chown -R root:wheel /System/Library/Extensions/VirtioGPU.kext
    sudo touch /System/Library/Extensions   # then restart

The machine needs `-device virtio-gpu-pci` beside `-device VGA,edid=on`. Without the
kext, Mac OS X ignores the device. Safe boot (`-x`) skips the kext.

## The test machine (m6, `~/osx-vgpu`)

- `tiger-build.qcow2`: an overlay on `aok-vm-bench/macosx/work/tiger-final5.qcow2`
  (Tiger 10.4.11 with tigersrc's sshd), with Xcode 2.5 installed (`installer -pkg
  .../Packages/XcodeTools.mpkg`, from the user's xcode25_8m2558_developerdvd.dmg converted
  to a CD image). `tiger-build.xcode25.qcow2` is the same overlay before the kext was
  installed.
- `tvm.sh TAG`: starts it on the gfx engine (build-doze) with 2 CPUs and 1.5 GB, ssh on
  127.0.0.1:2290, and QMP at `TAG.qmp`. `gs.sh CMD` runs a command in the guest.
  `gbuild.sh`/`ginstall.sh` build from `src/` and install in the guest, then shut it down.
  `gboot.sh TAG` boots and waits for the driver. `shot.sh TAG NAME vgpu` takes a picture
  of the virtio console. `perf.sh TAG N` measures QEMU's CPU while the guest is idle and
  during a full-screen fill. `rot.sh TAG WxH...` resizes through VNC.
- `lvm.sh TAG`: the Leopard 10.5.8 machine (build 9L31a). It is the user's iPad VM "Mac
  OS X Leopard (Tiger upgrade)", copied off the iPad on 2026-12-20 into
  `~/osx-vgpu/leopard-ipad/` (read-only, SHA-256 checked against the copy on the Air in
  `~/vm-copies/leopard-ipad-20261220/`). It has two IDE disks, the system and a 64 GB
  `Data` disk holding `/Developer` with Xcode 3.1.4 already installed, so `lvm.sh` makes
  two overlays and attaches them as the app does (ide.0 units 0 and 1). ssh is on
  127.0.0.1:2291 as `mke`, through `lgs.sh`. The other scripts take `OS=leo` to use it:
  `OS=leo ./ginstall.sh`, `OS=leo ./gboot.sh TAG`, `OS=leo ./rot.sh ...`, `OS=leo ./perf.sh ...`.
- Resizes: `vnc-build.sh` builds the same engine source with VNC
  (`~/osx-vgpu/build-vnc`), and `vncresize.py` sends RFB SetDesktopSize. QEMU passes that
  to the device as a UI size change, which is what the app's window or the iPad's
  rotation does. Use `GPUFIRST=1 ENGINE=.../build-vnc/qemu-system-ppc tvm.sh TAG -vnc
  127.0.0.1:17`: `-vnc display=` cannot name a device, because it is parsed before
  devices exist.

## What was checked (Tiger 10.4.11, m6, gfx engine)

- **G0.2**: the kext maps BAR4, reads the features (`0x101:30000002`: VERSION_1, EDID,
  no virgl on plain `virtio-gpu-pci`), sets up both queues, and `GET_DISPLAY_INFO` returns
  the host's 1280×800.
- **G1**: Mac OS X's own desktop on the virtio scanout, with correct colours
  (pictures from QMP screendump of the `vgpu` console).
- **G2.1**:
  - The WindowServer runs on it as a second display, and as the main one: menu bar,
    Dock and Finder at 1024×768 (`dispctl main 1`, kept across restarts).
  - Mode switches work.
  - The hardware cursor works. QEMU's `virtio_gpu_update_cursor` trace shows the moves
    on the virtio display, and the cursor hides when the pointer leaves it. The cursor
    image dumped from guest memory is Apple's arrow with correct alpha.
  - Resizes from the host are followed: 1280×800 → 1536×2048 (portrait) → 2048×1536 →
    1366×1024 (rounded down to 1360 wide: rows are kept a multiple of 32 bytes) →
    1280×800, with the main display kept on the virtio screen.
- **Cost** at 1024×768, std VGA alone against the virtio display as main, same disk and
  engine (one run each):

  | | VGA (NDRV) | virtio-gpu, 60 Hz | virtio-gpu, 1 Hz |
  |---|---|---|---|
  | QEMU CPU, guest idle (`-display none`) | 4.0% | 9.8% | 4.0% |
  | full-screen fills, guest | 173/s | 176–189/s | 175/s |

  A full-screen redraw costs the same as on the VGA path (G2.1's criterion). The 60 Hz
  copy costs about 6% of a host core more when idle, because every frame is sent
  whether or not anything changed. It falls back to the VGA figure at 1 Hz. Sampling
  QEMU puts most of it on the main loop (command handling and copying), not in the
  vCPUs. Damage tracking would remove it: the stage-4 accelerator's flush hooks, or a
  host-side compare in our QEMU's `transfer_to_host_2d` (not done).

## What was checked on Leopard (10.5.8, m6, gfx engine)

The same source, built with Xcode 3.1.4, unchanged:
- The kext loads, and the WindowServer uses the virtio display, first as a second display
  and then as the main one, with menu bar, Dock and Finder at 1280×800 and correct
  colours.
- Resizes from the host are followed: 1280×800 → 1536×2048 (portrait, as main display) →
  2048×1536 → 1366×1024 (1360 wide) → 1280×800.
- The hardware cursor works: QEMU's trace shows `MOVE_CURSOR` for every pointer move on
  the virtio display.
- Cost, one run each, std VGA alone against the virtio display as main:

  | | VGA (NDRV), 1280×768 | virtio-gpu 60 Hz, 1280×800 |
  |---|---|---|
  | QEMU CPU, guest idle | 4.2% | 11.6% |
  | full-screen fills, guest | 150/s (147 Mpixel/s) | 142/s (146 Mpixel/s) |

  The same pattern as on Tiger. The virtio run used the build-vnc engine, the same
  source with VNC compiled in.
- The main-display choice is per display identity, and that changes when the device
  order changes (`GPUFIRST=1`), so after such a change the display has to be made main
  again.

## G2.2: the app on the iPad
Passed 2026-12-21 on the user's Leopard 10.5.8 VM (M4 iPad):
- Display 1 starts at the iPad's size: the app gives `virtio-gpu-pci` `xres`/`yres` as it
  does the VGA. `dispctl main 1` makes it Leopard's main display, once (see above).
- **The pointer works on it**, from touch and from a Mac's trackpad (Universal Control).
  spice-server allows its client (absolute) mouse with no agent only when there is one
  display (`reds_update_mouse_mode`: `qxl_count == 1 && display_channel_count == 1`), and
  without an agent it passes the client's monitors config to no one. Mac OS X has no SPICE
  agent, so our QEMU stands in for one: `-spice agent-standin=on`
  (`ui/spice-agent-standin.c`, emkey1/qemu branch `aok-vm`), which the app sets whenever a
  Mac OS X VM has a virtio-gpu display. It turns the client's mouse into absolute input on
  the display the client names and its monitors config into `ui_info` for that console.
  QMP tablet positions 0/16384/32767 land at 0,0 / 604,417 / 1207,833.
- **Rotation resizes it**: with "Resize display automatically" on for Display 1, rotating
  the iPad turns Leopard to 832x1210 and back, and the pointer covers the new shape
  (0,0 / 416,605 / 831,1209). This needed an app fix: a window that switched displays kept
  the settings of the display it opened on (the VGA, which has resizing off).
- **The VGA stays**, as the boot screen: with virtio-gpu alone OpenBIOS finds no screen
  ("Output device screen not found") and the boot stops before BootX (m6, 2026-12-20).
  Leopard maps the tablet onto its main display only, so once Display 1 is main the
  pointer cannot reach the VGA screen; use Display 1 after boot.

## Stage 3: the accelerator and the GL plugin (Leopard 10.5.8, m6, 2026-12-21)

The kext can publish an `IOAccelerator` (`VirtioGPUAccel.cpp`). `VirtioGPUAccelerator` in
the personality says when: 0 never at boot (as shipped, since it names the GL plugin), 1
always, 2 on Tiger and Leopard when the device has virgl. `gl/install-gl.sh` sets 2, so after it and a
restart they come up with Quartz Extreme on the GPU path by themselves (checked on m6 in the
simulator, Tiger also on the A10X, 2026-12-22; run it again after reinstalling the kext).
Without virgl 2 leaves it off: a compositor with GL on the CPU is slower than none. In a running system `gl/vgset VirtioGPUAccelerator 1` turns it on. The accelerator
publishes `IOGLBundleName` = `AOKVirtioGLDriver` and `AccelCaps` = 3, and the
framebuffer gets `IOAccelTypes`/`IOAccelIndex`. Personality keys:
`VirtioGPUAccelerator`, `VirtioGPUAccelCaps` (3), `VirtioGPUGLBundle`.

`gl/` holds the GL side:
- `gen.py EXPORTS > aokgld.c` writes a pass-through `gld*` plugin. It forwards every
  entry to a private copy of GLRendererFloat and logs every call, with the memory each
  argument points to, to `/tmp/aokgld-<process>-<pid>.log`. With `-DAOK_DRIVER` it runs
  under its own renderer ID (0x6f00), reports the Quartz Extreme and accelerated flags
  and 64 MB of VRAM, and adds RGBA to pixel-format requests that lack it (the
  WindowServer's does). `exports-10.4.txt` and `exports-10.5.txt` list the entries.
- `install-gl.sh` builds and installs `/System/Library/Extensions/AOKVirtioGLDriver.bundle`
  in the guest, from `aokgld-10.5.c` made by `python3 gen.py exports-10.5.txt`.
- Test tools: `gltest.c` (GLUT, a textured quad; `cc -std=gnu99`), `probe.c` (CGL
  renderer properties), `maxgl.c` (asks for the display's maximum GL surface size, which
  starts the WindowServer's GL compositor, and prints `CGDisplayUsesOpenGLAcceleration`),
  `modeflip.c`, `dbgopt.c` (Quartz Debug options), `cube.m` (a `CGSNewTransition`),
  `vgset.c`.
- `annot.py` annotates `otool -tV` PPC disassembly with resolved PIC references and
  strings; `readptr.py` reads words out of a guest binary.

What was checked:
- With the accelerator on, apps and the WindowServer load our plugin and no other
  renderer. gltest runs through it.
- After `maxgl`, Quartz Extreme reports on (`CGDisplayUsesOpenGLAcceleration` = 1 on both
  displays). The WindowServer creates its GL context, 8 textures, 3 programs and a
  drawable through our plugin. The desktop still draws correctly.
- With the accelerator turned on after login and no blit engine, nothing in a normal login
  starts the compositor (Core Animation apps do), and `CGSNewTransition` fails with 1004.
  With the blit engine, and the accelerator on from boot, Leopard composites every window
  update with GL (2026-12-22; earlier notes here said it never does).
- DTrace's pid provider works on the WindowServer, gdb breakpoints there do not.

### Leopard's desktop with the accelerator on (10.5.8, m6, 2026-12-22)

With `VirtioGPUAccelerator` 1 from boot Leopard showed only the desktop picture. Its
WindowServer draws two strips offscreen, the menu bar's backdrop (`CGXUpdateMagicMenuBar`)
and the Dock's reflection (`CGXUpdateMagicMirror`), into surfaces whose memory is its own,
and uses those surfaces as textures. Four things were wrong, each hiding the next:
1. The kext refused the geometry of a surface in client memory, so Float attached the
   drawable itself and asked the WindowServer for the bounds from inside the WindowServer:
   it waited for ever. The kext now answers, gives the owner the address (buffer client
   method 2), and a surface attach in the WindowServer never reaches Float.
2. Float reads a surface texture through a software surface that GLEngine should have put
   in the texture object (+0x10) and had not: black strips, and once we supplied only the
   pixels, a crash at 0x44 in `gldLoadCurrentTexture`. The WindowServer catches such
   crashes ("Received signal" in `/var/log/windowserver.log`) and never finishes the
   update, so the screen freezes. `surfaceTexture()` in `gen.py` now supplies both.
3. Those textures are read from the last row up, and the region is smaller than the buffer
   (22 rows of 28): the menu bar sat 6 rows too high.
4. Float claims `GL_ARB_fragment_program`, so CoreGraphics made the bar translucent with a
   Core Image filter, which on a software renderer cannot read a texture: a plain white
   bar. In the WindowServer our plugin no longer claims fragment programs or shaders, and
   the bar is the opaque one of a Mac whose GPU has none.

Checked from cold boots, on plain virtio-gpu and on virtio-gpu-gl-pci (simulator engine;
picture read from the framebuffer): windows opened, closed, moved and resized, no crash in
the WindowServer, and the menu bar equal to the one without the accelerator except the
clock. Tiger was checked again with the same files on the GPU path: 1184 draws, none left
undone.

### Leopard on the GPU (10.5.8, m6, simulator engine, 2026-12-22)

The GPU draw path (`owndraw` in `gen.py`, `aokgpu.h`) knows 10.5.8's structures too, one set
of offsets for each version, and `VirtioGPUAccelerator` 2 now turns the accelerator on for Leopard with
virgl. What Leopard's compositor asks for beyond Tiger's:
- its texture combiner (`GL_COMBINE`): opaque windows take their alpha from a constant,
  shadows their black from a constant's alpha;
- shadows as `GL_INTENSITY8`, and a second texture as an edge mask while the Dock's shelf
  changes size;
- the scissor box. Take it at `gldUpdateDispatch`, as Float does: `glScissor` changes
  GLEngine's state at once, while quads from before it still wait to be drawn. Read at the
  draw, the desktop under a window was left out: double shadows and ghosts.

**The blit engine must copy to surfaces.** When a window moves, Leopard copies its pixels on
the screen (`CGXAccessDisplayDeviceSurface`) and draws only the edges with GL. Ours answered
"unsupported"; CoreGraphics then stops asking, but that one update is lost, so the first
window that moved after a boot was torn (the Finder's, pushed up when Calculator's icon made
the Dock grow). `AOKVirtioGA.c` now does that copy where the picture is: in the framebuffer, or
with the plugin's `aokMoveDisplay` in the GPU's render target. Tiger uses it too.

Checked: on by itself with virgl, off on plain virtio-gpu; Expose, Dashboard with widgets, 3
mode changes and window moves: 22447 draws, none left undone, no crash in the WindowServer. A
window brought to a place by copies gives the same picture as one drawn there afresh (Tiger: 0
pixels differ; Leopard: 55, a digit of the free space). Against the accelerator off the picture
differs in the clock and slightly in the Dock (by more than 2: 6000-16000 of 1024000 pixels).

| | off | on the GPU |
|---|---|---|
| Finder window, 60 moves | 16.0-17.8 s | 1.3-1.5 s |
| the same, WindowServer CPU | 13.9-16.7 s | 0.2-0.3 s |
| 15 resizes | 4.5-7.9 s | 1.7 s |
| QEDemo, 8 windows | 7-12 frames/s | 34-36 frames/s |
| QEDemo, 8 windows growing | 5-8 frames/s | 18 frames/s |

To compare with it off, set the key to 0, `touch /System/Library/Extensions`, restart, and see that
there is no `/tmp/aokdw-*.log`: without the touch the old value stays in the kext cache.

Without the GPU (plain virtio-gpu, 1 against 0) it is several times slower than none.
Sleep (m6, 2026-12-23): with the GPU drawing Leopard sleeps and wakes with no draw left undone, twice in a
row; the picture differs only in the clock and the Dock. Without our display it behaves the same, so what follows is USB, not this driver:
- The simulator engine on m6 was built before the engine commit 6e71095afa (the USB controller's
  `AAPL,clock-id`), and there Leopard wakes by itself within a second. Tests on it need that commit's
  nvramrc script given with `-prom-env`. The app's engine has the commit.
- A single key press is sometimes lost (4 of 10 woke it late: 20 s to over 2 minutes; also without any
  virtio display). In 3 of 3 runs a second key 5 s later had it awake within seconds, in the
  picture run once after 20 s. AppleUSBHub logs a 10 s time-out at each sleep. Not looked into further.

Not tried on Leopard: any iPad.

## Stage 3 on Tiger: GL compositing through our plugin, and our own draw path (10.4.11, m6, 2026-12-21)

G3 passed on Tiger: QE is reported, the WindowServer composites with GL through our
plugin, and texture creation and the compositor's draw path can be our own code.

What it took, in order:
- **A 2D blit engine** (`gl/blit/AOKVirtioGA.c`, `AOKVirtioGA.plugin`). CoreGraphics sets
  the display's QE flag only if `IOPSAllocateBlitEngine` gets a GA CFPlugIn from the
  framebuffer's `IOCFPlugInTypes` (UUID ACCF0000-...-000A2789904E) with a CopyRects
  blitter and a solid-fill Rects blitter. Ours does both in software on the framebuffer,
  which it maps through our accelerator's buffer client (type 0x100, memory 0). Personality
  key `VirtioGPUBlitPlugin`; the framebuffer also gets `IOAccelRevision` 2.
- **An IOAccel surface client** (`VirtioGPUSurface.cpp`, type 0). CoreGraphics clears the QE
  flag again if `IOAccelCreateSurface` fails. All 18 selectors are implemented: lock and
  unlock give the WindowServer kernel memory per surface, and flush copies the visible
  rects to the framebuffer. With both of these, Tiger's WindowServer draws the
  desktop through them, and it starts its GL compositor through our plugin.
- **Window drawables without CoreGraphics client calls.** Float attaches a window drawable
  (`gldAttachDrawable(ctx, 0x50, {connection, window, surface ID})`) with
  `CGSGetSurfaceBounds`/`CGSLockWindowBits` and the like. Inside the WindowServer those
  wait on the WindowServer itself, so it hung (seen with gdb). In the WindowServer our
  plugin makes that attach an offscreen one (0x35, `{width, height, rowBytes, base}`). The
  base is the framebuffer at the bounds of the update; the kext reports them through
  buffer client method 0 (`surfaceInfo(id)`; the surface registry is in the accelerator).
- **The compositor is GL.** `/tmp/aokgld-blind` makes GL draw into scratch memory, and
  the screen then stops changing: what is on it was composited by GL through the plugin.
- **Our own textures and draw path** (`/tmp/aokgld-owndraw`, WindowServer only). GLEngine
  does transform and lighting and hands the renderer finished primitives through a table
  of renderer procedures (`gldInitDispatch`'s first argument, not the GL dispatch table).
  The compositor uses two of them: [14] `gldRenderQuads(ctx, vertices, count, flags)` and
  [18] `gldRenderPolygonPtr(ctx, vertex pointers, count, flags)`. The plugin keeps its own
  texture objects, built at `gldCreateTexture`/`gldCreate|ModifyTextureLevel` from
  GLEngine's texture object. It draws those quads and polygons itself: textures, colour,
  `GL_COMBINE`/modulate/replace, and blending with ONE/ZERO/SRC_ALPHA/ONE_MINUS_SRC_ALPHA.
  Float's procedures are then not called. With Float also blinded, the screen is all our
  drawing: 820 draws, 6.0 million pixels, nothing left to Float. Below the menu
  bar, 17 of 985,600 pixels differ from Float's own rendering: 13 are the blinking text
  cursor, 4 are at the front window's corners (by 11-12 levels, not explained). The
  first version sampled nearest only, which also got the Dock's three
  running-application triangles wrong; the texture object's filters are now honoured. The
  layouts are in `gen.py` and in `../docs/macosx-virtio-gpu.md` section 4.5.

Test switches in the guest (files): `/tmp/aokgld-blind`, `/tmp/aokgld-owndraw`,
`/tmp/aokgld-countprocs` (counts renderer procedure calls into `/tmp/aokdw-PID.log`),
`/tmp/aokgld-dumpdisp`. The accelerator still has to be turned on after boot, and the
WindowServer restarted (`killall -KILL WindowServer`) to pick it up.

Not done: a surface that is not on the framebuffer is not presented (CoreGraphics
flushes through the context's dispatch table, not `gldFlush`). Mappings are not renewed
when the display mode changes. Leopard's WindowServer does not composite windows with
GL in normal use, so there the compositing and own-draw parts are unverified.

## Stage 4, first step: virgl from the guest (Tiger 10.4.11, m6, 2026-12-21)

The kext has a virgl context client (`VirtioGPU3D.h`, type 0x200 on the accelerator): one
virgl context per open, 3D resources with mapped guest backing, transfers both ways, a
256 KB mapped command buffer, and submission with or without a fence. It exists only when
the device offers virgl (`virtio-gpu-gl-pci`); on plain `virtio-gpu-pci` the open fails and
the display works as before (checked).

`gl/virgl3d.c` drives it with no GL library, and every pixel is read back. With the patched
virglrenderer all of it passes: clears of A8R8G8B8, B8G8R8A8 and R8G8B8A8 targets, an
A8R8G8B8 upload copied on the GPU to B8G8R8A8, and X8R8G8B8 up and back (0 of 24,000 pixels
wrong each). A small unfenced submission took 0.15 ms.

**Byte order.** Commands, vertices and constants are written little-endian by the guest.
Pixels stay in Mac OS X's own order, which virgl calls A8R8G8B8/X8R8G8B8. On GLES
virglrenderer did not know those two formats ("Unknown format is 4"), so with the GL device
even the plain framebuffer was refused (`SET_SCANOUT` failed with 0x1203) and the virtio display
stayed off. `host/` has the two virglrenderer patches (m6 `~/aok-vm-bench/virgl/src-be`,
branch `aok-be-argb`, on c78e081c; not pushed to the fork, not in any app build):
1. `egl`: the fence thread's context gets the current context's EGL config. ANGLE in the simulator
   refuses one without a config; QEMU then never completes a fenced command, and the guest hangs.
2. `vrend`: the two formats, stored as RGBA8 and reordered on the CPU as BGRA already is.

The test bed is `test/simqemu.sh`: the simulator's PowerPC engine, run standalone with
`simctl spawn` in the simulator "AOK vgpu". `VIRGL=` chooses the directory of another
libvirglrenderer:

    DISK=$PWD/tiger-build.qcow2 ENGINE=$PWD/simqemu.sh GPU=virtio-gpu-gl-pci,id=vgpu \
      VIRGL=~/aok-vm-bench/virgl/out-be-ios_simulator-tci/lib bash tvm.sh g1

The GL device's picture in the app is right: `test/appgl.sh` runs Tiger in AOK VM in the
simulator, with `virtio-gpu-gl-pci` as the first display and the patched virglrenderer in the app.

## Stage 4, second step: Tiger's compositor on the host's GPU

`gl/aokgpu.h`, included by the plugin, turns the WindowServer's quads and polygons into virgl
commands. It is used when the device has virgl; otherwise Float draws as before.
- One render target of the display's size, starting with what was on the screen. The kext
  shows it instead of the framebuffer (`kVGPU3DPresent`), so a frame needs only a flush and
  no copy. Destroying it, closing the client or a mode change brings the framebuffer back.
- Each window tile is a host texture, uploaded only when the client changed it, through one
  2 MB staging buffer and `COPY_TRANSFER3D`, in order with the draws.
- Channels are chosen in the shaders. With the sampler view's swizzle, shadows (alpha kept in
  R8) came out as black boxes in the simulator.

Results, Tiger 10.4.11 in the app in the iPad simulator on m6, 1280x800:

| 200 scripted Finder window moves (3 runs) | WindowServer CPU | elapsed | host app CPU |
|---|---|---|---|
| Float | 1.49-1.55 s | 2.05-2.13 s | 4.1-4.3 s |
| GPU | 0.38-0.45 s | 1.00-1.07 s | 2.0-2.3 s |

- Pixels, GPU against Float: 106 of 1,024,000 differ: 71 at the menu bar clock, 32 at the
  Dock's running-application triangles, 3 not explained.
- Expose and Dashboard work on the GPU: 3,200 draws, none left undone.
- Most of the plugin's earlier cost was its own call tracer. It now runs only with
  `/tmp/aokgld-trace` present.

- Resolution changes work: 1280x800 to 1024x768 and back, and to 640x480 and back, with
  a new render target each time and a right picture (`VirtioGPUFixedModes` 1, `test/guest-modes.sh`).

**The pointer vanished: our driver's fault, fixed.** Mac OS X often sets the pointer's image while it is
hidden. We sent that as `UPDATE_CURSOR` with resource 0, for which QEMU does not read the image, and showed
the pointer with `MOVE_CURSOR`, which brought back the old image, or an empty one after a start. The driver now
keeps a new image until the pointer is shown, and sends a command again if the queue was full. It
also sends the hot spot (it was 0,0), so that a host that places the pointer itself (a touch, a
trackpad) puts the arrow's tip under the finger and not 4 pixels away. Checked in the app with the GPU
drawing and the relative mouse: arrow, text cursor, to the other display and back, after a sleep.
Not checked: a touch or trackpad (the tablet), Leopard.

**Sleep/wake froze the screen: our driver's fault, fixed.** IOGraphics holds every call to a
framebuffer from the start of a sleep until the driver reports `kIOFBNotifyDidPowerOn`. Our driver was
never asked to power on: a framebuffer driver has to register for power changes itself
(`IONDRVFramebuffer::initForPM` does; `IOFramebuffer` only joins the power tree). `initPower` and
`setPower` in `VirtioGPU.cpp` now do what Apple's does. It hit the plain 2D driver too: the first test
missed it, because the WindowServer hangs only when it next asks the framebuffer something, so
`test/sleep.sh` asks for the mode list after waking. Checked: plain virtio as the second
display, the GL device as the main one, and twice in a row in the app with the GPU drawing. Display sleep is
not covered: an earlier note here said it works, but the log of that run shows no power change (see Open).

**Restarting Tiger hung: a QEMU bug, already fixed in the engine.** While the time base was
frozen (Mac OS X sets the two CPUs' alike that way), QEMU kept its offset instead of its value.
After a warm restart that gave a negative time base, and the kernel span in its timer code.
`test/warm.sh` on one disk, `-smp 2`: without the patch the first restart hangs; with it
Tiger is back in 28 s. It hangs without any virtio display too. emkey1/qemu 983b65c0fb
(2026-12-20, in `aok/ENGINE`) makes the same change; the host QEMU of these tests was built from
an older copy (m6 `src-doze`), which `host/qemu-0001-*.patch` fixes. No engine patch is needed.

**On the A10X iPad (Tiger, 768 MB, two CPUs, 2026-12-22).** The first run on the GPU path was
slower than no accelerator, because the guest's CPU was the limit. Two causes, both fixed:
- The driver made a new buffer at every reshape of the display surface, twice a frame (41% of
  WindowServer's display update). It now keeps the buffer while the shape fits, and zeroes it
  when the size changes (without that, old rows ended up on the screen).
- Float, which draws nothing here, still converted each changed texture and rebuilt its software
  pipeline (a third of the rest). The plugin now keeps those updates and gives them to Float
  only if one of Float's procedures is really called ("float updates" in the log): 39213
  kept and none needed in the last run.

Moving a Finder window 200 times (`test/guest-drag.sh`) now takes 1.4-1.8 s of WindowServer CPU
and 3.5-4.7 s in all, against 9.8-10.6 s and 11.6-12.9 s without the accelerator.
Neither fix changes the picture (`cmpraw.py`: only the clock differs). Restarts work, taps land
where they should, and the accelerator is on after a plain boot.

Expose (F9, F10, F11) with QEDemo running, Dashboard with a widget, and 1024x768, 640x480, 1280x1024 and
back to 1360x1024 all give a right picture on the A10X, with no draw left undone
(`test/guest-expose.sh`, `guest-dash.sh`, `guest-modes-pic.sh`; `hotkey.c` presses the keys).

Turning the iPad resizes Tiger to 1024x1366 and back to 1360x1024, and two sleeps with a tap to wake
both came back with a right picture and no draw left undone (`test/guest-watch.sh`, 2026-12-22). The
display needs "Resize display automatically"; without it a turn leaves bars. Tiger was turned back
once while it slept: the screen stays blank until it wakes, then it takes the new size.

**Waking took 32-41 s on the iPad: the CD drive, not this driver.** The app put a Mac's CD behind the hard disk on
one IDE bus (`ide.0` unit 1). On m6 the same place gives 41 s, with or without a disc, and 34 s with no virtio
display at all; no CD, the CD on `ide.1`, or the CD as the first unit with the disk behind it gives 5-6 s, on the
plain and the GL device alike. The app now puts such a CD on the other bus (`classicMacCdSlots`); hard
disks keep their places. With that layout Tiger and Leopard start from the disk, and Mac OS 9 from the
disk and from its CD (m6). On the A10X, with the CD in, the Finder answered about 3 s after the tap (36 and 41 s before).

Test switches, read by the plugin in the guest: `/tmp/aokgld-novirgl` (Float draws),
`/tmp/aokgld-nodefer` (Float is updated every time; read when the WindowServer starts),
`/tmp/aokgld-owndraw` (our CPU path), `/tmp/aokgld-grab` (every frame to a file). `test/`
has the guest scripts (`guest-*.sh`) and the comparison (`cmpraw.py`).

Open:
- The Dashboard ripple does not appear when a widget is added (the widget is drawn, nothing left
  undone). The Dock names the Core Image filter `CIShapedWaterRipple` for it, so it probably needs
  a GPU that runs Core Image, which is stage 5.
- Leopard on the GPU: the iPad is not tried yet. A key sometimes fails to wake it (USB, see above).
- Display sleep cannot be tested: with `displaysleep` 1 Tiger never sleeps the display on this
  machine, with or without our driver (m6, 140 s idle; A10X, 258 s idle), and why is not known. Do not
  force it with the display wrangler's `IORequestIdle`: that panics Tiger in Apple's
  IOGraphicsFamily (+0x9320, a null pointer), also without our driver.
- A draw the GPU path cannot do would go to the hidden framebuffer and be missing on the
  screen. None has been seen (the plugin's log counts them as "not done").

**Screenshots** (2026-12-23). `screencapture` gave a black picture on Tiger and Leopard: CoreGraphics reads the
framebuffer (`copyDisplayRegionToBuffer`), and that is not drawn while the kext shows the GPU's render target. It
waits for the blit engine first (`IOPSBlitIdle`, our `waitComplete`), so that now has the GL plugin copy the
render target into the framebuffer (`aokReadDisplay`). CoreGraphics also waits when windows move and the cursor
hides, where a copy would be too slow, so `waitComplete` looks at who called: at most once for each
caller it finds the function in CoreGraphics' file on disk (in memory, Leopard has no names of private functions). Should
a CoreGraphics have no function of that name, screenshots are black as before and nothing else changes.
Tested on 10.4.11 and 10.5.8 (m6): the pictures are the screen's, 0 pixels of 1280x800 differ, also after a window
moved; a full-screen one takes 0.6-0.9 s on Leopard; 200 window moves cause no copy; with QEDemo running its cube is in the picture.
On Leopard `screencapture` run over ssh is always black, since it does not reach the WindowServer from there; use
`sudo launchctl bsexec PID-OF-FINDER screencapture ...`. Programs that read the framebuffer themselves
(`CGDisplayBaseAddress`; perhaps Screen Sharing) still see nothing; not tested.

## A demo: `demo/QEDemo.m` (10.4 and 10.5, 2026-12-21)

One Cocoa app, built on Tiger against the 10.4 SDK (`demo/build.sh` in a guest with Xcode), that
runs on both. Translucent, shadowed windows drift, fade and grow (the WindowServer's compositing:
the host's GPU with Quartz Extreme on), and an `NSOpenGLView` spins a lit, textured cube (the
application's own OpenGL: today our plugin hands it to Apple's CPU renderer; stage 5 would
change that). A status window shows whether Quartz Extreme is on, the cube's renderer and both
frame rates; space pauses, + and - change the number of windows. `-seconds N -windows M` runs
it for N seconds and prints the averages. `QEDemo.iso` (made with `hdiutil makehybrid -hfs
-iso`) carries it to a machine without a network.

On m6, both with the plain 2D virtio display (no GL device), so Quartz Extreme off:

| | cube renderer | 8-10 windows | cube |
|---|---|---|---|
| Tiger 10.4.11 | Generic (0x20248) | 11-16 frames/s | 11-16 frames/s |
| Leopard 10.5.8 | Apple Software Renderer (0x20400) | 10-12 frames/s | 10-12 frames/s |

On the A10X, Tiger with the GL device, frames/s over 12 s (`test/qedrun.sh`; Quartz Extreme on
after a plain boot, off with `VirtioGPUAccelerator` 0):

| | Quartz Extreme off | on |
|---|---|---|
| 8 windows, moving and fading | 5.5 | 23-28 |
| 16 windows, moving and fading | 4.7 | 18 |
| 8 windows, plus the cube | 3.9 | 9.5-10.6 |
| 8 windows, growing | 3.9 | 8.7-9.6 |

A frame changes all windows in one display update. The first version of the demo made an update
for each window (`-batch NO` does so still), and Tiger does at most 60 updates a second, so
8 windows could not pass 7.5 frames/s; there it was 5.5 off and 6.5 on.

The cube says little about OpenGL: the demo spends most of its time on its floating windows. Use `glbench` (below).

## Stage 5: an application's OpenGL on the GPU (Leopard 10.5.8, m6, 2026-12-23)

`gl/aokapp.h`, off unless `/tmp/aokgld-appgpu` exists when a program starts. GLEngine transforms,
lights, clips and culls on the CPU as before. Its finished vertices are drawn by the host's GPU, with
depth and stencil, into a render target per GL context (a program has one virgl context for all of
them). When a picture is finished (a swap, `glFlush`, `glFinish`) the WindowServer takes it on the GPU, below;
at a `glReadPixels` it is copied back into the buffer of Apple's renderer.

**On the GPU:** up to 16 contexts in a program, depth, stencil, scissor, alpha test, blending, polygon
modes and offset, fog, secondary colour, lines and points with width and stipple, two textures with the modulate,
replace, blend, add and decal environments, mipmaps, 1D and rectangle textures, the usual formats,
textures drawn through a framebuffer object, and anti-aliased pixel formats.

**Left to Apple's renderer:** fragment programs and GLSL, `GL_COMBINE`, logic operations, smooth lines and
points, polygon stipple, two-sided stencil, the accumulation buffer, `glDrawPixels`, `glBitmap`, and drawing
into a framebuffer object. Without a depth or
stencil buffer only that piece goes there, and the GPU goes on after it. With one Apple's renderer keeps the
context for good, and that one frame may be wrong (its depth buffer has nothing of what the GPU drew).
The log says which: "app: ...", and every 10 s "-- app: context ..." with the counts.

`demo/gltest.m` draws 33 small scenes, one per feature (`gltest [-aa] DIR [SCENE...]`; build:
`cc -O2 -o gltest gltest.m -framework Cocoa -framework OpenGL`). GPU against Apple's renderer, 65536 pixels each:
- Plain: 28 scenes within 2 of 255 everywhere. Flat 15, lines 54, stencil 9 and wire 19 pixels differ, on edges.
  Mipmap differs in 10821: the levels are right, the blend between two levels is slightly shifted.
- Anti-aliased (`-aa`): 24 scenes within 2. Small differences in flat, lines, offset, points, stencil and wire,
  mipmap as above. In two the GPU's picture matches the plain one and Apple's does not: its stipple is
  half as long, and its framebuffer scene has a black background and lacks a rectangle.

**The picture goes to the WindowServer without leaving the GPU.** A window's buffer is memory that the program and
the WindowServer both have, at the same address, and the WindowServer makes textures of it, 256x256 a piece. The
program copies its picture to a second resource (it goes on drawing in the first), tells the kext which buffer that
belongs to (`kVGPU3DShare`), and writes a 16-byte note into the buffer instead of the pixels. When the WindowServer
would upload a piece, it asks the kext whose picture is at that address (`kVGPU3DFind`, once a frame), checks the
note, and copies from the resource (`kVGPU3DBorrow`). Whatever else is written to the buffer takes the note away, and
then the pixels count again. The kext keeps a borrowed resource until the last user lets go, since a virgl context
that names a missing one is dead. The pixels are copied as before when the WindowServer does not draw on the
GPU, for anti-aliased formats (Chess: Apple's renderer makes the small picture from the large one), and with the test switch
`/tmp/aokgld-noshare`.
`demo/wintest.m` compares what is on the screen with and without: 18 cases (moved partly off the screen,
resized, read back, a piece by Apple's renderer, covered, the context gone, ...) are the same. Ten programs killed
while drawing left nothing behind.

Speed, simulator engine, window in front, frames/s, two rounds (`demo/glbench.m`; "copied" is with `aokgld-noshare`):

| | 640x480: Apple's | copied | shared | 1240x700: Apple's | copied | shared |
|---|---|---|---|---|---|---|
| cube, lit and textured | 28-29 | 70 | 76-78 | 14 | 27-28 | 31-33 |
| 20 blended layers | 2.1 | 17 | 16 | 0.8 | 6.3-6.5 | 6.7 |
| torus, 5760 lit triangles | 33-35 | 58-59 | 68 | 17-18 | 25 | 29-30 |

So the copies cost 1-2 ms a frame at 640x480 and 4-6 ms at 1240x700. **The simulator's OpenGL is
Apple's software renderer** (`sample` of the engine shows it), so the rest of a frame there is the Mac's CPU filling pixels, and
these figures say little about an iPad. That is not measured. In a frame of the cube both programs also wait for the
host to work through their commands (about 3 ms each), since the kext returns from a submission only then.

Flurry, full screen, before the sharing: 8 `glFlush` calls a second with Apple's renderer, 28 on the GPU.

What programs met: Chess and Flurry (two contexts) draw wholly on the GPU with a right picture; so does
QEDemo's cube, at the same 33 frames/s as before (its floating windows are the limit). Grapher's 2D window
uses no OpenGL; its 3D graphs were not tried. SuperTux showed no window and loaded no renderer in 34 s; not
looked into, and not tried with the switch off.

Two things found on the way:
- The wrappers around the renderer's procedures passed 8 arguments, but `gldReadPixels` has 10: `glReadPixels`
  did nothing in a program whose procedures were wrapped. They pass 14 now. Nor did they pass floating-point
  arguments, which `glBitmap` has: what we did first could overwrite them, so its first pictures got lost,
  depending on how the compiler used the registers. They pass all 13 now.
- CGL gives a format to a program that asks for an accelerated one only with bit 0x100 in the format's flags.
  Without it Chess took its second choice. The bit is set only with the switch on.

Next, in this order:
1. Leopard's figures on an iPad, and submissions that do not wait for the host;
2. Tiger's offsets;
3. `GL_COMBINE`, more than two textures, 3D and cube textures, reading depth back;
4. fragment programs and GLSL, which Core Image and the Dashboard ripple need: the large part.

## Not done yet
- Sleep/wake is not handled beyond accepting the power attribute. Gamma and the 8-bit
  CLUT are accepted and ignored. Only 32-bit depth is offered.
