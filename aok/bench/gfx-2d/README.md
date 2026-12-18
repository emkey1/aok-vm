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
