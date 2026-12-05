# Forwarding between stitched bodies, and flag-free ALU gadgets

Engine commit 94248459bb (emkey1/qemu `aok-vm`). Both ideas come from
AOK-Workstation's JIT (stitch forwarding, 1bc8b4f82).

## Forwarding: on by default

A stitched body takes one operand from the previous body's result register,
through x15, instead of reloading it from cpu state. Table tokens `g+k`
mean "operand word k of gadget g comes from the previous gadget's output".
The stitch pass checks the stream really has that shape (`x86_st_c[]`)
before using a forwarding entry. `QEMU_AOK_X86_NOFW=1` drops those entries.

Table: 1,024 entries, 857 forwarding bodies, chosen by `stitch3.py` from
whole-stream profiles (`QEMU_AOK_TBCOUNT_WORDS=1`), 32-gadget cap.

lws suite, MBP5, x86_64, SMP 1, 5 rounds interleaved (`fw2-ab.sh`,
results `fw2-mbp5.txt`). Medians, geomean of ratios:

| | geomean | worst program |
|---|---|---|
| fw0 (same table, no forwarding shapes) / old | 1.003 | coremark 1.020 |
| fw / old | 0.986 | pystart 1.011 |
| **fw / fw0 (forwarding alone)** | **0.983** | tarx 1.007 |

Every checksum is identical across the three engines. The first attempt
was spoiled by MBP5 sleeping mid-run; this run ran under `caffeinate -ims`.

Gates (`gate-fw.txt`): all eight IDENTICAL against the reference. Control:
with the operand check disabled, x86test 64/32 and g1 fail (no output), so
the gates do see a wrong forward.

## Flag-free ALU gadgets: off (`QEMU_AOK_X86_NF=1`)

add/sub/and/or/xor (rr, ri, rm; 32/64-bit) without flag setup where
`flags_dead()` says nothing reads the flags. Gates pass (`gate-nf.txt`);
a deliberately broken add fails them.

- No pairs, no stitches: 3.2% faster.
- With pairs and stitches rechosen for the new gadgets: 1.010, no gain.
  Pairs and stitches already elide most of the work these save.

Kept in the engine, off by default, for re-measurement on other CPUs.
