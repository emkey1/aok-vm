# Stitched gadgets for the riscv64 guest: 0.939

The arm64 port (`../stitch-a64`) for the riscv64 engine, on the same shared
`aok_gen_stitch()`. Bodies are `f_<g>_body` with `res` set when the next body
forwards; the result goes in x12. Engine 0ca26af5a6 (emkey1/qemu `aok-vm`).

## How (2026-12-05, MBP5)

- Profiles: `../stitch-a64/prof-a64.sh` with `A=riscv64 D=str` on a build
  with the `rv_tbcount` gadget, pairs and stitches off.
- Table: `../stitch-a64/pick-a64.sh` with
  `A=src-st/target/riscv/tcg/aok/shared EXTRA="--maxlen=32 --prefix=aok_gadget_rv_"`:
  1,024 runs, 7,591 bodies, 1,637 forwarding. The engine's
  `target/riscv/tcg/aok/stitch-table.txt`; `genstitch.py stitch-table.txt` there
  writes the gadgets. Trained on the 19 programs it is timed on ("self").

## Correctness (`gates.txt`)

`gates-rv.sh` against `QEMU_AOK=0`: SMP 1 (check, fptest, memtest) and SMP 4
(check, stress), identical; 52,603 stitches in the SMP 1 run. Positive
control (`ctl-rv.sh`, forward operand check removed): the guest hangs until
the watchdog, no output.

## Time (`rvab-mbp5.txt`, `rv-ab.sh`)

`lws`, riscv64 guest, SMP 1, 5 rounds × 2 copies, interleaved; checksums
agree. `base` = engine before stitching, `off` = 0ca26af5a6 with
`QEMU_AOK_STITCH=0`, `st` = 0ca26af5a6. Medians of 10, seconds:

| prog | base | off | st | st/base |
|---|--:|--:|--:|--:|
| awkc | 0.88 | 0.89 | 0.83 | 0.949 |
| coremark | 2.18 | 2.17 | 2.00 | 0.920 |
| findx | 1.19 | 1.20 | 1.12 | 0.933 |
| forkexec | 1.98 | 2.00 | 1.90 | 0.957 |
| grepr | 1.05 | 1.04 | 0.98 | 0.938 |
| gunz | 1.38 | 1.40 | 1.32 | 0.953 |
| gz | 1.38 | 1.41 | 1.32 | 0.957 |
| md5 | 1.17 | 1.17 | 1.11 | 0.949 |
| nbody | 1.38 | 1.44 | 1.35 | 0.982 |
| pipes | 1.29 | 1.31 | 1.23 | 0.950 |
| pydict | 2.87 | 2.90 | 2.80 | 0.979 |
| pysort | 2.41 | 2.41 | 2.30 | 0.956 |
| pystart | 1.35 | 1.40 | 1.31 | 0.967 |
| sha | 1.99 | 2.02 | 1.73 | 0.869 |
| shloop | 2.04 | 2.06 | 1.61 | 0.789 |
| sortu | 1.62 | 1.65 | 1.56 | 0.969 |
| tarx | 1.65 | 1.65 | 1.56 | 0.945 |
| treecopy | 0.52 | 0.53 | 0.49 | 0.942 |
| xzc | 0.66 | 0.68 | 0.63 | 0.955 |

Geomean: **st/base 0.939**, st/off 0.927, off/base 1.013. Each copy alone:
0.942, 0.935. `off` being 1.3% slower than `base` is unexplained: the
off path differs only by the profiling hook's test. The run's first minutes
overlapped an Xcode package install on MBP5 (`rvab-load.txt`: load 5 at
the start, 2-4 after), which the interleaving spreads over all three.

A smaller gain than arm64's 0.908: the riscv64 engine already fuses more
pairs per block, so a stitch removes fewer dispatches.
