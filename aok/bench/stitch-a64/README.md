# Stitched gadgets for the arm64 guest: 0.908

The x86 engine's stitching (`../stitch`, `../forward`) ported to the arm64
engine: a stitch is the bodies of a run of gadgets, falling through, with one
dispatch at the end. Bodies that read the previous body's result take it from
x12/x17 (the pairs' `+n`/`+m` shapes) instead of `cpu_state`. Engine
4c82db9eef (emkey1/qemu `aok-vm`).

## How (2026-12-05, MBP5)

- `prof-a64.sh`: `QEMU_AOK_TBCOUNT` profiles of the 19 `lws` programs, one per
  boot, pairs and stitches off, plus a boot-only profile.
- `pick-a64.sh` → `stitch-a64.py NM PAIRS_H HOST_H PROFILES --boot= --dump=1024:OUT --maxlen=32`:
  the 1,024 runs that save the most dispatches, cut into runs of at most 32
  gadgets. This is the engine's `target/arm/tcg/aok/stitch-table.txt`
  (7,371 bodies, 1,535 forwarding); `genstitch.py` there writes the gadgets.
- The table is trained on the same 19 programs it is timed on: this is the
  "self" figure. `../stitch/loo19.txt` shows unseen x86 programs keep about
  half of it.

## Correctness (`gates.txt`, `gates-a64.sh`)

Against `QEMU_AOK=0` (QEMU's own translator): SMP 1, SMP 4, `-cpu max`,
`virt,virtualization=on,gic-version=3` and the SIMD test, all IDENTICAL.
The SMP 1 run made 32,949 stitches (149,810 gadgets) and 140,190 pairs.

Positive control (`ctl-a64.sh`): the engine with the forwarding operand check
removed (`if (0 && f && aok_op_slot(`) gives no output at all, so the gates
can see a wrong forward.

## Time (`a64ab-mbp5.txt`, `a64-ab.sh`)

`lws` suite, arm64 guest, SMP 1, 5 rounds × 2 copies, interleaved; all
checksums agree. `base` = engine 94248459bb, `off` = 4c82db9eef with
`QEMU_AOK_STITCH=0`, `st` = 4c82db9eef. Medians of 10, seconds:

| prog | base | off | st | st/base |
|---|--:|--:|--:|--:|
| awkc | 1.31 | 1.31 | 1.24 | 0.947 |
| coremark | 2.03 | 2.01 | 1.77 | 0.869 |
| findx | 1.77 | 1.76 | 1.64 | 0.929 |
| forkexec | 3.29 | 3.29 | 3.18 | 0.967 |
| grepr | 1.61 | 1.63 | 1.44 | 0.894 |
| gunz | 1.91 | 1.90 | 1.73 | 0.906 |
| gz | 1.94 | 1.94 | 1.79 | 0.923 |
| md5 | 1.50 | 1.49 | 1.15 | 0.764 |
| nbody | 2.10 | 2.11 | 2.09 | 0.995 |
| pipes | 2.12 | 2.11 | 2.04 | 0.965 |
| pydict | 4.09 | 4.08 | 3.96 | 0.968 |
| pysort | 3.41 | 3.40 | 3.28 | 0.962 |
| pystart | 1.99 | 2.00 | 1.92 | 0.962 |
| sha | 1.95 | 1.94 | 1.63 | 0.836 |
| shloop | 2.77 | 2.75 | 2.20 | 0.794 |
| sortu | 2.19 | 2.21 | 2.08 | 0.950 |
| tarx | 2.16 | 2.15 | 1.78 | 0.824 |
| treecopy | 0.93 | 0.93 | 0.87 | 0.935 |
| xzc | 0.96 | 0.96 | 0.87 | 0.906 |

Geomean: **st/base 0.908**, off/base 0.999, st/off 0.909. Each copy alone
gives the same (0.910, 0.909). Every program is faster; nbody (floating
point, no bodies) least.
