# Indirect branches and rfi in Mac OS 9's loop (PowerPC, MBP5, 2026-12-07)

The AppleScript loop's profile (`../tlb-ppc/sample-loop-ua1.txt`) had `aok_ppc_lookup_pc`, the next stream
after a blr or bctr, at 13% of the vCPU thread, and `helper_rfi` at 5%, a tenth of that waiting on the BQL.

## What the indirect branches do (`ib3.txt`)

`ib-measure.patch` (measurement only, never committed) calls a recorder from `aok_ppc_lookup_pc` with the site
(the stream address) and the target, and every 5 s prints the lookups, how many went to the same target as the
time before at that site (a one-entry cache per site) or one of the last four, and the top sites. `ib-run.sh`
runs `os9-work.sh` on it. Lookups a second, and the hit rates:

| phase | lookups/s | 1-entry | 4-entry |
|---|---|---|---|
| boot | 19-56M | 66-88% | 81-94% |
| AppleScript loop (161-186 s) | 73M | 83% | 95% |
| Finder copy (231-251 s) | 93-108M | 79-80% | 93-95% |

Most hot sites have one target (a blr back to one caller), and a few have 64 or more (the 68k emulator's dispatch),
with 72-99% of them still to the target of the time before.

## A one-entry cache per site (`ic.patch`): no gain, not committed

Each blr/bctr site got a slot (a word from a heap array, cleared at each TB flush) holding the TB it last went to,
checked as the jump cache's entries are (pc, flags, cflags, cs_base) and filled from the jump cache. Correct (the
PowerPC gates pass), and the slots do not run out (18,800 in use through the workload, after a flush at 30 s),
but slower: in the loop (`sample-loop-rfi-ic.txt`, 8 s of `sample(1)` each) the lookups had 527 samples without
the slots and 589 with them (393 in the new path, 196 in the old lookup's other uses). A hit is three dependent
loads (the slot's address from the stream, the slot, the TB) where the jump cache's is a hash and two, and on this
host the jump cache stays in cache. The workload's times (`ab-ic-mbp5.txt`) could not tell them apart at its 1 s
resolution: loop 19 19 18 against 19 20 19.

What would help is not looking up at all: a site whose target TB is known chained to it, which needs the TB's
invalidation to unchain it (QEMU's jmp_list does this for direct jumps). Not attempted.

## rfi without the BQL (a8e3f98004, `ab-rfi-mbp5.txt`)

`ppc_maybe_interrupt()` took the BQL on every rfi. With nothing pending it now returns without the lock (a barrier
pairs with one in `ppc_set_irq()`). Loop 19 19 19 s against 20 20 19, boot and copy the same; the gates pass.

## lwarx and stwcx. as gadgets (aa1ff63735)

They were calls to C, and the 1.7M aligned, non-MMIO accesses a second that `../tlb-ppc` found still going to C
in the loop: with the gadgets, 2.4M slow-path lookups a second became 2.8k (`sample-loop-rfi-ax.txt`, from
`QEMU_AOK_TLBPROF`), and the two went from 103 of 3967 vCPU samples to 13 of 3292. Workload times
(`ab-ax-mbp5.txt`): loop 19 20 18 against 19 20 19, boot and copy the same.

`atomgen.py` writes `atomtest.bin`, `unagen.py`'s bare-metal firmware trying lwarx and stwcx. (reservation kept,
none, another address, the word changed between them, the same word stored back, a second lwarx moving the
reservation, XER[SO] clear and set, rA 0 and not); `atom-test.sh QEMU...` (in `~/aok-vm-bench/una` on MBP5,
with `../tlb-ppc/unacheck.py`) checks its 109 words and compares the gadgets' with TCG's: PASS and IDENTICAL on
aa1ff63735 and on a8e3f98004. `atom-count.lldb` counts the calls to the C functions (`lldb --batch -s
atom-count.lldb -- QEMU`): 28 and 32 before, 2 and 2 after, the two the test sends to C on purpose (a tlbie just
before) on each path.
