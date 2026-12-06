# Whole-block gadgets for Mac OS 9 and Mac OS X 10.4, and twi as a gadget

Two changes to the PowerPC engine (emkey1/qemu `aok-vm`), both found by profiling Mac OS 9.2.2 and
Mac OS X 10.4 doing real work, on 2026-12-06 on MBP5:

- **Whole-block gadgets.** The hottest runs of gadgets in those systems' code, compiled offline
  (`genblock.py` in the engine) into one host routine each. Their operands are constants in the
  code, and a guest value a block has loaded or stored stays in a host register (x0-x6) for the
  steps after it. Results are still stored as they are made, so a slow path, a fault or the block's
  last gadget sees what the unfused stream would leave. A block ends by branching into its last
  gadget's own code (any gadget) with `_ip` at that gadget's operands, as a stitch does. The
  translator matches a TB's steps word for word against the table in the shared stitch pass
  (`aok_whole_match` in accel/tcg/aok.c), before the stitches. `QEMU_AOK_WHOLE=0` turns them off.
- **tw and twi as gadgets.** 59.0M of Mac OS 9's 59.9M entries into TCG's code were `twi 31,r31,n`
  (`tcg-entries-os9.txt`): the 68k emulator's unconditional traps into the nanokernel. TO 31 is now
  a call to C that raises the program interrupt, ending the TB; any other TO asks C whether to trap.

## Profiles (`prof-mac.sh`, `os9-work.sh`, `concentration.txt`)

`QEMU_AOK_TBCOUNT` with stitching and pairs off: Mac OS 9 doing `os9-work.sh`'s workload (boot to
the Finder, Gauge PRO's memory test ×4, an AppleScript loop of 3,000,000 turns, the Finder copying
the System Folder), and Tiger running Xbench's CPU/thread/memory tests, then its Quartz and UI
tests. Mac OS 9's code is concentrated: merged by stream, 100 blocks are 61% of its dispatches and
500 are 89% (`top.py`). The hottest are the nanokernel's exception path (blocks of 20-30 register
saves, run once per trap) and the 68k emulator's fetch-and-dispatch (`lhau`, `rlwimi`, `bclr`,
300M times). Tiger is flatter (500 blocks are 71% and 76%); one 94-gadget pixel loop in a system
framework is 10% of the UI run by itself.

## The table (`pick-whole.py`)

Every run of steps `genblock.py` can compile, with the step after it as the last gadget, scored by
the dispatches it saves as a share of its profile's (each profile counts the same). The top 2,000:
14,927 compiled steps, mean 8.5 per block; 65% of the three profiles' dispatches saved on average,
where every run would save 70-79%. The middles: integer ALU (with carry and overflow forms),
rotates, li, cr0, compares, CR logical ops, mfcr/mtcrf, mfxer/mtxer, set_lr, and the integer loads
and stores with their slow paths. Not yet: floating point, AltiVec, calls to C (`miss.py`).
The table is trained on what it is timed on.

## Correctness (`gates-kit-table.txt`, `build-wbk.sh`, `build-wbc.sh`)

The Mac table hardly matches in the kit's Linux, so the compiler was checked with a table picked
from the kit's own profile (`kit-prof.sh`): 6,000 blocks covering 81.1% of the kit's dispatches
(the ceiling is 81.2%). With it the kit made 35,652 blocks, and: kit transcripts 166 lines identical
to TCG's, heapstress, tlbfold (0 of 120,000 wrong, and twelve at once), vectest, the single-
precision FP stress and ctxtest all pass. Positive control: the same engine with the slow paths not
loading the cached registers again after their call to C. The kit's guest printed nothing in ten
minutes (the healthy run takes 30 s). With the Mac table, the PowerPC gates pass too
(`gates-mac-table.txt`), Mac OS 9 runs the workload, and Tiger runs Xbench to the end.

## Time (`ab-os9-mbp5.txt`, `ab-os9.sh`; `xbab-ocr/`, `ab-xb.sh`)

One machine at a time, interleaved. `base` = 4f3af25316 (stitching), `twi` = the new engine with
`QEMU_AOK_WHOLE=0`, `whole` = the new engine. Mac OS 9, three rounds, seconds as the guest timed:

| | base | twi | whole |
|---|--:|--:|--:|
| boot to the Finder | 21, 21, 20 | 20, 21, 21 | 18, 18, 18 |
| AppleScript loop | 45, 44, 45 | 42, 42, 41 | **19, 19, 20** |
| Finder copy | 27, 26, 27 | 26, 27, 22 | 18, 18, 23 |

The loop is 2.3× as fast, the copy about 1.4×. twi alone gives 3-4 s of the loop.

Tiger, Xbench CPU test score, two rounds: base 38.59, 37.92; twi 38.19, 34.56; whole **44.11,
43.04** (+14%; GCD Loop 260 → 328). Xbench's Quartz and UI scores swing too far between runs of
the same engine to read with two rounds (base's UI test 8.82 and 24.32, whole's 42.12 and 11.51).
A short Python job ran on MBP5 during base's first CPU run; its score is in line with the second.

On the A10X (iPad Pro 12.9" 2nd gen, iOS 17.7; `ab-os9-a10x.txt`, `a10x/`): AOK VM build 16 with
engine 20abf93d59, the bench machine of `../macos9` with QMP on IPv6 (the cable link has no IPv4),
reached through an nc relay. `ipad-one.sh`'s workload (three loops, one copy), one install,
`QEMU_AOK_WHOLE=0` for twi alone. Runs twi, whole, whole, twi:

| | twi | whole |
|---|--:|--:|
| boot to the Finder | 67, 67 | 61, 65 |
| AppleScript loop (×3 a run) | 184-187, 181-182 | **106-107, 107-114** |
| Finder copy | 81, 85 | **64, 63** |

The loop is 1.7× as fast, the copy 1.3×. The first try of the second whole run was cut off when an
iOS alert put AOK VM in the background (the guest went on afterwards; only a CPU-use notice, no
crash, in the device's reports); it was run again.

Not measured yet: code the table was not trained on.

## An L2 cache for the G4 (`ab-l2-mbp5.txt`, `ab-l2.sh`, `l2-forth.txt`, `l2cr.patch`): no gain

Mac OS 9 listed no L2 for the emulated 7400. QEMU's L2CR read 0 and OpenBIOS's `cpu_g4_init` describes only
the L1s. `l2cr.patch` (not committed to the engine) makes L2CR reset to 0xb3000000 (1 MB, enabled, 1:1,
pipelined burst; writes still ignored, so a global invalidate is over at once), and `l2-forth.txt`, given as the
boot-command, adds an `l2-cache` node of 1 MB under `/cpus/PowerPC,G4` (there is no PowerPC cross-compiler on
MBP5 to change OpenBIOS itself). Apple System Profiler then shows "Backside L2 cache: 1 MB". The same workload,
whole engine without and with it, interleaved, three rounds:

| | whole | whole + L2 |
|---|--:|--:|
| boot to the Finder | 18, 18, 18 | 18, 18, 18 |
| AppleScript loop | 19, 19, 19 | 19, 19, 20 |
| Finder copy | 16, 17, 17 | 18, 17, 17 |

Gauge PRO's memory figures swing as much within either side as between them. The engine models no cache, so
a described L2 could only matter where the system chose a method by it, and Mac OS 9 does not here. Tiger's
Xbench was not run: its CPU tests stay in L1 on real G4s too.
