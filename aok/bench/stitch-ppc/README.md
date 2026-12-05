# Stitched gadgets for the PowerPC guest: 0.928 of the host cycles

The shared stitch pass for the PowerPC engine (emkey1/qemu `aok-vm` 4f3af25316). Unlike arm64 and
riscv64, the PowerPC gadgets have no shared body macros, so `genstitch.py` writes the middle bodies
out from gadgets.S's own macros: the integer ALU ops, li, cr0, the compares, and the loads and
stores with their own slow paths. **The last gadget of a stitch can be any gadget**: the stitch
branches into that gadget's own code with `_ip` at its operands. Forwarding goes through w15.

## How (2026-12-05, MBP5)

- `prof-ppc.sh`: `QEMU_AOK_TBCOUNT` profiles (now with operands) on the PowerPC-only build
  (`pp-make.sh`), pairs and stitches off: the kit's Linux with no workload (boot), coremark,
  nbody, xz, sha256, awk, check, memtest, one per boot; and Mac OS 9.2.2 booting 120 s
  (`../../bench-pm/i3/os9-try.sh`, ended by QMP so the profile is written).
- `pick-ppc.sh` → `stitch-ppc.py` (`../stitch-a64/stitch-a64.py` with `--any-last`), with the
  middles described by `genstitch.py --desc`: 1,024 runs, 8,642 bodies, 1,395 forwarding. The
  stitches close on bc_t 259, bc_f 204, blr 79, b 78, bl 76, bdnz 67 times, and others.
- The table is trained on what it is timed on (kit workloads) plus Mac OS 9's boot.

## Correctness (`gates.txt`, `gates-ppc.sh`, `ctl-ppc.sh`)

Kit transcripts 166 lines identical, tlbfold twelve at once, vectest, the single-precision FP
stress and ctxtest, all against TCG. Mac OS 9 reaches the Finder. Positive control (forward
check removed): the kit's guest hangs.

## Time (`ab-ppc-mbp5.txt`, `ab-ppc.sh`)

Host cycles per workload (cycwrap), kit Linux, `-cpu g4`, 5 rounds interleaved. `base` = engine
0ca26af5a6, `off` = 4f3af25316 with `QEMU_AOK_STITCH=0`, `st` = 4f3af25316. Medians, 10⁹ cycles:

| workload | base | off | st | st/base |
|---|--:|--:|--:|--:|
| awk | 3.38 | 3.42 | 3.35 | 0.991 |
| coremark | 4.15 | 4.13 | 3.85 | 0.928 |
| nbody | 15.80 | 15.82 | 15.68 | 0.992 |
| sha256 | 2.79 | 2.77 | 2.27 | 0.813 |
| xz | 4.96 | 4.97 | 4.60 | 0.927 |

Geomean: **st/base 0.928**, off/base 1.001, st/off 0.927. The first round ran at load 6-13
(the control's runs had just been stopped); later rounds at 2-4. nbody is floating point, which
has no bodies. Not timed: Mac OS 9 and Tiger themselves (Xbench needs clicks).
