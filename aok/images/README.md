# AOK VM's base machines

The machines AOK VM ships and offers are iSH-AOK's own root file systems, as
machines of their own: Alpine 3.24.2 and Devuan 6, for aarch64, x86_64, x86
(i386) and riscv64, the same OS and architecture combinations iSH-AOK has.
Small on purpose: what else someone wants (a desktop, games, the "ultimate"
tool set) is the scripts in `/AOK/tools` (`aok/machine`), run in the machine.

| Machine | Bundle | Zipped |
|---|---|---|
| Alpine 3.24.2 (aarch64) | 27 MB | 26 MB |
| Alpine 3.24.2 (x86_64) | 50 MB | 48 MB |
| Alpine 3.24.2 (x86) | 32 MB | 30 MB |
| Alpine 3.24.2 (riscv64) | 41 MB | 26 MB |
| Devuan 6 (aarch64) | 95 MB | 97 MB |
| Devuan 6 (x86_64) | 105 MB | 113 MB |
| Devuan 6 (x86) | 88 MB | 99 MB |
| Devuan 6 (riscv64) | 95 MB | 80 MB |

The Alpine machine for aarch64, the one the app carries, is smaller since build
16 (27 MB zipped, from 43): BusyBox and apk with BusyBox's own init
(`alpine/boot`; OpenRC is used once it is installed), and only the drivers a
machine of AOK VM's can use (`keep-modules.py`, 429 of 885). Its desktop
(`/AOK/tools/setup-wayland.sh`, then `desktop`) needs no OpenRC: `desktop` starts
udevd and seatd itself. Checked 2026-12-04 on engine c8a3a536bb (a Mac build, the
app's devices): installed in 4 minutes, labwc with the keyboard working, and again
after a reboot. The others were
built before that and change when they are next built.

```bash
bash aok/images/build.sh
```

on MBP5 makes all eight (or those named, e.g. `devuan-aarch64`) in
`~/aok-vm-bench/images/machines` as `NAME.utm`, and their zips in
`~/aok-vm-bench/images/zips` (`alpine-3.24.2-ARCH.zip`, `devuan-6-ARCH.zip`),
in about ten minutes. Its header says what it needs.

## In the app

`index.py ZIPDIR` writes `machines.json` (name, line, zip, size, SHA-256 of
each), which the app carries with the zips of two machines: Alpine for
aarch64 and KolibriOS (1.3 MB, since build 12; Devuan for aarch64 too until
build 6, which made it a download to save 94 MB, and ReactOS until build 16,
159 MB). The Xcode
build's "Copy AOK VM machines" phase copies them from `aok/images/bundled/`
(not in git: copy them there from `build.sh`'s `zips/`, aok/reactos's and
the hosted list's, as `alpine-3.24.2-aarch64.zip` and `kolibrios-0.7.7.0-8930.zip`). On its first start the app adds those to the
list (`Platform/Shared/AOKMachines.swift`, each once: one its user removes
stays removed; one an update brings is added on the first start after it).
"+" -> "Get a Ready-Made Machine..." lists all thirteen; the eleven it does
not carry are downloaded from the list's `baseURL`,
checked against their SHA-256, and a newer list is fetched from `indexURL`.

Since build 18 both addresses are in this repository: the zips are assets of
its release `aok-vm-machines-1` (never mark that one Latest: the app's
install link follows Latest), and the list apps fetch is `aok/machines.json`.
That file is live as soon as it is pushed, so upload the zips first, then
copy `aok/images/machines.json` over it. Builds 4 to 17 read
emkey1/ish-AOK-rootfs instead, its `aok-vm/machines.json` and its release of
the same name. Keep both there while those builds are in use, and give them
any change that they should see too.

A machine added from the list gets no more memory than the device has room
for, and no more CPUs than leave one core to the app
(`UTMDownloadVMTask.fitToDevice`: UTM's own memory estimate, under 90% of
what iOS gives the app, 512 MB on a 2 GB device; one CPU on a dual-core one).

"KolibriOS with Extras" (since 2026-10-30) is the KolibriOS machine with a
CD in its empty CD drive: the `kolibrios` folder of KolibriOS's own CD for
the same revision, without Wolfenstein 3D, whose game data there is the full
game, still sold. KolibriOS mounts that folder from any disk at start, as
`/kolibrios`, where App+ and its menus find the programs; the CD does not
boot, so the machine still starts from its floppy.
`kolibrios-extras.sh aok/images/bundled/kolibrios-0.7.7.0-8930.zip OUTDIR`
makes its zip on a Mac in a few seconds once it has KolibriOS's CD (44 MB,
fetched and checked against the SHA-256 it pins).

**Tiny Core Linux 17.1** (Mighty-Moth-Boy's suggestion, issue 1) is made from
Tiny Core's official CorePlus ISO, not from their machine, which was an
ISA-only PC whose NE2000 card Linux cannot find by itself. It is a `pc` with
an RTL8139, booted straight into the ISO's kernel (no 60-second boot menu),
with the desktop's extensions in a `tce` folder on its disk, where Apps also
installs, and without the ISO's wireless firmware.
`tinycore.sh OUTDIR` makes its zip on a Mac (Homebrew's `qemu-img` and
`e2fsprogs`), fetching the ISO (290 MB) and checking its MD5.

## Sources

GPLv2 asks that the corresponding source be offered from the same place as the
binaries, so the release that hosts the zips holds their sources too, listed in
its `SOURCES.md` (`sources/SOURCES.md` here).

```bash
python3 -I aok/images/sources/collect.py
```

on MBP5 reads the package databases of the root archives and of a machine's disk,
fetches the source of exactly those versions into `~/aok-vm-bench/images-sources`,
checks it where the distribution gives a checksum, and packs one tar per asset. It
runs nothing it fetches. `git archive HEAD aok/images aok/machine aok/reactos` is
the last asset. A machine, kernel or package version that changes means collecting
and uploading again, before or with its zip.

## A machine

- **The root disk** is the archive iSH-AOK ships for that OS and
  architecture, unchanged, plus the kernel's modules, `/AOK/tools` (the
  scripts `aok-update` brings), `aok-update`, `/AOK/persist`, and a few
  files that let it start by itself (`job.sh`): `/etc/fstab` (the root, and
  `/AOK/persist` when the machine is given it), the host name, root logged in
  on the serial terminal too, and for Alpine OpenRC, which iSH-AOK's Alpine
  root does not have (iSH-AOK starts no services) and an Alpine machine is
  expected to: Alpine's own `openrc` package and `inittab`, root logged in by
  `alpine/autologin`, the runlevels a booted Alpine has less the hardware
  ones, and `networking` taking eth0 by DHCP.
  An 8 GB qcow2 that grows as it fills.
- **The kernel** is Alpine's (linux-virt; linux-lts on riscv64), for both
  distributions, booted directly by UTM.
- **The initramfs** (`init`) loads the disk's drivers, mounts the root,
  loads every other driver the machine's devices want from the root's own
  modules (until the devices stop changing: the USB keyboard comes a moment
  after its controller), and evdev, and takes an address by DHCP. The
  modules on the disk are uncompressed with their indexes made again, because
  Devuan's kmod cannot load Alpine's gzipped ones. Devuan's root has neither
  `modprobe` nor a DHCP client, so this is where both happen, for either
  distribution. What it did is in `/var/log/aok-init.log`.
- **The machine** (`machine.py`): two CPUs, 1 GB, a display with a USB
  keyboard and tablet, a serial terminal, a VirtIO network card, disk and
  random number source, and Sharing's "Share /AOK/persist" on.

## Checked (2026-10-14)

All eight under Homebrew's QEMU on MBP5 (aarch64 on HVF, the rest emulated):
root logged in on the serial port, the address taken, `apk add` or
`apt-get install` from the network, `/AOK/persist` mounted with the host's
files, a clean power-off. Alpine aarch64 also in the simulator on the AOK
engine, through the app.

Worth knowing: unpacking anything with a `lib/` into Devuan's root needs
`--keep-directory-symlink`, or GNU tar replaces its `/lib -> usr/lib` link
with a directory and every program loses its dynamic loader
(`switch_root: can't execute '/sbin/init'`).
