# The 2D display's frame rate (2026-12-18)

How many different pictures a second a guest's 2D display reaches the screen
with, measured end to end in AOK VM. QEMU's console timer (`gui_update`,
`GUI_REFRESH_INTERVAL_DEFAULT` = 30 ms) is the only thing that runs the spice
display's refresh (`display_refresh`, then `qemu_spice_create_update`'s
dirty-block diff). So a 2D surface (virtio-vga, virtio-ramfb, VGA, ramfb,
cirrus) reaches the spice client at most 33 times a second. A GL scanout is not
held to it: `qemu_spice_gl_update` sends each one as it comes.

## Method

`gfx2d.sh LABEL [ENV]` runs on MBP5, in an iPad Pro 11-inch (M4) simulator
("AOK gfx") with build 17's simulator app copied to `~/aok-vm-bench/gfx`:

- The machine is "AOK RISC-V Display" (virtio-ramfb, the console on the
  display) with `script=vda` and a raw disk holding `run.sh`. Under the bench
  image's /init, that job prints a two-digit counter (i mod 97) to the console
  as fast as the guest can, for 45 s.
- `simctl io recordVideo` records 20 s of the simulator's screen while the job
  runs.
- `frames.swift` (built with `swiftc -O`; MBP5 has no ffmpeg) decodes the
  movie and counts the frames in which the counter's pixels changed (region
  `0,660,32,760`, the digits without the cursor).
- The app's CPU time (`ps`) is read over the 20 s recorded, and over 20 s of
  the idle console afterwards (a blinking cursor).

Two characters lie in one of the diff's 32-pixel blocks, so one refresh is one
spice draw. A wide line is not: four 9-digit counters became about 13 draws a
refresh. CocoaSpice can show those across two of the screen's frames, so
counting every changed frame overstates the rate (49/s measured where the
counter changed 35 times a second). `dump.swift` writes consecutive frames'
crops as PNGs, to read the counter by eye.

