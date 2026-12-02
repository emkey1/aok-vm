# AOK VM 1.0 (release candidate 9)
## New in build 16
* **A smaller app**: the download is less than half the size it was.
  * ReactOS is no longer built in. Get it under + and Get a Ready-Made Machine (159 MB). A ReactOS machine you already have stays.
  * The Alpine machine is now just BusyBox and apk. `apk add openrc` adds a service manager. An Alpine machine you already have stays as it is.
* **Port forwards over a USB cable**: a connection from a computer on the iPad's or iPhone's cable (a 169.254 address) to a forwarded TCP port now reaches a Mac OS X machine. It used to hang.
* **68k Macs are gone**: the app no longer runs Quadra 800 machines. A 68k machine you already have stays in the list but does not start.
## New in build 15
* **PowerPC Macs faster again, Mac OS X most of all**: a suite of 17 programs under Mac OS X 10.4 (perl, python, ruby, php, sqlite, openssl, md5, gzip, bzip2, find, tar, and starting programs) runs 1.6 times as fast as in build 14 on an M4 iPad Pro, on a two-processor machine: starting a program takes half the time, md5 and sha1 of a file run 4 times as fast, tar 2.4 times, sqlite 1.3 times. Xbench's Memory, Quartz graphics and user-interface tests went up by about a third to a half on a Mac. What changed in the engine:
  * Mac OS X maps each physical page it clears or copies through a window it switches on and off, about 450,000 times in a few minutes; each switch threw away far more of the translation cache than it had to.
  * The memory map of each address space is kept when Mac OS X switches between them, and a single page's invalidation (`tlbie`) no longer throws the others away, on one processor or two.
  * More pairs of instructions run as one step, loads and stores among them, chosen by counting what Mac OS X runs most.
  * Each address space's map has room for more pages before they evict one another.
  * Returning from a system call or an interrupt no longer stops at the emulator's main loop, nor takes its global lock (which the two processors of a dual G4 were waiting on).
  * `lmw`, `stmw` and `dcbz` (saving and restoring registers, clearing memory) run in the engine's own steps instead of QEMU's helpers.
* **Mac OS 9** gains from most of this too, and starts on one processor or two (on two, only programs written for Mac OS 9's multiprocessing use the second).
## New in build 14
* **PowerPC Macs much faster**: on the gadget engine, floating point runs on the device's own FPU (single precision too), AltiVec's vector instructions run on its vector unit, and a Mac OS X kernel's switches between address spaces no longer throw away the memory map each time. Xbench 1.3 under Mac OS X 10.4, measured on a Mac with the old engine and the new one side by side: the CPU test from 12.5 to about 60 (Floating Point Basic 4 times, vecLib FFT 11 times), the Memory test from 30 to 130, Quartz graphics from 18 to 32. On an M4 iPad Pro the CPU test now reads 47 to 56.
* **Two-processor Power Macs**: a Power Mac G4 (mac99) machine can have two CPUs, as a dual G4 does. Set its CPU cores to 2 (the machine needs its PMU, as the ready-made settings have); Mac OS X 10.4 starts the second CPU and runs both at once, each on a core of the device. Xbench's thread test ran 1.5 to 1.7 times faster with two, on a Mac; on an iPad the gain depends on how many of its cores are free (an iPad with two cores in all gains little). A Power Mac machine left at the default number of cores keeps one.
* **Mac OS 9 starts, and sooner**: a Power Mac machine with USB support off waited for ever early in Mac OS 9's start; it keeps its USB controller now. Restart in Mac OS 9 ended on a black screen; it restarts. Mac OS 9.2.2's CD reaches the Finder in about 30 seconds on an A10X iPad Pro, where it took about 40.
* **A machine saved in the background no longer loses what it did afterwards**: with Autosave in Background on, the app saved the machine as it went to the background and let it run on; if iOS later ended the app, the next start restored that save, and the machine's disk with it, losing everything written since (an hour's work, in one case). The machine is now paused before it is saved and stays paused until the app comes back. With Run in Background on, when the machine is meant to keep running, it is not saved at all: if iOS ends the app, the machine starts again as after a power cut, with its disk as it last wrote it.
* **Machines are paused in the background**: unless Run in Background is on, a machine is now paused whenever the app goes to the background, saved or not, and resumes when the app comes back. A machine left running had its clock run on while iOS froze the app, and saw that time pass at once when the app came back; Mac OS X on two CPUs stopped with "System Failure: ... (Lock timeout)" because of it.
* **A crash when a machine stops just after it starts**: a machine that stopped within a few seconds of starting could crash the app as its screen was connecting (seen on iPhones and iPads with builds 11 to 13). Stopping the machine shut down the encryption library the screen's connection was using at that moment; it no longer does.
* **Fixes from UTM**: the app crashed at launch on iOS 15; selecting a machine whose settings could not be read crashed the app; one unreadable entry in the app's list of machines emptied the list.
* **The engine has tctiSH's newest fixes**: a float result that rounds up to the smallest normal number now raises underflow as it should, and freeing translated code flushes the instruction cache.
* **The Alpine machine's desktop after a reboot**: on the bundled Alpine machine, `desktop` worked only in the boot that `setup-wayland.sh` ran in. Run `aok-update` in the machine once to get the fix.
## New in build 13
* **Saved machines come back**: a machine suspended by the app (by hand, or when the app goes to the background) restores where it was, in cases where it did not before:
  * ARM64 and RISC-V machines could not be restored at all: the saved state was refused ("the snapshot's vCPUs don't fit this machine") and forgotten.
  * A restored machine's screen stayed black until the machine next drew something. The picture is there at once now.
  * A machine saved just before the app was ended could start afresh next time, with its saved state unused.
  * A save that took more than 10 seconds failed.
  * A restore, or resuming a paused machine, could hang for good.
  * A machine whose disk had been made smaller with Compress could not be suspended ("Invalid parameter 'zstd'").
