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
