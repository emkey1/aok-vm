# tlbie in every TLB context (engine 58c886455a, 2026-11-29)

The question was whether PowerPC had more to give after build 14. `prof1.sh` (Xbench under Tiger, one CPU,
`QEMU_AOK_STATS=2` and a host sample) answered: very little still leaves the gadgets (TCG's code entered 48
thousand times against 20 million streams over the CPU tests, 85 thousand against 46 million over Quartz and
UI). The sample of the UI tests had the vCPU's time in the gadgets themselves, and 5% in
`tcg_flush_jmp_cache()`: TLB context switches that found nothing, because every `tlbie` became a full flush at
the next sync and discarded all eight contexts (51,547 times).

Fixed in the engine (`docs/devel/aok-gadgets-ppc.rst`, "Segment registers and the TLB"): with one CPU the
gadget's `tlbie` flushes its page, in its 16 segment aliases, in the TLB in use and in each context set aside.

| | old (`QEMU_AOK_TLBIE_GLOBAL=1`) | new |
|---|---|---|
| contexts discarded, Quartz+UI run | 51,547 | 6,792 |
| switches that found nothing | 153,861 | 63,543 |
| Xbench Quartz, one machine at a time, in turn | 22.51, 22.04 | 22.70, 23.24 |
| Xbench UI | 6.99, 6.84 | 7.00, 6.40 |
| 300 `/usr/bin/true` over ssh | 5.8, 6.0 s | 4.6, 4.8 s |

Gates (`chain-tl.sh`): ctxtest PASS four ways; two faults (a context set aside not given the page; given it and
not flushed by it) both FAIL at T2; the kit's transcripts 166 lines identical; vectest 42/42, avstress 720/720;
Mac OS 9 boots. `tl-ab.sh` (two machines at once) moved the CPU tests 15% either way on tests that issue no
tlbie: side by side is noise here, `tl-ab2.sh` runs one at a time.