The engine for the A/B is c2bfa4c017 (build 17's) plus the refresh change,
riscv64 only: `gfx-build.sh` (build-engines.sh with its own source, build and
output directories) and `gfx-install.sh` (UTM's fixup.sh against a scratch
sysroot that links to the real one, so the shared sysroot is not touched).
`QEMU_SPICE_REFRESH_MS=30` in the app's environment gives the old timing with
the same binary.

## Results (MBP5, load 15-40 from other work)

Different pictures a second, the counter's pixels only; the same engine with
`QEMU_SPICE_REFRESH_MS=30` (the old timing) against without:

| Run | 30 ms | 16 ms adaptive |
|---|---|---|
| A/B round 1 (busy = an update queued) | 35.3/s, median gap 33.3 ms | 59.7/s, 16.7 ms |
| A/B round 2 | 34.9/s, 33.3 ms | 59.4/s, 16.7 ms |
| final build (05a3c7bbe0) | 35.3/s, 33.3 ms | 59.4/s, 16.7 ms |
| build 17's own engine | 35.4/s, 33.3 ms (`base2`) | |

That is the screen's whole 60 Hz. The app's CPU over 20 s of idle console was
3.8, 3.6 and 3.6% of a core at 30 ms, and 4.2, 3.55 and 4.35% adaptive: within
their spread. With the counter running it was 121-135% either way (the guest's
loop and the recorder dominate). The blinking cursor wakes the fast rate for
128 ms a blink.

Input to photon: the refresh's wait after a change averaged 15 ms (up to 30 ms)
and now averages 8 ms (up to 16 ms) while the screen changes. After an idle
spell, the first change still waits up to 30 ms. That is worked out from the
timer, not measured.

Not tried: a device. The A10X was running build 17 for another session's
testing (its Leopard machine had changed at 18:12) and was left alone.

## On the M4 iPad (2026-12-18, engines built on m6)

The device engines are c2bfa4c017 plus 05a3c7bbe0, all five, built on m6
(`gfx-build.sh ios-tci` with `--python=/opt/homebrew/bin/python3.12`; m6 got
UTM's device sysroot and scripts from MBP5). `wrap-dev.sh` wraps them as
frameworks. Build 17's signed app had its five engine frameworks replaced
(stripped `-S -x`) and was signed again with the same identity and entitlements,
so the test app is build 17 with only this change. It is installed on the M4
in place of build 16; the machines and data stay.

The screen could not be recorded: the M4 never appeared as a CoreMediaIO
capture device over USB (`ipadrec.swift`; the A10X and the iPhones did). So
the device numbers are QEMU's side: the machine has `-trace
qemu_spice_display_refresh -msg timestamp=on`, and `refresh-stats.py` reads the
refreshes from its debug.log (`m4trace.sh`). The trace's notify field is not a
count of pictures sent (a refresh with an empty queue always notifies), so the
figure is refreshes a second. The simulator showed that each refresh with a
change reaches the screen.

| Run | 30 ms: counter / idle console | 16 ms adaptive: counter / idle console |
|---|---|---|
| 1 | 33.2/s (gap 30.0 ms) / 32.1/s | 62.1/s (16.0 ms) / 49.5/s |
| 2 | 33.3/s (30.0 ms) / 32.1/s | 62.1/s (16.0 ms) / 49.6/s |

The idle console's blinking cursor keeps the fast rate most of the time: a
blink is a change, and each one holds 16 ms for the next 128 ms.

## Two changes in a row (engine 8dca576c00)

The refresh now goes to 16 ms only once two refreshes in a row find a change,
so a lone change (a cursor's blink) leaves it at 30 ms. The same tests, with
`gfx2d.sh` now also reading QEMU's refresh trace in the simulator:

| | changing screen | idle console (blinking cursor) |
|---|---|---|
| M4, 05a3c7bbe0 | 62.1 refreshes/s | 49.5, 49.6/s |
| M4, 8dca576c00 | 62.1, 62.1/s | 32.1, 32.2/s |
| M4, old timing | 33.3/s | 32.1/s |
| simulator, 8dca576c00 | 60.0, 59.8 pictures/s on screen (61.9 refreshes/s) | 31.6, 31.5 refreshes/s; CPU 4.3, 4.15% |
| simulator, old timing | 35.1, 34.8 pictures/s (33.2 refreshes/s) | 31.5, 31.5/s; CPU 4.2, 3.95% |

The M4's engines came from m6 again; `assemble.sh` makes the test app.

## Whole-screen pictures (engine 915060cee7, 520b5f5fd9)

`runfull.sh` (`JOB=runfull.sh bash gfx2d.sh LABEL`) writes whole 1280x800 frames to the guest's `/dev/fb0`:
every pixel changes, the 2D path's worst case. As fast as it can (729 frames a second in the guest), two
colours in turn, it showed only 33 pictures a second, but that was the test: a 16 ms refresh then finds
the colour it last sent about half the time, and rightly sends nothing. With `RATE=120` (120 frames a
second in 8 colours, each pair 255 apart in some channel; `frames.swift` now compares per channel), each
refresh sees a new picture, and the 2D path keeps up: 57-60 pictures a second on screen. `TRACE="event
..."` adds QEMU trace events, counted by `event-stats.py`; `PROFILE=1` samples the app, and
`thread-busy.py` gives each thread's running share from that sample.

What it cost, and two changes (iPad simulator on m6; three or two rounds each):

- **The spice socket's send buffer (915060cee7).** On Darwin a unix stream socket's sender buffer limits
  each write; at the default 8 KB, spice-server sent a whole picture in ~500 writes, each waking its own
  and the client's poll loops (`sockbw.c`: 8 KB, 531 pictures a second between two threads; 4 MB,
  8100). QEMU now makes the listening socket itself with an 8 MB send buffer (accepted sockets inherit
  it) and hands it to spice-server. The app's CPU 66, 63, 61% of a core against 122, 110, 112%; the SPICE
  worker 5.5% against 13-14%; pictures 57.7, 57.3, 57.8/s against 59.8, 59.8, 59.7.
- **Neighbouring changed columns as one update (520b5f5fd9).** The diff finds changes in 32-px columns
  and sent each as its own draw (40 for a whole screen, which the client could show across two frames).
  Now 57 updates a second against 2240; the client's SPICE loop 8.5, 6.8% against 9.0, 9.6%; pictures
  55.3, 57.5/s (gap p90 25, 20 ms) against 59.4, 53.3 (p90 20, 30).

On the M4 (both changes, five device engines from m6 in build 17, `m4trace.sh`): the display connects
through QEMU's socket, and 62.1, 62.2 refreshes a second while the counter runs, 32.1 idle, as before.

Where the rest goes (profile at 120 frames a second): the guest's own copying (the vCPU thread 25-30%
of a core, TCG), QEMU's TRANSFER_TO_HOST_2D copy into the pixman surface (`iov_to_buf`), the diff's two
pixman copies (surface to mirror, mirror to bitmap), the socket, and CocoaSpice's copy into its canvas.

