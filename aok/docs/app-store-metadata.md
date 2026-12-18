# AOK VM: App Store listing (draft for version 1.0, build 17)

Text to paste into App Store Connect (app id 6822839980, bundle `app.ish.aok.vm`,
version 1.0, en-US). Nothing here has been sent. On 2026-12-18 the listing had
no subtitle, description, keywords, promotional text, URLs, category, age
rating, review details, screenshots or build attached (read through the API,
GET only). Builds 12 to 16 are VALID there; 17 is not uploaded yet.

Facts are from `aok/RELEASE-NOTES.md` and `aok/README.md`. Kept out on
purpose: 68k Macs (gone since build 16), ReactOS as built in (a download since
build 16), any claim that the app itself "runs Linux", and jailbreaks.
Lengths are checked against App Store Connect's limits (in brackets).

## Name (30)

    AOK VM

App Store Connect has the app's name as **AOK-VM** (with a hyphen) today. The
product is called AOK VM everywhere else (home screen, notes): change the name
field to `AOK VM` if Apple accepts it, otherwise keep `AOK-VM`.

## Subtitle (30)

    Virtual machines, no JIT

24 characters. Alternatives: `Virtual PCs, Macs and more` (26),
`Run virtual machines on iPad` (28).

## Promotional text (170)

    Ready-made virtual machines a tap away: Alpine and Devuan, KolibriOS, ReactOS, FreeDOS and Tiny Core. Build 17 makes every gadget engine faster again.

Can be changed at any time without a new build.

## Keywords (100)

    virtual machine,vm,emulator,qemu,x86,arm64,risc-v,powerpc,retro,dos,alpine,devuan,kolibrios,reactos

No spaces after commas (they count). Left out: other apps' names (UTM, iSH)
and Apple's (Mac OS), which review tends to reject in keywords; the app name
and category are indexed anyway.

## Description (4000)

    AOK VM runs virtual machines on your iPad or iPhone: whole computers, with their own processor, memory, disks, screen and network, inside one app.

    It is built on QEMU and on UTM SE, the edition of UTM that needs no JIT, with one big difference: the AOK gadget engine. Instead of interpreting each guest instruction one step at a time, the gadget engine translates a machine's code into chains of small precompiled routines. On the same programs it needs 1.6 to 3.6 times fewer processor cycles than the interpreter UTM SE ships, for ARM64, RISC-V, x86-64 and 32-bit x86 machines, and PowerPC machines run on it too.

    READY-MADE MACHINES
    • Alpine Linux for ARM64 and KolibriOS come with the app and are in the list on the first start.
    • Under + and Get a Ready-Made Machine: Alpine and Devuan for x86-64, x86 and RISC-V, Devuan for ARM64, ReactOS, KolibriOS with its CD of extras (games, emulators, compilers, a web browser), FreeDOS 1.4 and Tiny Core Linux. Each is a small download, checked before it is added.
    • Every one is free, open-source software, and their sources are published.

    BRING YOUR OWN
    • Make a machine from an ISO or a disk image: PCs (x86-64 and 32-bit), which install Windows 10 from your own install media, ARM64 and RISC-V boards, and Power Macs (G3 and G4), which start Mac OS 9 and Mac OS X 10.4 from yours, on one processor or two.
    • Choose memory, processor cores, disks, display, sound, USB and network for each machine.

    MADE FOR A TABLET
    • Each machine's screen in its own window, with touch, keyboard, mouse and trackpad input, or a terminal for console machines.
    • Suspend a machine and pick up where you left off, also when the app goes to the background.
    • Forward ports from your device's network or USB cable to a machine.
    • Share a folder with iSH-AOK: a machine can see iSH-AOK's /AOK/persist.

    FAST WHERE IT COUNTS
    • x86 machines use several cores at once, with AVX-512 and floating point that gives an x86 processor's answers bit for bit.
    • PowerPC machines do floating point and AltiVec on the device's own hardware.
    • New in build 17: ARM64 and RISC-V machines take about 3 to 7% less time, PowerPC Linux about 2.5% less, and Windows 10 setup no longer stops with a blue screen.

    PRIVATE
    No accounts, no analytics, no ads, no tracking. Machines and their files stay on your device. The app goes to the network only for the machine list and the machines you choose to download, and a machine's own traffic is its own.

    AOK VM is a fork of UTM, made by the iSH-AOK project, and is open source. Please report its problems to AOK VM, not to UTM's developers: https://github.com/emkey1/aok-vm/issues

    A virtual machine does in software what a real processor does in hardware, so speed depends on the device. Operating systems that are not free software need your own licence and install media.

## What's New (4000)

Not shown for a first version. For 1.1 and later: the "New in build" section
of `aok/RELEASE-NOTES.md`.

## URLs and copyright

