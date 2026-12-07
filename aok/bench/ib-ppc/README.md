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

## Linking each blr/bctr site to its target (`link.patch`): correct, no gain, not committed

The chaining the cache section above pointed to. Each site has four words in its own stream: the target pc it
went to, that TB's stream, the jump cache and a generation (`CPUState.aok_link_gen`) it was found under, written
by the gadget when the jump cache finds the TB. A hit is the site's own words compared with the pc, `_jc` and the
generation (read next to `cpu->breakpoints`, which the streams have the address of): no hash, no TB, no jump
cache. Every way a jump cache loses entries (a page's bucket, the whole cache, a context's reuse, a flush) and
every TB invalidation bumps the generation, so a link lives exactly as long as the jump-cache entry it stands for
would. One vCPU only (the stream is written as it runs), and not under split W^X.

`linkgen.py` (`link-test.sh QEMU...`, with `../tlb-ppc/unacheck.py`): one bctrl site in a loop calls small
functions returning by blr while the test rewrites a function's code, remaps the page a function is called at to
other physical code (its PTE, then tlbie), and alternates targets. 47 results, PASS with links, without
(`QEMU_AOK_NO_LINK=1`) and under TCG. `link-count.lldb` (its addresses are one build's: find them with
`disassemble -n aok_ppc_lookup_link`) counted 92 lookups, 49 served by a link and 32 links written. The control,
the same build with the generation not compared, fails 13 of the 47 (the rewritten function's old code ran).
The gates, `atomtest` and `unatest` pass.

But the loop's lookups cost the same (`sample-loop-ax-lk.txt`): 298 samples in the link path and 185 in the old
lookup's other uses, 13.0% of the vCPU thread, against 12.7% without links; the workload (`ab-lk-mbp5.txt`):
loop 19 19 19 against 20 20 19, copy 18 18 18 against 17 17 17. Most of the link path's samples are on its
first instructions and on the target stream's first gadget load, where nothing waits on a slow load: the likely
cost is the host's indirect branch, the `br` into the next stream, which all guest indirect branches share and
the host mispredicts, and neither the jump cache nor a link changes that. Not measured (no PMU counters taken).

## Branch mispredicts, from the CPU's counters (`ctr-mbp5.txt`)

`xctrace`'s CPU Counters template, in its default CPU Bottlenecks mode, splits a thread's cycles into Useful,
Instruction Processing, Instruction Delivery and Discarded work. Discarded work is what a mispredicted branch threw
away. The table has four values per sample, in the order Useful, Processing, Delivery, Discarded (the trace's
`areaGraphSepcIndexTometricIndex`). `ibctl.c` checks that: indirect calls through a table to one target, then to
random ones (9.4 times slower): Discarded 0.0% against 32.5%, Useful 37% against 4% (`ibctl.sh`, `ctr-raw.py`).

`ctr-loop.sh TAG QEMU AT SECS [ENV...]` runs `os9-work.sh` and records the counters `AT` seconds in for `SECS`
(QEMU's path must be absolute: a relative one never boots). In the AppleScript loop (166 to 176 s, q-pp-ax,
aa1ff63735), the vCPU thread:

| engine | Useful | Processing | Delivery | Discarded |
|---|---|---|---|---|
| gadgets | 52.8% | 20.4% | 16.7% | 10.1% |
| TCG (the threaded interpreter, a different phase at that time) | 16.6% | 3.2% | 56.4% | 23.8% |

So every mispredict together, conditional ones (the `bc` gadgets are near the top of the profile) and indirect ones,
costs a tenth of the thread. That is the most any change to the indirect branches could gain, and the lookups'
13% cannot be mostly mispredicts. Which branches mispredict was not found: with `--recording-options` set to manual
mode and `pmiEventAliasOrMnemonic` set to `BRANCH_BR_INDIR_MISPRED_NONSPEC`, the samples (table
`counters-profile`) came without backtraces, and a list of events in `allEventsAndFormulas` was refused in every
form tried. Instruments' window can set both; the command line could not.
