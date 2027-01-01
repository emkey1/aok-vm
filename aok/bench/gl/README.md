# GL on an iPad (2026-12-19)

The user: "Yes, measure GL" ("use the m4 iPad"). Devuan 6 arm64 ("Devuan Ultimate ARM64", from MBP5's
engines/vms-arm64-devuan) on the GL display device (virtio-ramfb-gl: virgl on UTM's virglrenderer 1.3.0, on
ANGLE's Metal backend), 4 CPUs, 2 GB, on the M4 iPad (iPad16,4) in build 17's app with the gfx engines.

## Method

`glrun.sh DEVICE LABEL [setup]` copies a test copy of the machine ("GL Test ARM64": `aokjob=vdb`, a job disk
and an empty output disk) to the device (setup: the whole 1.2 GB bundle; later only the configuration and the
two small disks), starts it, waits for the job's tar on the output disk and prints the job's log;
`TRACE="..."` adds QEMU trace events to Data/debug.log. `gljob.sh` is the job (the image's rc.local runs it as
root): the guest's renderer (eglinfo), kmscube, nine glmark2-es2-drm scenes on screen and with
`--off-screen` (glmark2 finishes each frame off screen, so a frame there is its round trip to the host's GPU),
and three scenes with `LIBGL_ALWAYS_SOFTWARE=1`, which glmark2's GBM path ignores (still virgl: not a
software reference). On screen glmark2-drm printed "Failed to set crtc: -22" for every frame and still scored, so
its frames were not shown, here and in the tables below. Not ours (2026-12-31): Linux's virtio-gpu takes only XR24
for its screen (`modetest -s ...@AR24` fails too, on Homebrew's QEMU as well), and glmark2 asks for a surface with
alpha. `--visual-config red=8:green=8:blue=8:alpha=0` has none and shows them; `gljob.sh` passes it since.

## Fences waited 10 ms (engine ab5f9df6b9)

The guest gets virgl, OpenGL ES 3.0 (Mesa 25.0.7). With the engine before ab5f9df6b9, every off-screen scene ran
at 65-79 frames a second whatever it drew (13-15 ms a frame) with the guest mostly idle. The fence trace
(`TRACE="virtio_gpu_fence_ctrl virtio_gpu_fence_resp"`) showed why: a SUBMIT_3D's fence retired in 1.1-1.7 ms
while the guest kept submitting (each command's handling polls the renderer) and in 10.6-13 ms whenever the
guest stopped to wait. virglrenderer's sync thread, which reports fences as the GPU retires them, never
starts on Darwin: UTM's fork (virgl_renderer_init) drops VIRGL_RENDERER_THREAD_SYNC and ASYNC_FENCE_CB for
vrend unless sys/eventfd.h exists, silently, so QEMU's 10 ms fence_poll timer retired them. ab5f9df6b9 polls
every 1 ms on hosts without eventfd. (The first reading here blamed create_eventfd in
vrend_renderer_use_threaded_sync; that is never reached: no "Failed to create eventfd" in the log.)

| glmark2 (M4) | 10 ms poll | 1 ms poll (ab5f9df6b9) | 250 us poll (tried, not kept) |
|---|---|---|---|
| on screen, score | 282, 340 | 491 | 492 |
| off screen, score | 71, 73 | 221 | 197 |
| build / texture / shading / bump | 77 / 73 / 75 / 74 fps | 248 / 245 / 248 / 245 | 245 / 243 / 244 / 244 |
| effect2d / pulsar / jellyfish | 75 / 74 / 73 | 327 / 238 / 261 | 196 / 237 / 208 |
| refract / terrain | 69 / 65 | 106 / 80 | 91 / 80 |
| fence latency p50 / p90 | 1.64 / 11.29 ms | 2.49 / 3.89 ms | |

With the 1 ms poll a light frame is a steady 4.0-4.1 ms: its fence retires 2.65 ms after the submit, and the
guest takes ~1.2 ms to the next one. A 250 us poll did not shorten it.

## The fence thread on Darwin (virglrenderer-fence-pipe.patch)

`virglrenderer-fence-pipe.patch` (UTM's fork at 5d26f605, the commit patches/sources names; m6
~/aok-vm-bench/virgl/src, branch aok-fence-pipe 191dcabc) gives vrend's sync thread the channel the proxy
already uses, create_fence_pipe(): an eventfd, or a nonblocking pipe elsewhere, and passes the two flags
through wherever it exists. QEMU does not read the channel; with ASYNC_FENCE_CB the thread hands each fence to
QEMU's callback (a bottom half) itself. `virgl-build.sh` builds it on m6 against the engines' sysroot as
build_dependencies.sh does (PyYAML in a venv there) and makes the framework with the shipped one's install
names; its exported symbols are the same. On the M4 in place of the app's framework, engine ab5f9df6b9:

| glmark2 (M4) | 1 ms poll | fence thread |
|---|---|---|
| on screen, score | 494 | 680 |
| off screen, score | 216 | 596 |
| build / texture / shading / bump | 251 / 250 / 247 / 248 fps | 812 / 788 / 765 / 773 |
| effect2d / pulsar / jellyfish | 317 / 237 / 236 | 658 / 737 / 631 |
| refract / terrain | 91 / 80 | 134 / 81 |
| fence latency p50 / p90 / p99 | 2.49 / 3.89 / 12.68 ms | 0.89 / 1.29 / 10.73 ms |

(Before it, the rebuilt framework with only the pipe in vrend scored 216: the gate above held.) A light frame is
now ~1.25 ms. No warning, fence timeout or GL error in the log. terrain (~12.5 ms a frame) did not move: it
is the GPU's. For scale, AOK-Workstation's zink on venus scores 1016-1299 on the M4 (its full default suite,
roadmap.md), against virgl's 680 here (this subset). The patch is emkey1/virglrenderer aok-fence-pipe
191dcabc; to ship it, VIRGLRENDERER_REPO and VIRGLRENDERER_COMMIT point there, so the sysroot is built with it.

## The A10X (2026-12-20)

The user: "Yes, run it". `glrun.sh 5c56dee8545a5a555e052ecd50aa0e3ca9334a3b a10x-gl1 setup` on the A10X iPad
(iPad7,2, iPadOS 17.7.11) in the app installed there for the doze and screen tests (build 17's app with the
gfx engines, engine 7db2337d18: the 1 ms fence poll, not the fence thread, whose framework only the M4 has).
The same machine, 4 CPUs, 2 GB. The guest gets virgl, OpenGL ES 3.0 on ANGLE's Metal renderer ("Apple A10X
GPU"); no GL error or fence timeout in the log.

| glmark2 | A10X, 1 ms poll | M4, 1 ms poll |
|---|---|---|
| on screen, score | 134 | 491 |
| off screen, score | 100 | 221 |
| build / texture / shading / bump | 136 / 137 / 136 / 138 fps | 248 / 245 / 248 / 245 |
| effect2d / pulsar / jellyfish | 78 / 133 / 107 | 327 / 238 / 261 |
| refract / terrain | 27 / 22 | 106 / 80 |

The light scenes sit at a flat 7.3 ms a frame whatever they draw, the shape the M4 had before the fence thread
(4.0 ms there), so the fence round trip, not the GPU, bounds them; refract and terrain (38 and 46 ms) are the
A10X's GPU. On screen it prints "Failed to set crtc: -22" for every frame too.

That reading was wrong. With the fence thread (the user: "Yes, install it"; the M4's app, gfx-m4/fix1, with
the patched framework, installed on the A10X; a10x-gl2, then a10x-gl3 with the fence trace):

| glmark2 (A10X) | 1 ms poll | fence thread |
|---|---|---|
| on screen, score | 134 | 142, 139 |
| off screen, score | 100 | 109, 110 |
| build / texture / shading / bump | 136 / 137 / 136 / 138 fps | 154 / 150 / 144 / 147 |
| effect2d / pulsar / jellyfish | 78 / 133 / 107 | 90 / 147 / 118 |
| refract / terrain | 27 / 22 | 29 / 24 |
| fence latency p50 / p90 / p99 | | 4.02 / 6.07 / 44.54 ms |

8-10%, not the M4's threefold. A light frame's fence now retires 4.0 ms after its submit (the M4: 0.89), and
the frame is 6.5-7 ms: the host itself (ANGLE on the A10X's Metal) takes the 4 ms, and the guest's ~2.7 ms
between frames is the A10X's slower CPU running the guest. The poll was costing only ~0.5 ms a frame here.
(Fence latency: SUBMIT_3D fence_ctrl to fence_resp, from `-msg timestamp=on`; the same count gives the M4's
0.89 / 1.29 / 10.73 from m4-gl6.)

## Vulkan in the background, and an exception from MoltenVK (2026-12-20)

The user: "Yes, start them" (the two fixes from AOK-Workstation's GPU stack, TODO graphics item (6)).

- `moltenvk-background-gate.patch` (UTM's MoltenVK 05604465 + iSH-AOK's 71755f3fd0; m6
  ~/aok-vm-bench/mvk/MoltenVK.git, branch aok-vm-bg a34754d): iOS refuses a command buffer committed from the
  background (NotPermitted), and MoltenVK took that for a lost device and a lost GPU. Now a gate
  (mvkAOKSetGPUAllowed, exported; defined in MVKQueue.mm so the Xcode project needs no new file) holds every
  commit while the app is away, and a refused one loses only its own work. The app (VMSessionState) closes the
  gate when a running machine is to run on in the background, and opens it when the app comes back; it finds
  the function with dlopen(RTLD_NOLOAD) on the app's MoltenVK, since the Vulkan loader opens it locally.
- `virglrenderer-venus-objc.patch` (on the fence patch; m6 ~/aok-vm-bench/virgl/src, branch aok-venus-objc
  3c6ca3d6): every venus command dispatch runs under an Objective-C @try, so an NSException from MoltenVK ends
  that guest's Vulkan context (a lost device to it) instead of the app and every machine in it. Not exercised:
  nothing here makes MoltenVK throw.

The test (`vkrun.sh DEVICE LABEL BGAT BGFOR`, `vkjob.sh`, `vkloop.c`): "GL Test ARM64" with Run in Background
on runs vkloop, offscreen Vulkan on venus (a 16 MB vkCmdFillBuffer per pass, a fence wait of 5 s at most, a
lost device made again), and BGAT seconds after the launch the bench app takes the screen for BGFOR seconds.
(vkmark and vkcube can't be the test: everything that presents dies at once on venus here, the host saying
"failed to import resource: invalid res_id".) On the A10X, 150 s and 25 s:

- The app as it was (a10x-vk1): the moment it went to the background MoltenVK logged "Lost VkDevice after
  MTLCommandBuffer ... Insufficient Permission (to submit GPU work from background)"; the guest's driver was
  "stuck in fence wait", then "aborting on ring fatal error": Vulkan gone, the program killed.
- With both patches and the app's gate (a10x-vk2, gfx-m4/bg): no pass while away (145-175 s of uptime), then
  ~245 passes a second again, to the end of the 240 s, with no error from MoltenVK.

Both runs also show, in the foreground, a fence wait running out at 5 s every 6-7 seconds (VK_TIMEOUT; Mesa:
"stuck in fence wait"), each time after a few hundred passes at ~245 a second. Not looked into.

## Why nothing Vulkan reaches the screen on venus (2026-12-20)

Every Vulkan program that presents dies on venus here (vkmark, vkcube; the host: "failed to import resource:
invalid res_id"). The buffers it presents into are allocated by the guest's GL driver (GBM, a virgl resource
in vrend), and venus runs behind virglrenderer's render-server proxy, which hands a guest resource to venus only
as a dma-buf (proxy_context_attach_resource). vrend on Darwin has none to give: the host log has "proxy:
exported res N to unexpected fd_type -1" for each, then the import fails and the context is fatal. Sharing a
GL buffer with Vulkan on Darwin needs another handle (an IOSurface, which ANGLE and MoltenVK both take): new work
in virglrenderer's proxy, vrend and venus.

Mesa's copy present needs no shared buffer. `vkpresent.sh` on the A10X (a10x-vksw2), to an Xvfb, venus alone:

| | normal present | MESA_VK_WSI_DEBUG=sw |
|---|---|---|
| vkmark (xcb) | "No suitable Vulkan physical devices" | venus, cube / vertex / texture / shading 48 / 50 / 49 / 48 fps |
| vkcube (xcb) | asserts, no device | venus, 300 frames not done in 60 s |

With every ICD offered (a10x-vksw), the programs pick llvmpipe instead (vkmark 2-6 fps). So MESA_VK_WSI_DEBUG=sw
in a machine's environment would give its Vulkan programs the iPad's GPU on screen, by a CPU copy a frame.
vkcube's stall looks like the fence waits below.

### On the M4 they present, without the copy (2027-01-01)

The section above is the A10X on 2026-12-20, and it does not hold for every device. In build 18 on an M4 iPad vkcube draws
on venus in the machine's desktop (labwc on virgl), to Wayland and to X, with Mesa as it is (Mesa 25.0.7). The time 600
more frames take (Wayland) or the whole run of 360 (X), at 1600x1000, FIFO:

| | as it is | MESA_VK_WSI_DEBUG=sw |
|---|---|---|
| Wayland, 3 runs | 1.34, 1.91, 1.81 s (about 355 fps) | 3.75, 3.19, 3.37 s (about 175 fps) |
| X (Xwayland), 2 runs | 2.43, 2.73 s | 8.07, 8.34 s |

In the iOS simulator both vkcubes abort (demo_prepare_buffers): the buffer is a linear image, and the host says
"vkCreateImage() : This device does not support rendering to linear (VK_IMAGE_TILING_LINEAR) images". With the copy they
draw there, given `--use_staging` (without it the simulator's Metal ends the app over a linear texture; the M4 needs no such
option). Whether the A10X fails for the same reason now has not been looked at.

`vkdesk.sh` is the job: the desktop (`start-wayland.sh`, put in the job's tar beside `run.sh`) and vkcube in it, with the
environment its terminal has. Simulator results are no guide to a device here: try the device before changing a default.

## The 5-second fence waits: venus' fence feedback (2026-12-20)

`vkfence.sh` on the A10X (a10x-vkfence2), vkloop for 60 s in each of Mesa's modes:

| VN_PERF | passes a second | seconds with a 5 s timeout |
|---|---|---|
| (none: fence feedback on) | 116 | 8 of 23 |
| no_fence_feedback | 379 | 0 of 56 |
| no_fence_feedback,no_semaphore_feedback | 386 | 0 of 59 |

With feedback, Mesa learns that a fence has signalled from a value the host GPU writes into shared memory
(a command appended to the submission); without it, it asks the host over the ring, and every ask also
notifies the ring. (An earlier run with feedback off hung; it was the first run of that job, with a fence wait in
vkloop's teardown that has no timeout, not seen again in three runs.)

**Found and fixed (2026-12-20, virglrenderer-venus-ring-idle.patch, emkey1/virglrenderer aok-venus-objc
c78e081c): no write is lost; the host's venus ring sleeps with the submit in it.** How it was found, each step a
run on the A10X:

- `vkdiag.sh` (vkloop's `VKDIAG=1`): after a 5 s timeout the fence stays unsignalled 3 s more on its own, and
  signals 0-5 ms after one call that goes to the host and back (16 of 16). The work had not been done.
- The ring thread, logged (temporary logging, not committed): asleep in its idle wait with 216 bytes
  of commands past `cur`, IDLE set, no notify pending; the proxy's and venus' counts of guest commands frozen for
  the whole stall. Nothing came from the guest.
- QEMU's control queue, logged: drained during each stall (avail = last popped, nothing queued) while the guest's
  other commands go on arriving. The guest never asked.
- Mesa 25.0.7's `libvulkan_virtio.so`, disassembled: `stlr` tail, `ldar` status, and with IDLE seen it notifies
  only if its last notify is more than 1 ms old, by the guest's clock. The ring's idle timeout, which the guest
  sets, is also 1 ms (logged: `idle_timeout 1000000`). The two windows are equal, so a guest clock a little behind
  the host's lets the ring go idle inside the guest's window; the guest skips the notify, the ring sleeps, and
  nothing notifies until the next call, which a guest polling feedback never makes.

The fix: the ring stays awake at least 4 ms whatever the guest asks, and while idle rechecks the tail after 1, 2,
4 ... 64 ms before it blocks for good. a10x-vkfence-ringfix, with the app's own engines:

| VN_PERF | passes a second | seconds with a 5 s timeout |
|---|---|---|
| (none: fence feedback on) | 292 | 0 of 59 |
| no_fence_feedback | 386 | 0 of 56 |
| no_fence_feedback,no_semaphore_feedback | 387 | 0 of 59 |

The recheck caught one wakeup in a 30 s run (a10x-missed): the 4 ms floor does nearly all of it. What is left
between 292 and 386 is feedback's own cost (an extra command buffer per submit), so VN_PERF=no_fence_feedback
is still the faster setting here, but no longer needed to avoid stalls. Two QEMU changes tried along the way and
not needed (a barrier after a translated `stlr`, Arm's store-release-then-load-acquire order; an `smp_mb()` after
the virtqueue pop publishes its avail event): both are sound and neither was this; kept as a diff, not committed.

