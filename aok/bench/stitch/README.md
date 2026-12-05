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

## Prototype, timed (2026-12-05)

Built as engine commit 4db7588274 (branch `stitch-proto`, not pushed;
`stitch-proto.patch` here). `genstitch.py` turns the two 1,024-run tables into
1,332 gadgets (2,048 entries, 10,165 bodies, +2.1 MB binary); a pass in
`translate-x86.c` replaces runs after translation and closes up the stream.
`QEMU_AOK_STITCH=1` uses the table chosen from all 19 programs, `=2` the table
chosen from 10 of them, `=9` pairs only through the pass. All eight x86 gates
are identical with `=1`.

Timed on MBP5 (quiet, load under 2), 19 programs x 5 runs, `st-ab.sh`,
full output `stab-mbp5.txt`. Geomean time against base:

| | off | pass (pairs) | all | half |
|---|--:|--:|--:|--:|
| 19 programs | 1.000 | 0.999 | 0.934 | 0.944 |

- `off` and `pass` match base, so the pass itself reproduces the pairs.
- Best: shloop 0.71 (all) / 0.65 (half), findx 0.86, treecopy 0.86, grepr 0.88.
- The half table on the 9 programs it never saw: coremark 0.975, forkexec
  0.947, gunz 1.016, pipes 0.942, pysort 0.987, sha 0.987, sortu 0.951,
  treecopy 0.880, md5 1.192; geomean 0.96 without md5.
- **md5 is 19% slower and tarx 7% slower with either table** (tarx's time is
  md5sum too). Not the table: it is something the stitching does to
  md5sum's hot loop. Unexplained; must be found before this goes anywhere.

## The md5 regression (2026-12-05)

Caused by the two longest stitches, 250 and 232 gadgets, which cover md5's
unrolled loop. md5 alone on MBP5 (`md5-ab.sh`), against base 0.99 s:

| stitches allowed | full table | at most 16 | 32 | 48 | 64 | 128 |
|---|--:|--:|--:|--:|--:|--:|
| md5 | 1.18 | 0.98 | 0.99 | 0.99 | 1.01 | 1.01 |

Cutting those runs into 32-, 64- or 128-gadget chunks left md5 just as slow
(1.17), so the length of a stitch is not the cause; stitching that loop at
all is. The stitched code runs the same instructions as the pairs, minus
the dispatches. Instruments' CPU Bottlenecks mode on the guest CPU thread
(`md5-ctr.sh`, `ctr-sum.py`):

| | useful | processing | delivery | discarded |
|---|--:|--:|--:|--:|
| base | 29.6% | 64.1% | 2.7% | 3.5% |
| full table | 23.1% | 72.7% | 1.9% | 2.3% |
| at most 32 | 29.7% | 65.1% | 2.3% | 2.8% |

Not mispredictions (discarded fell): the back end waits on data longer.
md5 is one serial chain through guest registers held in memory
(`str [x20, x8]` then `ldr [x20, x9]`). Likely explanation, not proven by a
specific counter: the CPU learns store-to-load pairs per instruction address,
and shared gadgets repeat a few addresses, while the stitched loop has about
1,000 unique ones it never learns. So a stitch helps where the hot code is
small or branchy, and hurts in long straight-line dependency chains.

Full suite, 3 rounds (`cap-ab.sh`, `cap-mbp5.txt`), geomean against base:

| full table | at most 16 | at most 32 | at most 64 |
|--:|--:|--:|--:|
| 0.934 | 0.925 | **0.920** | 0.918 |

At most 32: no program slower than base (md5 0.99, tarx 0.94); shloop 0.71,
findx 0.85, grepr 0.87, awkc 0.89. At 64, md5 is 1.03. The engine now caps
at 32 by default (engine 0ddcc992ba on `stitch-proto`, `stitch-cap32.patch`).