## A shared IOSurface in place of bitmaps (engine f74f83a3aa)

A 2D display on a unix socket is now the client's GL scanout: an IOSurface of the display's size, named
to CocoaSpice by its ID, as a GL machine's is. At each refresh QEMU compares the dirty rows with the
IOSurface 32 pixels at a time, copies only what changed, once, and sends a draw of that rectangle. The
client copies it on the GPU and answers. Gone: the mirror and bitmap copies, the bitmap through the
socket, and the client's copy into its canvas. `AOK_SPICE_2D_SOCKET=1` keeps the bitmap path, for A/B.

Whole-screen pictures at 120 a second (`RATE=120 JOB=runfull.sh`), iPad simulator on m6, three rounds:

| | shared IOSurface | bitmaps (`AOK_SPICE_2D_SOCKET=1`) |
|---|---|---|
| QEMU main loop | 6.1, 8.7, 7.1% of a core | 11.2, 11.6, 12.1% |
| SPICE worker | under 1% | 5.0, 5.6, 5.7% |
| client's SPICE loop | under 1% | 7.5, 8.3, 8.2% |
| refreshes | 60.0, 60.0, 60.0/s | 53.5, 57.8, 58.0/s |
| pictures on screen | 59.7, 57.8, 59.9/s | 57.7, 57.5, 57.7/s |
| app CPU (noisy: the vCPU thread varies) | 49, 60, 55% | 57, 62, 64% |

The counter test gave 58.4 pictures a second. KolibriOS (x86, VGA) and Alpine (ARM64) draw as before
(`vmshot.sh`), and so does KolibriOS with the conversion branch forced, which a surface in a format
other than 32-bit takes. On the M4 (device engines from m6 in build 17, `m4trace.sh`): the counter draws,
62.2 and 62.1 refreshes a second, as with bitmaps (62.1). In this path the trace's notify field counts
dirty marks, not pictures.

## A PowerPC Mac's screen, and partial-width transfers (engine 48138840b5, 780a64a23e)

std VGA on a big-endian guest shares its VRAM with the console as `b8g8r8x8`, and the IOSurface path
gave every format but `x8r8g8b8` to pixman, which composited the whole dirty rectangle each refresh with
no fast path for that conversion. 48138840b5 swaps it 32 pixels at a time and writes only the blocks that
changed. `ppcvga.sh` (`ENGINES="riscv64 ppc" gfx-install.sh` first): a diskless mac99 with std VGA at
1024x768x32 whose OpenBIOS, from nvramrc and `boot-command` (no quotes: UTM's argument splitting breaks
them), fills the screen with a new grey in a loop; `BOXES=1` draws a red, a green and a blue box instead,
which came out in their colours, with OpenBIOS's text. iPad simulator on m6, 10 s samples of ~7000:

| | swapped (48138840b5) | pixman (f74f83a3aa) |
|---|---|---|
| samples in display_refresh | 1, 1, 1 | 2767, 3466 (39%, 48% of a core) |
| refreshes | 60.5, 60.3, 55.0/s | 28.4, 31.9/s |
| app CPU (the guest's CPU thread is ~100% of it) | 98, 97, 89% | 127, 142% |

Mac OS X and Mac OS 9 in millions of colours draw this way; thousands of colours (15-bit big-endian)
has no pixman format, so std VGA converts it into a 32-bit surface itself and the fast path takes that.

780a64a23e: a virtio-gpu TRANSFER_TO_HOST_2D narrower than its resource copied row by row with
`iov_to_buf()`, which searched the backing's pieces from the first for each row. A model of the loop on
the Mac (a 1280x1024 resource, a 640x1024 transfer): 0.65 ms with 4 KB pieces against 0.10 ms when the
place carries from row to row; 0.18 against 0.08 with 16 KB pieces. A full-width transfer was one call
already. The counter test: 59.5 changes a second, as before.
