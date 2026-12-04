# Stitched gadgets for x86: would a built-in table carry to other programs?

AOK-Workstation's idea (its docs/TODO.md, 2026-12-04; `tools/jitprof-stitch.py`):
a stitched gadget is a run of gadgets' bodies with one dispatch at the end,
keyed on the gadget sequence (operands stay in the stream), chosen from
profiles and assembled into the app. This is the same count for AOK VM's x86
engine, using the bodies `genpairs.py` can already build.

## How (2026-12-04, M4 Mac mini, engine c8a3a536bb + `../hotregs/tbcount-operands.diff`)

- `m4-stitch.sh`: the `lws` suite, x86-64, one CPU, one pass, **one program per
  boot**, each with `QEMU_AOK_TBCOUNT`. All 19 checksums written.
- `m4-boot.sh`: the same with only `true`, a boot-only profile. Every profile
  has the boot and the suite's gzip setup; `--boot=` subtracts it, per gadget
  sequence (guest addresses move between boots).
- `stitch.py NM PAIRS.txt GENPAIRS_DIR PROFILE... --boot=boot.txt --frag`:
  per program, the dispatches with no fusion; with the pairs as the engine fuses
  them (first fit, `pairs.txt`); with every fusable run stitched (the ceiling);
  and with a table of the K runs that save the most, chosen from all 19
  (`self`) or from the other 18 (`loo`). `--frag` also matches table entries as
  pieces of longer runs.

## Result (`loo19.txt`): share of dispatches removed

Mean over 17 programs (md5 and tarx left out: their time is md5sum, which other
programs also run, so they are not unseen):

| | pairs | ceiling | K=64 | K=256 | K=1024 | K=4096 |
|---|--:|--:|--:|--:|--:|--:|
| self | 28.7% | 69.2% | 41.8 | 51.1 | 62.1 | 68.2 |
| loo (program not in the training) | | | 33.0 | 37.5 | 46.2 | 53.5 |

- Unseen programs keep about half of what a self-trained table gives. sha256
  (48% loo vs 92% self), xz (31 vs 70), gzip (37 vs 71), coremark (42 vs 70)
  get little; the busybox shell, find, sort and Python get most of it.
  nbody is floating point, which has no bodies yet: 11% at best.
- Size: K=1024 is 8,219 gadget bodies (about 0.5 MB at a typical ~15-instruction
  body); K=4096 is 28,873.
- What it might be worth: the pairs removed 30% of dispatches for about 10%
  less time. K=1024 on unseen code leaves 54% of dispatches instead of 71%, so
  very roughly 6-8% less time; for programs in the training set, about twice that.
- Note the pair list was itself chosen from this suite, so "pairs" is a self
  figure too.

Not built. The hot-registers prototype (`../hotregs`) says values held in
registers across a stitched run would add nothing on the M4, so a stitch is
worth only the dispatches it removes.
