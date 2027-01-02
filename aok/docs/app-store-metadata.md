# AOK VM: App Store listing (version 1.0, build 18)

Text to paste into App Store Connect (app id 6822839980, bundle `app.ish.aok.vm`,
version 1.0, en-US). On 2027-01-02 the listing was still empty and build 16 the
newest there (17 was never uploaded). This file is the source of what is sent.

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

    Ready-made virtual machines a tap away: Alpine and Devuan, KolibriOS, ReactOS, FreeDOS and Tiny Core. Power Macs run on up to four processors, and wake from sleep.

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
    • Make a machine from an ISO or a disk image: PCs (x86-64 and 32-bit), which install Windows 10 from your own install media, ARM64 and RISC-V boards, and Power Macs (G3 and G4) with up to four processors.
    • Choose memory, processor cores, disks, display, sound, USB and network for each machine.

    MADE FOR A TABLET
    • Each machine's screen in its own window, with touch, keyboard, mouse and trackpad input, or a terminal for console machines.
    • Suspend a machine and pick up where you left off, also when the app goes to the background.
    • Forward ports from your device's network or USB cable to a machine.
    • Share a folder with AOK-Workstation: a machine can see its /AOK/persist.

    FAST WHERE IT COUNTS
    • x86 machines use several cores at once, with AVX-512 and floating point that gives an x86 processor's answers bit for bit.
    • PowerPC machines do floating point and AltiVec on the device's own hardware.
    • A machine's 2D screen is refreshed up to 60 times a second.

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
| Copyright | 2026 Mike Miller (as AOK-Workstation) |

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

        AOK VM is a virtual machine app: a fork of UTM SE (the edition of UTM on the App Store that runs without a JIT), built on QEMU, with a faster translation engine of our own (the "AOK gadget engine").

        UTM SE is already approved and available on the App Store. AOK VM works the same way: the same kind of interpreter, with no JIT. What we add is a faster engine, ready-made machines, and better support for PowerPC machines.

        It uses no JIT and no dynamic code signing: guest code is translated into chains of precompiled routines that are part of the signed binary, run by a threaded interpreter, as in UTM SE. Nothing it downloads runs as native code on the device; every program runs inside an emulated computer.

        To try it:
        1. Launch the app. Two machines are already in the list: Alpine Linux (an ARM64 console machine) and KolibriOS (a small graphical PC operating system).
        2. Select KolibriOS and tap the play button: its desktop appears in a few seconds. Tap and drag work as a mouse.
        3. Start the Alpine machine the same way: it boots to a shell, already logged in as root.
        4. Tap + and Get a Ready-Made Machine for the downloadable machines (free, open-source operating systems hosted on GitHub, each checked against a SHA-256 before it is added). ReactOS (159 MB) shows a Windows-compatible desktop.

        No account is needed and the app collects no data. The ready-made machines are free software; their sources: https://github.com/emkey1/aok-vm/releases/tag/aok-vm-machines-1 . The app's source: https://github.com/emkey1/aok-vm

## Export compliance

Info.plist sets `ITSAppUsesNonExemptEncryption` to false (standard
encryption only), so App Store Connect does not ask per build.

## Price and availability

Free; every country but France (as AOK-Workstation: no declaration to ANSSI) and
mainland China (the user, 2027-01-02: its two declarations on the App Compliance page
are unanswered, and a new app sold there cannot be submitted without them).
Released by hand after approval.

## Screenshots

In `aok/docs/app-store-screenshots/`, from the simulator (iPad Pro 13-inch (M5)
2064x2752, iPhone 17 Pro Max 1320x2868), PNG without an alpha channel, which App
Store Connect refuses. Sent, in this order: 01-machines (build 18, a new
install: Alpine and KolibriOS), 02-kolibrios, 05-reactos, 06-alpine-console.

Not sent: 03-mac-os-9 and 04-mac-os-x-tiger, which show Apple's system, and
07-riscv-console, a test machine. Review has questioned Apple's trademarks in
other apps' screenshots.
