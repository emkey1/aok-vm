# Mac OS 9 and the softmmu TLB: unaligned accesses went to C

The question (the user, 2026-12-07, after the L2 test in `../whole-ppc`): would modelling the G4's L2 help? No:
a modelled cache only adds work, since the host's caches already serve guest RAM. The cache that decides an
emulator's speed is its TLB, so this measured what Mac OS 9's TLB does.

## The profile (`tlbprof-os9.txt`, `tlbprof-run.sh`, `sum.awk`)

`QEMU_AOK_TLBPROF=1` (engine 7f438c5e7a) prints, each second, what the softmmu TLB did. Mac OS 9 doing
`../whole-ppc/os9-work.sh`'s workload on MBP5, by phase:

- **Page walks are cheap**: 2-10 ms a second (under 1%), though Mac OS 9 throws away its TLB contexts all the
  time (67,000 switches lost their contents and 4,000 kept them while it was idle; it has more address spaces
  than the eight contexts kept). Not worth a change.
- **Unaligned accesses were not**: the gadgets' probe (`tlb_probe` in target/ppc/tcg/aok/gadgets.S) asked for
  alignment, and 5.1M accesses a second went to C at boot, 4.0M in the Finder copy, 1.0M in the AppleScript loop.
  The slow paths' MemOps have no MO_ALIGN (nor have TCG's), so 197cee6338 compares the page of the access's last
  byte instead, as TCG's backends do. After it: 2.5k, 8.5k and 0.2k a second.

## Time (`ab-ua-mbp5.txt`, `ab-ua.sh`)

Interleaved, three rounds, seconds as the guest timed; `whole` = 20abf93d59, `ua` = 197cee6338:

| | whole | ua |
|---|--:|--:|
| boot to the Finder | 19, 18, 18 | 18, 16, 16 |
| AppleScript loop | 19, 19, 19 | 19, 20, 20 |
| Finder copy | 17, 17, 17 | 16, 16, 16 |

Boot about 8% and the copy 6% faster; the loop the same within the guest clock's second.

## Correctness (`unagen.py`, `unacheck.py`, `una-test.sh`, `gates-ua.txt`)

`unagen.py` makes a bare-metal firmware (`-M mac99 -bios`): every load and store form (lhz, lha, lwz, lwzx, lhzx,
lwbrx, lhbrx, lwzu, lhau, lfd, lfdx, lfs; sth, sthbrx, stw, stwx, stwbrx, stwu, stfd, stfdx) at each byte offset
across a page boundary, twice (the second time with both pages' entries in the TLB). The two pages are not
adjacent physically (the page table maps them apart), so a probe that let a crossing access through would read
or write the wrong page. 1,581 words are checked against what big-endian memory must give, and all 1,685 words
compared with TCG's. Its main code is at ROM offset 0x8000: mac99 maps its NVRAM over 0xfff04000-0xfff07fff.

- 197cee6338 and 20abf93d59: PASS with the gadgets and with TCG, identical.
- Positive control, the probe comparing the first byte's page only: 70 words wrong (the crossing ones).
- The PowerPC gates pass (`gates-ua.txt`).

## What else the loop costs (`sample-loop-ua1.txt`)

macOS `sample` of QEMU during the AppleScript loop, other than gadgets: `aok_ppc_lookup_pc` (the next stream after
an indirect branch, the 68k emulator's dispatch) 13% of the CPU thread, `helper_rfi` and `hreg_store_msr` (the
nanokernel's return from each trap) 5%, `lwarx`/`stwcx.` in C 3%. 1.7M aligned, non-MMIO lookups a second
still reach C in the loop; which gadgets send them is not yet known.
