# release-check: a build in the simulator before it goes to an iPad

- `simboot.sh UDID MACHINE.utm [SECONDS] [HOST:GUEST]`: one machine started in the app, pictured four times; says
  whether the app still runs and lists crash reports. Two or three simulators at a time on MBP5; not on the laptop,
  where two simulators starting took the load to 500 (2026-12-31).
- `simrestore.sh UDID MACHINE.utm [BOOT_S]`: boots, saves in the background, ends the app, starts it again; the picture
  6 s later must be the one from before. Build 18: Alpine ARM64 and x86-64, ReactOS, Tiger, Leopard and Mac OS 9.2.2 from
  a hard disk all came back (200, 260 and 100 s to boot the last three). With engine 57752c470b: Leopard and Mac OS 9.
- `simrefuse.sh UDID MACHINE.utm [BOOT_S]`: a saved state that QEMU refuses is kept, and the machine comes back from it
  once it fits again.
- `coldboots.py ENGINE PC-BIOS DISK N JOBS`: hundreds of cold Power Mac starts of a macOS build of the engine, counting
  those that stop at OpenBIOS's prompt. Before emkey1/qemu f543499ccd 16 of 3000, 24 at a time; since, none.
- `ptrvid.sh` and `spot.swift`: what a trackpad's pointer looks like over a machine's screen, from a film. XCUITest's own
  `hover()` shows a pointer for five frames, still fading in, and its screenshots leave the pointer out, so
  `testPointer` uses XCTest's private mouse events and the simulator is filmed.
- `fwd.sh UDID PORT LABEL` and `cli.c`: a server in a RISC-V guest behind a TCP forward, and six connections to it at
  once, five times, twice over.

**Several connections at once** (2026-12-31, the same app but for libslirp, simulator on macOS 27.2.1): with UTM's
libslirp (`listen(s, 1)`) 49 of 60 were reset, with ours none. On macOS 26.7.3 neither loses any, so a check there
proves nothing: use the M6.

Build 18, 2026-12-31 (iPadOS 26.5 simulator): in a text console and in ReactOS the pointer is a 6-point dot, within half a
point of where it was sent, on the tip of ReactOS's own arrow; outside the machine's picture it is iPadOS's arrow.
A guest is given the tablet whether it has a driver for it or not: the app asks QEMU for it by name (`requestInputTablet`),
so a guest without one gets nothing from an unlocked pointer. None that we ship is like that.

## Build 18 on the M4 iPad (2026-12-31, engine 57752c470b)

- Every engine's machine starts: RISC-V, ARM64, x86-64, 32-bit x86, PowerPC Linux, Mac OS 9.2.2, Leopard, ReactOS. The
  `bench/lws` guests give December's checksums (13 of 13 on ARM64 and on 32-bit x86); ARM64 is quicker than then in all
  13 tests, 32-bit x86 the same.
- Save and restore: Alpine ARM64, and Leopard with 4 CPUs and 2 GB (saved within 4 s; a program started before the save
  still ran after it).
- Leopard: 4 CPUs active. One busy program takes 13.1 s, two at once 13.1 s, four at once 17.3 and 18.3 s. brew runs
  without the CFGetHostUUID lines. A forward from 2222: six ssh connections at a time, none lost of 30 over the cable
  and of 18 over Tailscale.
- Left for someone at the iPad: the arrow on Leopard's virtio display, waking by a tap, the dot with a real trackpad,
  the Linux desktop's Applications menu.
