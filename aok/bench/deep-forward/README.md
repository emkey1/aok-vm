# Deep forwarding in stitched bodies (2026-12-17)

The engine's stitches let a body read an operand from a result produced up to
15 bodies back, not only from the body just before it (AOK-Workstation
cff47f180 did this first). The producer's result is copied after its body into
a hold register and kept there until its last reader; the pass checks that the
slot is the same and that no body in between writes it.

| Guest | Hold registers | emkey1/qemu aok-vm |
|---|---|---|
| ARM64, RISC-V (and the shared pass in accel/tcg/aok.c) | x2-x6, x1 / x1-x5, x8 | 10273a04e1 |
| PowerPC | w1-w5 (slow paths save them only when something is held) | 5aa28acebc |
| x86 | x1-x4 (`g+k.d` tokens, two per body) | c2bfa4c017 |

## Correctness

Every guest's gate is identical to the previous build, and deliberate breaks
fail it:

- ARM64: `../stitch-a64/ctl-a64.sh`. RISC-V: `ctl-rv.sh`, `rv-ctl.log`.
- PowerPC: `ppc-dfw.sh`, `ppc-dfw.log`. Three breaks: every shape taken, holds
  swapped, and the slow-path restore dropped. Each hung the guest. The context
  test passed, and Mac OS 9 boots and runs on both test disks.
- x86: `x86-dfw.sh`, `x86-dfw.log`. All eight sets of the x64 gate, 64- and
  32-bit, are identical. Three breaks: no overwrite check, holds swapped, and
  writes never seen. One break panicked the guest kernel; two gave no output.

"RESTORED-DIFFERS" in both logs means the rebuilt binary differs from the first
build only in its header. `otool -t` is identical.

## Speed (MBP5, lws.sh, 19 workloads, five rounds, all sums agree)

Geomeans against the previous build. Below 1 is faster.

| Guest | First run | Order reversed |
|---|---|---|
| ARM64 | 0.926 (`lws-dfwa64.txt`) | 0.969 (`lws-dfwa64r.txt`) |
| RISC-V | 0.936 (`lws-dfwrv.txt`) | 0.927 (`lws-dfwrvr.txt`) |
| x86 (depth 15) | 0.987 (`lws-xdfw.txt`) | |

- **RISC-V:** on MBP5, mixed: md5 and tarx gained the most, and sortu, gz and
  nbody lost a few percent in both runs. On m6 with nothing else running
  (2026-12-18, `m6-rv3.sh`, `lws-rv3-m6*.txt`) it is 0.911 and nothing is
  slower: sortu 0.916, gz 0.907, nbody 1.000. MBP5's losses were its load. The
  new code with the old depth-1 table is 1.008, so the slow paths' register
  saves cost under 1%.
- **x86:** a depth-1 table regrown from the same profiles is 1.001, so the gain
  is the deep forwarding itself.
- **PowerPC** (`ab-pdfw.sh`, `ab-pdfw.log`, the kit's five workloads): 0.975.
  coremark 0.945, nbody 0.961, xz 0.962, awk 0.994, sha256 1.017. The load
  average fell from 19 to 9 during the run.

`queue2.sh` ran the timing one job after another. `dfw-ab.sh` is the first
ARM64 and RISC-V A/B. The table tools are `../stitch-a64/stitch-a64.py`
(`--depth`, `--fwd-stats`) and `../forward/stitch3.py` (`--depth`, for x86).
