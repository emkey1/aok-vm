# The Power Mac's VGA driver, with the iPad's screen (2026-12-19)

Mac OS 9 and Mac OS X on a mac99 drive QEMU's VGA through `qemu_vga.ndrv`, a
native driver from QemuMacDrivers (GPL 2) that QEMU ships prebuilt in pc-bios.
That driver offers only fixed modes: its built-in list (640x480 to 1920x1200),
or the EDID's standard and established timings, all 4:3, 5:4 or 16:10. It
ignores the EDID's detailed timings, which is where QEMU puts its preferred mode
(`-device VGA,edid=on,xres=W,yres=H`). And if the firmware booted in a size it
doesn't list (`-g WxH`), it falls back to the first mode in its list. So
no iPad-shaped screen was possible.

**The change** (qemu_vga-aok.patch, against QEMU's pinned QemuMacDrivers
90c488d): the driver adds each detailed timing in the EDID and the size the
firmware booted in to its mode list. Mac OS X then starts in that size and lists
it in Displays. The app passes the iPad's screen in points, landscape, with the
width rounded down to a multiple of 8 (QEMU's VGA does that too): 1208x834 on
the 11-inch M4, 1112x834 on the 10.5-inch A10X (Configuration's
`classicMacScreenSize`).

**Building** (`build.sh`): with Retro68's PowerPC toolchain (GCC, built on m6:
`build-toolchain.bash --no-68k --no-carbon`). Retro68's free Multiversal
Interfaces lack four headers the driver includes. `compat/` stands in for them:
- Video.h is IOGraphics' `IOKit/ndrvsupport/IOMacOSVideo.h` (APSL), the same
  definitions.
- `aok-compat.h`, DriverGestalt.h and VideoServices.h hold the rest of the
  classic driver model.

The command codes (0-based: Initialize is 7) and the DriverGestalt selectors were
checked against the CodeWarrior build QEMU ships. Four source changes are only
for GCC:
- the two Pascal strings are written with their length bytes;
- the two NumVersion fields are single words, as Retro68 declares them;
- QemuVga.h loses an extern that clashes with a static;
- a bare `return;` returns 0.

The build has the same imports (20 functions from DriverServicesLib,
NameRegistryLib, PCILib and VideoServicesLib) and exports
(TheDriverDescription, DoDriverIO) as the shipped one. `build.sh` reproduces
`qemu_vga.ndrv` byte for byte. install-engines.sh puts it in the sysroot in place
of QEMU's.

**Checked on m6** (Leopard 10.5, the macOS build of the engine, `-L` a pc-bios
with the driver):
- the stock source built this way reaches the desktop at 800x600, as the shipped
  driver does;
- with the change and `-device VGA,edid=on,xres=1208,yres=834 -g 1208x834x32`,
  the desktop is 1208x834;
- the shipped driver with the same arguments: 800x600 (the boot size is not in
  its list).
- Tiger 10.4.11 with the change: the desktop is 1208x834;
- Mac OS 9.2 boots with the change and stays at 640x480, with and without `-g`:
  it sets the size saved in its Monitors control panel. (With 2 GB it stops in
  OpenBIOS, "-claim- for work area failed", whatever the driver; 512 MB boots.)