| file | what |
|---|---|
| `prof1.sh` | the count and the host samples (the CPU run's sample fell after its tests ended: sample earlier) |
| `tl-build.sh` | build-tl on MBP5 (PowerPC only, with slirp for ssh) |
| `tl-ab.sh`, `tl-ab2.sh` | Xbench new against old, side by side; one at a time, interleaved |
| `chain-tl.sh` | the gates and the two controls |
| `fx.sh` | fork+exec and gcc over ssh, interleaved (MBP5's tiger-final5 has no gcc: that half measured nothing) |

What the UI sample still shows, for a next look: `__psynch_mutexwait` (2%, the BQL from MMIO), `probe_access`,
`mmu_lookup1`, `tlb_set_page_full`, `ppc_hash32_xlate` (TLB refills, about 4%), `helper_stmw` (stmw by helper),
`_platform_memmove`. Two CPUs still take the global flush.

## Two CPUs (engine b0b45c889e, 2026-11-29)

The CPU that issues the `tlbie` flushes the page at once and keeps it; at its next sync the other CPUs flush the
kept pages in all their contexts, and it waits for them as for the global flush. `fx2.sh`: Tiger on two CPUs,
300 fork+exec 4.1, 4.1 s against 4.7, 4.7 s (old: `QEMU_AOK_TLBIE_GLOBAL=1`, interleaved); fpmig 300 s, 0 wrong;
6 minutes of fork/exec on both CPUs with MD5s of six system files read again, 90 rounds, 0 wrong. `ctl2.sh`: the
one-CPU gates again (ctxtest four ways, transcripts, vectest), and the control, the pages never sent: Tiger
stopped at the Apple logo with one CPU at 0x000af534 for two minutes. On the A9 before it (two CPUs, engine
58c886455a, where two CPUs still took the global flush): 300 fork+exec 32 s; par.sh 67 / 153 / 264 s.

## On the Air: context copies, lmw/stmw, dcbz (engine f6eb83651c, 1fc7a15bf5, 2026-11-29)

MBP5 was out; the user's Air (Apple M5) ran these, from `~/aok-vm-bench` with the A9's Tiger disk
(`~/aok-vm-work/a9/tiger.qcow2`) as the base, the repo's `osx-run.sh` taught build directories
(`build-tl`, `build-old`), and dtc, keycodemapdb and berkeley-soft/testfloat fetched from GitHub mirrors (GitLab
was unreachable from the travel network). `selfprof.py SAMPLE [N]`: the vCPU thread's own samples per function.
Xbench's CPU tests end within 15 s of Start now: sample from 1 s (`SAMPLE_AT=1`), and `XB_WAITS=10`, since Tiger's
screensaver keeps the result picture moving afterwards (one run waited two hours on it).

| vCPU share, Xbench under Tiger | before | after |
|---|---|---|
| memmove in tlb_context_switch (CPU tests) | 3.6% | ~0 |
| tlb_flush_page_locked (UI tests) | 2.4% | 0.3% |
| helper_lmw/stmw and their probes (CPU tests) | ~3% | gone |
| helper_dcbz, its probe and memset (CPU tests) | ~8% | aok_gadget_ppc_dcbz 1.2% |

`p6.sh`, one machine at a time in turn: CPU/thread/memory 62.48, 60.08 (new) against 57.28, 54.09 (b0b45c889e);
Quartz/UI 18.21 against 16.87, 17.49 (a first new run read 11.51, Quartz 22.43 against 35-39 in the others: the
Air busy). ctxtest gained T9 (the victim TLB across a switch to a VSID never used; run first, while one can be
had) and T10 (dcbz: the line, its neighbours, the reservation); its result block is 44 words now.

What is left in the profile (UI tests): aok_ppc_lookup_pc 1.9%, the jump-cache clearing of the page-wise tlbie
(OUTLINED_FUNCTION_23 1.5%) and its loop over contexts (1.6%), cpu_tb_exec 0.8%, BQL waits 0.6%.

## A tlbie's flush kept as one run (engine 266cc522cf)

`p7.sh`: switches that found nothing 55,828 -> 42,574, tables flushed to grow 6,072 -> 4,941 over the UI tests.
Its Xbench times are not usable: another session's suite (ish processes, load 4-7) was running on the Air, and
both builds read 2-5 times low. Timing on the Air needs it otherwise idle. `build-old-head.sh` builds build-old
from the engine's HEAD with the working tree's changes set aside and put back (bash: zsh does not split a list).

## Timed on m6 (Apple M6 Mac mini, 2026-11-30)

The A9's Tiger disk went to m6 compressed (`qemu-img convert -c`, 9.5 -> 4.0 GB, over a Tailscale relay at
0.8 MB/s) and was expanded there. Engines built on m6 (Homebrew python3.12 for configure: the system 3.9 has no
tomli). `m6-xb.sh`: Xbench CPU/thread/memory, one machine at a time, the three engines interleaved, one and two
CPUs (`xb-auto.sh` passes `$XARGS` to osx-run.sh, here `-smp N`), two rounds; host load 1.7-2.4 on 12 cores.

| mean of 2 | 1 CPU: CPU | thread | memory | 2 CPUs: CPU | thread | memory |
|---|---|---|---|---|---|---|
| b0b45c889e | 60.5 | 76.1 | 140.4 | 62.2 | 130.1 | 136.0 |
| 1fc7a15bf5 | 67.1 | 78.6 | 156.4 | 63.6 | 140.3 | 157.3 |
| 266cc522cf | 61.7 | 77.6 | 151.9 | 65.4 | 144.9 | 158.2 |

Memory: +11% and +16% from the dcbz and stmw gadgets, steady in all eight runs. Two-CPU thread test: +8% at
1fc7a15bf5, +3% more at 266cc522cf. The CPU-test score is too noisy to rank at two runs: single subtests swing
(AltiVec Basic 531 against 920-1000; vecLib FFT 29.5 against 44-57). One to watch: GCD Loop on one CPU read
519, 481 (b0b45c889e), 470, 459 (1fc7a15bf5), 464, 381 (266cc522cf), but not on two CPUs (414-450 for all).

### GCD Loop: the pages a context owes (engine 3566e026fd)

`m6-gcd.sh` (`XB_MODE=cpu`: xb-auto.sh checks the CPU box alone), five runs each on one CPU: GCD Loop 486
(466-496) at b0b45c889e, 462 (448-473) at 1fc7a15bf5, 419 (382-464) at 266cc522cf. 266cc522cf let a context owe
128 tlbie runs, 2,048 pages, each flushed in every dirty mode with two jump-cache pages when it came back.
`m6-gcd2.sh`, the same binary with `QEMU_AOK_CTX_PAGES`, four runs each: 418 at 2048 (428, 459, 390, 396), 461
at 128 (478, 449, 439, 477), 468 at 512 (455, 473, 464, 479); 1fc7a15bf5 440 (461, 459, 398, 443). 3566e026fd:
flushed whole past 512 pages. The 5% between b0b45c889e and 1fc7a15bf5 is still to be explained.

### GCD Loop: which commit lost 5% (b0b45c889e..1fc7a15bf5)

`m6-gcd3.sh`, four rounds: b0b45c889e 405, 485, 471, 494; f6eb83651c (dirty-mode copies) 501, 442, 493, 432;
1fc7a15bf5 (lmw/stmw and dcbz gadgets) 446, 392, 451, 455. Runs near 390-405 come on every engine now (b0b45c889e
too): something on m6 (audiomxd at 73% and configd at 41% the whole time). Over all the m6 runs, medians:
b0b45c889e 485 (11 runs), 1fc7a15bf5 455 (15). f6eb83651c is between and bimodal. `m6-mw.sh` with `mw.diff` (a
measuring switch, not committed: QEMU_AOK_PPC_MW=0 puts lmw and stmw back on QEMU's helpers) tests the stmw
expansion directly, on 3566e026fd.

Result, five interleaved rounds on 3566e026fd: gadgets (MW=1) 453, 478, 477, 460, 475 (median 475); helpers (MW=0)
466, 487, 443, 462, 389 (median 462); b0b45c889e 487, 509, 474, 476, 498 (median 487). Putting lmw and stmw back on
the helpers does not recover anything, so the stmw expansion is not the cause. The gap left is about 2.5% between
medians, inside the spread m6 gives every engine, against the 9% the same commits gained on the CPU tests. Closed: not
worth chasing further on this host.

## A tlbie's jump-cache pages cleared once (engine fe93764877, 2026-12-01)

The jump cache is hashed on the low bits of the page number: a tlbie's 16 pages, 256 MB apart, all clear the same
two jump-cache pages, 32 clears where two do. Now each is cleared once per run. `m6-jc.sh` with `jcab.diff` (the
change and a measuring switch, not committed: QEMU_AOK_JC_ALL=1 clears for every page as before), one CPU:
ctxtest PASS both ways. `m6-jcp.sh`: the UI tests sampled from 1 s (they end in about 40 s; from 60 s a sample
caught only 270 busy samples), twice each way: `tlb_flush_run_locked.cold.1` 1.5%, 1.6% before, 0.1%, 0.2% after.

| three runs each, interleaved | new | old |
|---|---|---|
| User Interface | 24.31, 25.83, 23.42 | 23.40, 23.45, 23.26 |
| Quartz | 51.17, 50.94, 51.13 | 50.14, 50.78, 50.34 |
| CPU tests | 71.09, 68.39, 62.97 | 64.55, 68.73, 71.21 |
| GCD Loop | 491, 391, 483 | 471, 480, 471 |

The CPU tests issue few tlbies and move within m6's noise either way (vecLib FFT 42 against 57 in the same binary).