| Field | Value |
|---|---|
| Support URL (required) | https://github.com/emkey1/aok-vm/issues |
| Marketing URL (optional) | https://github.com/emkey1/aok-vm |
| Privacy Policy URL (required) | https://github.com/emkey1/aok-vm/blob/aok-vm/aok/PRIVACY.md |
| Copyright | 2026 iSH-AOK project |

The repository is public, so both pages open without an account.

## Category

- **Primary: Developer Tools.** Where UTM SE and other virtual-machine apps are.
- **Secondary: Utilities.**

## App Privacy ("nutrition label")

**Data Not Collected.** From `aok/PRIVACY.md`: no accounts, analytics,
advertising or tracking, no third-party SDKs; crash reports come only through
Apple's own opt-in sharing, which Apple does not count as the app collecting.

## Age rating

Answer every content question **None** / **No**, except:

- **Unrestricted Web Access: Yes.** A machine has the network, and ready-made
  machines include web browsers (KolibriOS with Extras' NetSurf, the programs
  ReactOS's Get Programs installs, anything a user installs in a Linux
  machine). This alone sets the highest age rating; Apple expects it for an
  app that can open any site.
- Violence: none in the app itself. KolibriOS with Extras has the shareware
  episodes of Doom and Quake, but only as a download inside a machine, which
  the web-access answer covers. Answer "Infrequent / Mild" only if review asks.
- Messaging and chat, user content shared with others, gambling, location
  sharing, contests, loot boxes, advertising, parental controls, age
  assurance: No. Made for Kids: No.

## App Review information

- **Sign-in required: No.**
- **Contact:** the account holder's name, phone and email (fill in by hand).
- **Notes** (4000):

        AOK VM is a virtual machine app: a fork of UTM SE (the edition of UTM on the App Store that runs without a JIT), built on QEMU, with a faster translation engine of our own (the "AOK gadget engine"). It uses no JIT, no dynamic code signing and no private API: guest code is translated into chains of precompiled routines that are part of the signed binary, run by a threaded interpreter, as in UTM SE. Nothing it downloads runs as native code on the device; every program runs inside an emulated computer.

        To try it:
        1. Launch the app. Two machines are already in the list: Alpine Linux (an ARM64 console machine) and KolibriOS (a small graphical PC operating system).
        2. Select KolibriOS and tap the play button: its desktop appears in a few seconds. Tap and drag work as a mouse.
        3. Start the Alpine machine the same way: it boots to a login prompt in a terminal window.
        4. Tap + and Get a Ready-Made Machine for the downloadable machines (free, open-source operating systems hosted on GitHub, each checked against a SHA-256 before it is added). ReactOS (159 MB) shows a Windows-compatible desktop.

        No account is needed and the app collects no data. The ready-made machines are free software; their sources: https://github.com/emkey1/ish-AOK-rootfs/releases/tag/aok-vm-machines-1 . The app's source: https://github.com/emkey1/aok-vm

  Before sending: check the machine names in step 1 against what the list
  shows in build 17, and add the Alpine login if one is needed.

## Export compliance

Info.plist sets `ITSAppUsesNonExemptEncryption` to false (standard
encryption only), so App Store Connect does not ask per build.

## Screenshots

Candidates in `aok/docs/app-store-screenshots/`, taken 2026-12-18 in the
simulator from build 17 (iPad Pro 13-inch (M5), iPhone 17 Pro Max), PNG
with the alpha channel removed (App Store Connect refuses alpha). App Store
Connect scales them down for the smaller sizes. Up to 10 per size; the first
three are what most people see.

| `ipad-13in/` (2064x2752) | `iphone-6.9in/` |
|---|---|
| 01-machines: the list, Alpine's details | 01-machines: the list (1320x2868, portrait) |
| 02-kolibrios: KolibriOS's desktop | 02-kolibrios (2868x1320, landscape, as are the rest) |
| 03-mac-os-9: Mac OS 9.2.2's CD at the Finder | 03-mac-os-9 |
| 04-mac-os-x-tiger: Mac OS X 10.4's desktop | 04-mac-os-x-tiger |
| 05-reactos: ReactOS's desktop | 05-reactos |
| 06-alpine-console: Alpine ARM64 at its prompt | 06-alpine-console |
| 07-riscv-console: the RISC-V test machine's workloads | |

Check before using:

- **Apple's and Microsoft's marks.** The list shows UTM's Apple logo beside
  the Mac machines and its Windows logo beside ReactOS, and 03/04 show Mac
  OS itself. Review has questioned Apple's trademarks in screenshots of
  other apps; if that is a worry, lead with 01 (cropped to below ReactOS's
  row, or with ReactOS moved down), 02, 05 and 06, and put the Macs last.
- **04 (Tiger)** shows the disk's home folder name in the Finder's sidebar.
- The Mac machines run from install media the user supplies (the CD and a
  test disk here); the listing says so.
- The machine screens are as the app shows them, with its floating toolbar.
  A caption or a framed background (made outside the app) would read better
  but is not required.
