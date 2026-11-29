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

## A tlbie's flush kept as one run (engine 7th commit of the day, after 1fc7a15bf5)

`p7.sh`: switches that found nothing 55,828 -> 42,574, tables flushed to grow 6,072 -> 4,941 over the UI tests.
Its Xbench times are not usable: another session's suite (ish processes, load 4-7) was running on the Air, and
both builds read 2-5 times low. Timing on the Air needs it otherwise idle. `build-old-head.sh` builds build-old
from the engine's HEAD with the working tree's changes set aside and put back (bash: zsh does not split a list).