* **Faster RISC-V and ARM64 machines**: the gadget engine joins common pairs of RISC-V instructions into one step, and on RISC-V and ARM64 a memory access no longer spends an instruction adding the page's address to it. RISC-V machines take a few percent fewer cycles (up to 5% in our benchmarks on an A10X iPad Pro), ARM64 machines up to 2% on an M4 iPad Pro.
* **QEMU 11.1.3**: the engine has QEMU 11.1.3's fixes, and also:
  * A USB disk could stop on its first read.
  * x86: ENTER and RETF with a size of 0x8000 or more gave the wrong result, and FCOMI and FUCOMI now leave the x87's C1 flag alone, as real processors do.
  * PowerPC Macs: the Screamer sound chip's input channel no longer reports itself as running when it is stopped.
  * The threaded interpreter, which runs what the gadget engine hands over, takes 6 to 11% fewer cycles (tctiSH's change).
* Already in the list without an update: **Tiny Core Linux 17.1** under + and Get a Ready-Made Machine (52.9 MB), and the ready-made x86-64 machines' CPU is "max", with AVX-512.
## New in build 12
* **KolibriOS comes with the app**: Mighty-Moth-Boy's KolibriOS machine (1.3 MB: a desktop, a web browser, an editor and games, written in assembly) is added to the list on the first start, beside Alpine and ReactOS. FreeDOS 1.4, also theirs, is under + and Get a Ready-Made Machine.
* **KolibriOS with Extras**: under + and Get a Ready-Made Machine (50 MB), KolibriOS with its CD of extras: Doom and Quake (their shareware episodes), Tyrian, DOSBox, ScummVM, emulators for the NES, SNES, Game Boy, Mega Drive and ZX Spectrum, Free Pascal, Tiny C, Lua, the NetSurf web browser, a PDF reader, a video player and more. App+, on its desktop, starts many of them.
* **Get Programs in ReactOS**: an icon on ReactOS's desktop downloads 18 free, open-source programs from their makers' own sites (7-Zip, Notepad++, SumatraPDF, AbiWord, Media Player Classic, PuTTY, WinSCP, the Mypal web browser, Tux Paint, LZDoom with Freedoom, OpenTTD, DOSBox, Python, Explorer++, The Powder Toy, the Tiny C Compiler, and Mesa's OpenGL 3.0, which also makes Direct3D work), checks each one, and installs them all with no questions. It needs the network once. A ReactOS machine added before build 12 does not have it; remove it and add it again from + and Get a Ready-Made Machine to get it (what was on the old one is lost).
* **ReactOS has sound and starts sooner**: it has a sound card now (AC97) and plays its startup sound. On an M4 iPad Pro it reaches its desktop in about 13 seconds from the app's launch, where build 11 took about 16: the engine no longer re-checks translated code on every write beside it in the same page, it reads the compressed disk faster, and ReactOS's USB hub driver waits for the hub to be ready instead of a fixed second (offered to ReactOS as reactos/reactos#9751).
* **x87 exceptions as Windows expects**: the x87's last-instruction and last-operand pointers, which Windows' floating-point exception handler reads, are kept as on real processors.
* **The engine has tctiSH's newest QEMU**: on a machine with several cores, a store into code that another core was translating at that moment could leave every core running the old code (Linux patching its own kernel showed it as an oops); code is now marked as code before it is translated, and invalidated again once such a store has landed. Running translated code looks up its next block faster, a jump straight to the next block takes one step where it took two (on the threaded interpreter tctiSH measured CoreMark 10% faster), and invalidating one block no longer clears every core's cache of them. ARM64's ordered loads and stores check their alignment on every engine, and user-mode networking takes the network card's checksum and segmentation offloads.
* **Floppies on the ISA PC**: a machine of the ISA PC type ("isapc") could not start from a floppy. The app gave its drive a second floppy controller, which the BIOS knew nothing about. The drive is on the machine's own controller now. (The other PC types were not affected.)
## New in build 11
* **A crash with a terminal machine**: the app could crash when a machine shown in a terminal started running just as its window was being closed or the app was going to the background (seen on an iPhone 11 with build 10).
* **A crash starting a second machine of the same type**: a machine started while another for the same processor (ARM64 here) was still running in the app crashed the app at once (seen on an iPad Pro with build 10). The second machine is now refused with a message, and the first keeps running.
* The 68k engine is no longer loaded each time the app starts, only when a 68k machine runs.
## New in build 10
* **32-bit x86 Linux starts again**: build 9's default CPU offers AVX-512, and a 32-bit Linux kernel that uses it (TinyCore 17's, in its checksum code) stopped early in its boot with "invalid opcode": the gadget engine ran AVX-512 only in 64-bit code. It now runs AVX-512 and the rest of AVX in 32-bit code too, and an AVX-512 instruction that straddles two pages of code no longer stops a 32-bit program. (TinyCore's CD starts with UEFI off: it has no UEFI loader.)
* **Processor corrections from iSH-AOK's processor tests**, now run against each machine type and checked against real hardware:
  * x86: the x87's environment and its deferred exception; BSF/BSR of zero keeping the whole register; IRET and far returns in 64-bit code; branches to a non-canonical address faulting where hardware faults; the BCD instructions' flags; LAR, INVD/WBINVD, CLFLUSH and MMX/x87 sharing; and the 0x67 prefix on vector instructions.
  * A memory access that straddled two pages could write to the wrong page.
  * Every machine type: some vector comparisons (less-than and less-or-equal) in the TCTI fallback engine gave the opposite answer when the two values were equal.
## New in build 9
* **x86-64 machines boot faster**: a machine whose CPU is left at "Default" now gets the gadget engine's own CPU (QEMU's max, without LA57, as AOK VM's ready-made machines have), not Skylake-Client, which made Linux switch on its Meltdown and MDS defences: a page-table switch and a buffer clear on every system call. The Arch Linux ISO boots 20% faster. A Windows machine may notice the new processor once.
* **x86 machines use several cores at once**: an x86-64 or 32-bit x86 machine left at the default number of cores now gets as many as the device has performance cores, and they run in parallel, where it had one; a machine with a number of cores set now runs them in parallel instead of taking turns on one. Four programs at once ran 2.5 to 3.7 times faster on four cores than on one.
* **PowerPC Macs on the gadget engine**: the PowerPC machines (mac99, g3beige) run on the gadget engine, like the x86, ARM64 and RISC-V ones, instead of only the threaded interpreter: CoreMark 2.75 times and sha256 2 times faster on an M4 iPad Pro, floating point and all, with the same results.
* **Faster encryption on x86-64**: the ADX instructions that OpenSSL and GnuPG use for RSA run on the gadget engine (RSA signing about 2.7 times faster), and OpenSSL's AVX-512 code no longer stops with "illegal instruction" on a machine with the max CPU.
* **Memory near the end of a page**: on every machine the threaded interpreter runs (PowerPC and 68k throughout, the others where the gadget engine hands over), a load or store in the last few bytes of a memory page could read or write another page instead, at random and more often when the device was busy. Fixed.
## New in build 8
* **PowerPC and 68k Macs on the newer engine**: the PowerPC (mac99, g3beige, and 64-bit) and 68k (Quadra 800) machines now run on the same QEMU as every other machine here (tctiSH's, with its threaded interpreter), in place of the older QEMU they had: 1.4 to 2.2 times faster on PowerPC and 1.1 to 2.1 times on 68k in our benchmarks. PowerPC Macs keep the Screamer sound device that Mac OS 9 expects.
* **CDs and removable disks**: a machine that started with an ISO, or had a disc, disk or floppy put in later, stopped with "Parameter 'file-locking-mode' is unexpected".
* **A TPM on ARM64 and RISC-V machines**: a "virt" machine with its TPM on no longer refuses to start.
* A 68k Mac with no display in its settings no longer crashes the app when it starts: the Quadra 800 always has its built-in screen, which the app now shows as Display 0.
* Crash reports and system notices name the app AOK VM, not UTM SE.
## In build 6
* **A smaller app**: 32-bit PC machines run on the x86-64 engine, as they already did, without a second copy of it; Devuan for ARM64 is now a download (+, then Get a Ready-Made Machine), like the other Devuan machines; and the firmware for machines AOK VM has no engine for (LoongArch, 32-bit ARM) and the Secure Boot firmware for ARM64 are gone.
* An ARM64 machine with a TPM boots the regular UEFI firmware, without enforcing Secure Boot.
* The engine has the newest changes of the QEMU it is built on (tctiSH's).
## In build 5
* **AVX-512 on x86-64 machines**: AVX-512 (F, DQ, CD, BW, VL, IFMA, VBMI, VBMI2, VNNI, BITALG, VPOPCNTDQ, BF16), GFNI, VAES, VPCLMULQDQ and AVX-VNNI, computed by the gadget engine and checked against Intel's emulator. A machine has them with its CPU set to "max" (its settings, System; leave the la57 flag off); QEMU's own engine has none of them.
* **x86 floating point gives the hardware's answers**: SSE's arithmetic, compares and conversions now match an x86 processor bit for bit, where QEMU's own engine differs (which NaN an operation returns, among others), and SSSE3 and SSE4.1 run on the gadget engine too.
* **Faster machines**: what a Linux kernel does most (system calls, returns from interrupts, context switches, bit operations, 128-bit compare-exchange) runs on the gadget engine instead of QEMU's, and the ARM64 engine fuses pairs of instructions (5 to 20% faster on an M4 and an A10X).
* Debuggers can single-step AVX-512 code in a machine.

## Highlights
* **The AOK gadget engine**: RISC-V, ARM64, x86-64 and 32-bit x86 machines run on iSH-AOK's gadget engine inside QEMU, between 1.6 and 3.6 times faster than QEMU's own engine in our benchmarks, with x87 floating point that gives the hardware's answers.
* **Machines ready to run**: iSH-AOK's own Alpine and Devuan root file systems, as machines of their own, ReactOS, KolibriOS and FreeDOS. Alpine for ARM64, ReactOS and KolibriOS come with the app; Devuan for ARM64, Alpine and Devuan for x86_64, x86 and riscv64, KolibriOS with its extras, and FreeDOS are under + and Get a Ready-Made Machine. Each is small; `aok-update` and the scripts in /AOK/tools add a desktop and the rest when you want them.
* **iSH-AOK's /AOK/persist**: a machine can share iSH-AOK's /AOK/persist (its settings, Sharing), so iSH-AOK and the machine see the same files.
## Also
* AOK VM is a fork of UTM, made by the iSH-AOK project: please report its problems to AOK VM, not to UTM's developers.
* `aokvm://downloadVM?url=` links add a machine from a zip.
* Machines no longer show as unavailable after the app's data moves (a restore, a new device).
