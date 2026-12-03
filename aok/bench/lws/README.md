# The workload suite under Linux (2026-12-02)

What `bench-pm/ws` is for Mac OS X, for the Arm, x86 and RISC-V engines: 19 jobs in the bench images (Alpine),
each with a checksum. `lws.sh TAG ROUNDS ARCH NAME=BINARY:ENV ...` runs on the host, `lws-guest.sh` in the guest,
`lwssum.py FILE` sums up. It uses the image's own files plus a second cpio, so nothing is rebuilt.

## At least 4096 TLB entries in a table in use (`floor*.txt`, MBP5, three interleaved rounds)

Time against the engine without it, geometric mean over the suite, checksums the same in every run:

| | one CPU, 1024 | one CPU, 4096 | two CPUs, 4096 | two CPUs, 8192 |
|---|---|---|---|---|
| ARM64 | 0.970 | 0.946 | 0.954 | 0.950 |
| x86-64 | 0.978 | 0.966 | 0.982 | 0.983 |
| RISC-V | 0.979 | 0.964 | 0.962 | 0.956 |

Most of it is xz and sort. Gates (`flush-gates.sh`, the four front ends): every transcript identical.

## Arm: TLB contexts per ASID (`ctx*.txt`, MBP5, against the floor above, engine 47e16fe097)

An ASID change sets the TLB aside instead of flushing it. Geometric means, checksums the same in every run:

| | time against before | rounds |
|---|---|---|
| one CPU, tables to 8192 (`ctx1`, `ctx3` m13) | 0.979, 0.976 | 3, 3 |
| one CPU, tables to 32768 (`ctx3` m15, what was kept) | 0.972 | 3 |
| two CPUs, tables to 8192 (`ctx2`) | 0.995 | 3 |
| two CPUs, tables to 32768 (`ctx4`) | 0.999 | 5 |

So: a gain on one CPU (tar 16%, find 9%), none on two. Gates identical on all four front ends.
`asid/asidrun.sh BINARY SMP ENV` is the stale-translation test (no stale byte; with the queued flushes left out
on purpose, 44400 a process).

## RISC-V: an sfence.vma with an address flushes one page (`rv1.txt`, `rv2.txt`, MBP5, against the floor above, engine 144ae3bfc8)

One CPU 0.950, two CPUs 0.946 of the time before (geometric means, checksums the same in every run). Forkexec 0.79
and 0.78, pipes 0.79 and 0.81; pydict on two CPUs 1.029. Gates identical on all four front ends.
`asid/rvrun.sh BINARY SMP ENV` runs `hugetest.py` and `asidtest.py`: no stale page on 1 or 4 CPUs. With the superpage
size left out on purpose, 57963 stale pages. With one user page flush in eight skipped, the guest hangs (its time
limit does not end it: QEMU blocks SIGALRM, so kill it by hand).

## iPad Pro M4, ARM64 Linux, one CPU (`ipad-*.txt`, `ipad-cmp.py`)

Three boots of two passes each, medians. App with engine 47e16fe097 (`after`) against engine de7924214c (`before`):
0.966; xz 0.741, sort 0.826. Against itself with QEMU_AOK_NO_TLB_CONTEXTS=1 (`afterold`): 1.003, so the ASID contexts
show no gain here (it was not checked separately that the app's engine saw the variable, but tar and find are level
with `before` too). The gain is the TLB floor. Checksums agree.

## x86: fused pairs (`ipad-x86-pairs.txt`, iPad Pro M4, one CPU, engine 09963aebb2)

On against QEMU_AOK_NO_PAIRS=1 in the same app, two interleaved rounds: 0.895 (pydict 0.741, shloop 0.835, pystart
0.854; md5 1.004). Checksums agree. A third round was cut off when the iPad locked, and is left out. The eight x86
gates are identical. `x86-tbpairs.py` reads QEMU_AOK_TBCOUNT's file, `x86-pick.py` picks the pairs from it by greedy
simulation (160 pairs: 30% of the dispatches), `ipad-ab.sh` is the interleaved run.

## x86: more fused pairs (`ipad-x86-pairs2-32.txt`, `ipad-x86-pairs2-64.txt`, iPad Pro M4, one CPU, engine c8a3a536bb)

523 pairs against the 229 of 09963aebb2, interleaved in one app with a temporary switch, since removed. 32-bit guest:
new/old 0.917 over the suite (four rounds). 64-bit guest: 0.994, within the noise (three rounds; the fourth hung at
start and was dropped). Sums agree; the eight x86 gates are identical.

## x86: four CPUs (`ipad-x86-smp4-32.txt`, `ipad-x86-smp4-64.txt`, iPad Pro M4, engine c8a3a536bb)

`lws4-guest.sh` runs four copies of each job at once (MTTCG, one pass); `ipad-smp4.sh` is the interleaved run,
`ipad-read.py` its reader, which gives up after 120 s of silence. 523 pairs on/off, three rounds: 32-bit 0.919, 64-bit
0.915. All 24 copies of every job agree in each. The first 32-bit "off" run was about 15% faster than the later two
(a cooler iPad, probably); medians are used, and that round does not show the gain. Re-runs after a hang since 14:38 on 2026-12-03: 40 of 40 starts of the 64-bit machine fine.
