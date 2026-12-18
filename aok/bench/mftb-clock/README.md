# mftb and the host clock (emkey1/qemu acb0d7b2c5, 2026-12-18)

An idle two-CPU Tiger issues about 170k `mftb` a second (the `mftbu; mftb; mftbu; cmpw; bne-`
loop at 0x000aff40). Each one ends in `get_clock()`, which on Darwin was `clock_gettime(CLOCK_MONOTONIC)`:
the time of day less the boot time, through `gettimeofday`.

Host cost on m6 (M6 mini), `clk.c`:

| call | ns |
|---|---|
| clock_gettime(CLOCK_MONOTONIC) | 15.2 |
| CLOCK_MONOTONIC_RAW | 11.5 |
| clock_gettime_nsec_np(CLOCK_UPTIME_RAW) | 8.4 |
| mach_absolute_time | 3.8 |
| mach_continuous_time | 3.6 |
| mrs cntvct_el0 | 0.2 |

The change (`clock.diff`): on Darwin, `get_clock()` reads `mach_continuous_time()` (the same clock as
CLOCK_MONOTONIC there: it counts through sleep) scaled by the timebase (125/3 on Apple silicon).

## Results

- **Tiger workload suite on m6** (`aok/bench-pm/ws/ws.sh clkab 3 2 wc: clk:`, 2 CPUs, three interleaved
  rounds; `clkab.txt`): 0.7% faster over 17 workloads by geometric mean of medians; find, forkexec, tar,
  gzip, sqlite 1.4-3.3%; md5, aes, bzip2 the same. Every checksum the same in every round. The guest's own
  timings agree between the two engines, so the scaling is right.
- **Xbench** (2 CPUs, three rounds each): no difference beyond the run-to-run spread; its tests hardly read
  the clock.
- **Clock check** (`clkchk.c`, m6): over 3.3 s the new clock and CLOCK_MONOTONIC agree to 4 us
  (CLOCK_MONOTONIC's microsecond resolution); 30 million reads, none backwards. The two differ by a fixed
  offset (0.66 s); nothing in the Darwin builds compares a `get_clock()` value with a CLOCK_MONOTONIC one
  (the remaining CLOCK_MONOTONIC users are qemu-io, spice and KVM).
- **Gates** (`clk-gates.sh` on MBP5 ~/aok-hr; `clk-gates.log`): arm64, riscv64, PowerPC (kit, TLBFOLD,
  vectest, fpstress, ctxtest) and x86, gadgets against TCG: all identical / PASS.

## m6 login for the suite

m6 has its own key for the Tiger disk (2026-12-18, the user's yes): `~/.ssh/id_rsa_tiger`, added to the
guest user's `authorized_keys` in m6's `work/tiger-final5.qcow2` (the disk before that edit is
`work/tiger-final5.pre-m6key.qcow2`), used for 127.0.0.1 port 2224 by a `Match` block in m6's
`~/.ssh/config`.
