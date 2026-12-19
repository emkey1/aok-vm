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
software reference). On screen glmark2-drm prints "Failed to set crtc: -22" for every frame and still scores;
not looked into.

## Fences waited 10 ms (engine ab5f9df6b9)

The guest gets virgl, OpenGL ES 3.0 (Mesa 25.0.7). With the engine before ab5f9df6b9, every off-screen scene ran
at 65-79 frames a second whatever it drew (13-15 ms a frame) with the guest mostly idle. The fence trace
(`TRACE="virtio_gpu_fence_ctrl virtio_gpu_fence_resp"`) showed why: a SUBMIT_3D's fence retired in 1.1-1.7 ms
while the guest kept submitting (each command's handling polls the renderer) and in 10.6-13 ms whenever the
guest stopped to wait. virglrenderer's sync thread, which reports fences as the GPU retires them, starts only
when it can make an eventfd (vrend_renderer_use_threaded_sync; create_eventfd is -1 without sys/eventfd.h),
even with VIRGL_RENDERER_ASYNC_FENCE_CB, which does not need one. On Darwin it never starts, so QEMU's 10 ms
fence_poll timer retired them. ab5f9df6b9 polls every 1 ms on hosts without eventfd.

| glmark2 (M4) | 10 ms poll | 1 ms poll (ab5f9df6b9) | 250 us poll (tried, not kept) |
|---|---|---|---|
| on screen, score | 282, 340 | 491 | 492 |
| off screen, score | 71, 73 | 221 | 197 |
| build / texture / shading / bump | 77 / 73 / 75 / 74 fps | 248 / 245 / 248 / 245 | 245 / 243 / 244 / 244 |
| effect2d / pulsar / jellyfish | 75 / 74 / 73 | 327 / 238 / 261 | 196 / 237 / 208 |
| refract / terrain | 69 / 65 | 106 / 80 | 91 / 80 |
| fence latency p50 / p90 | 1.64 / 11.29 ms | 2.49 / 3.89 ms | |

With the 1 ms poll a light frame is a steady 4.0-4.1 ms: its fence retires 2.65 ms after the submit, and the
guest takes ~1.2 ms to the next one. A 250 us poll did not shorten it, so the 2.65 ms is the host's: ANGLE
committing the work to Metal and reporting its fence done. Faster still needs the sync thread
(virglrenderer: an eventfd only when the async fence callback is not in use, or a pipe), which waits on the
fence itself instead of being polled, or a look at how ANGLE's Metal backend signals a fence; both are
dependency rebuilds. For scale, AOK-Workstation's zink on venus scores 1016-1299 on the M4 (its full default
suite, roadmap.md), against virgl's 491 here (this subset).
