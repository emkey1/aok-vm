# release-check: a build in the simulator before it goes to an iPad

- `simboot.sh UDID MACHINE.utm [SECONDS] [HOST:GUEST]`: one machine started in the app, pictured four times; says
  whether the app still runs and lists crash reports. Two or three simulators at a time on MBP5; not on the laptop,
  where two simulators starting took the load to 500 (2026-12-31).
- `ptrvid.sh` and `spot.swift`: what a trackpad's pointer looks like over a machine's screen, from a film. XCUITest's own
  `hover()` shows a pointer for five frames, still fading in, and its screenshots leave the pointer out, so
  `testPointer` uses XCTest's private mouse events and the simulator is filmed.

Build 18, 2026-12-31 (iPadOS 26.5 simulator): in a text console and in ReactOS the pointer is a 6-point dot, within half a
point of where it was sent, on the tip of ReactOS's own arrow; outside the machine's picture it is iPadOS's arrow.
A guest is given the tablet whether it has a driver for it or not: the app asks QEMU for it by name (`requestInputTablet`),
so a guest without one gets nothing from an unlocked pointer. None that we ship is like that.
