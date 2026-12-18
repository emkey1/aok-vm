# cpu_tb_exec under Tiger, again (2026-12-18)

Queued item (d) of the Tiger work: in November `cpu_tb_exec` was 18-30% of the vCPU thread's self time while
the main loop was entered 240 million times a run. Profiled again on m6 with emkey1/qemu f7d41aa9b2 (the
host clock and BAT changes in), the workload suite, `sample` for 120 s from 5 s into it, the "CPU 0/TCG"
thread's self samples (`m6-tbexec.sh`, `m6-tbexec.log`):

| | 1 CPU | 2 CPUs |
|---|---|---|
| busy samples (waits left out) | 39,209 | 14,027 |
| the gadgets | 83.6% | 70.8% |
| `cpu_tb_exec` | 0.2% | 0.3% |
| `aok_ppc_lookup_pc` | 3.4% | 2.7% |
| `tlb_flush_page_locked` | 0.7% | 1.3% |
| `mach_continuous_time` | 0.3% | 5.6% |

`cpu_tb_exec` is gone from the profile: nothing to do. With two CPUs, CPU 0 is idle most of the time and
its busy samples are mostly Tiger's timebase loop (`mach_continuous_time`, the `bc` gadget). The largest
single gadget is the conditional branch `aok_gadget_ppc_bc_f` (9.9% / 7.2%), where guest loops close.
`aok_ppc_lookup_pc` was tried in December (a per-site cache, links): no gain (aok/bench/ib-ppc).
