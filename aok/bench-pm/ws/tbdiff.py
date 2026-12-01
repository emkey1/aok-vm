#!/usr/bin/env python3
# tbdiff.py A B [N] -- two QEMU_AOK_TBCOUNT files: gadgets executed per TB pc in each, and the pcs that grew most
# from A to B (B - A), with the first gadgets of the TB.
import sys, collections
def load(f):
    d = collections.Counter(); first = {}
    for l in open(f):
        w = l.split()
        if w[0] == 'base' or len(w) < 3:
            continue
        n = int(w[0]); d[w[1]] += n * (len(w) - 2); first[w[1]] = len(w) - 2
    return d, first
a, _ = load(sys.argv[1]); b, fb = load(sys.argv[2])
ta, tb = sum(a.values()), sum(b.values())
print(f'A {ta:,}  B {tb:,}  B-A {tb - ta:,}')
diff = {k: b[k] - a.get(k, 0) for k in b}
for k, v in sorted(diff.items(), key=lambda x: -x[1])[:int(sys.argv[3]) if len(sys.argv) > 3 else 30]:
    print(f'{v:14,} {100 * v / (tb - ta):5.1f}%  pc {k}  A {a.get(k, 0):,}  B {b[k]:,}  ({fb[k]} gadgets/entry)')
