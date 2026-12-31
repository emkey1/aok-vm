# Which instructions trap on which PowerPC models

`models.py QEMU-SYSTEM-PPC` (a macOS build of the engine, beside its `pc-bios`; 15 s) runs a bare-metal guest on 18
models: each of 30 instructions once in supervisor and once in user mode, the exception vector taken stored for each.
Every model runs with the gadgets and with `QEMU_AOK=0`, and the two must agree. Two controls: `add` runs, and the word
0 traps. Exits 1 if anything differs; `-v` shows the registers of a guest that did not finish.

| 2026-12-31 | before | emkey1/qemu 57752c470b |
|---|---|---|
| 603, 603e, 604, 604e, 750, 750cl, 750fx, e500mc | fsqrt, fsqrts ran | same as TCG |
| g2, e300c3 | and frsqrte | same |
| e500v1, e500v2 | and fadd, fres, fsel, stfiwx, mftb, mftbu | same |
| 7400, 7410, 7447a, 7450, 7455, 7457 | same as TCG | same |

What TCG does is taken as right; no hardware was asked. `-cpu 755` ends QEMU 11.1.5 itself with an assertion
(`_spr_register`; Homebrew's stock 11.1.2 too), so it is not in the list.
