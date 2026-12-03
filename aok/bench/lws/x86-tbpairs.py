#!/usr/bin/env python3
# tbpairs.py TBCOUNT-FILE NM-OUTPUT [N] -- from QEMU_AOK_TBCOUNT's file ("entries pc gadget..." per TB, the
# gadgets as addresses after a "base" line with ppc_lookup's): the gadgets executed most, and the adjacent pairs,
# each with its share; a pair the engine already fuses (an aok_gadget_x86_f2_A__B in NM-OUTPUT, `nm` of the
# binary) is marked "fused".
import sys, collections
syms = {}
for l in open(sys.argv[2]):
    w = l.split()
    if len(w) == 3 and w[2].lstrip('_').startswith('aok_gadget_x86_'):
        syms[int(w[0], 16)] = w[2].lstrip('_')[len('aok_gadget_x86_'):]
look = next(a for a, n in syms.items() if n == 'lookup')
slide = None
def name(x):
    return syms.get(int(x, 16) - slide, '?' + x)
g = collections.Counter(); p = collections.Counter(); total = 0; tbs = collections.Counter()
for line in open(sys.argv[1]):
    w = line.split()
    if w and w[0] == 'base':
        slide = int(w[1], 16) - look; continue
    if len(w) < 3:
        continue
    n = int(w[0]); seq = [name(x) for x in w[2:]]
    tbs[w[1]] += n
    for x in seq:
        g[x] += n; total += n
    for a, b in zip(seq, seq[1:]):
        p[(a, b)] += n
fused = set()
for n in syms.values():
    if n.startswith('f2_'):
        a, _, b = n[3:].partition('__')
        fused.add((a, b))
top = int(sys.argv[3]) if len(sys.argv) > 3 else 40
print(f"gadgets executed {total:,}, TB entries {sum(tbs.values()):,}, mean gadgets/entry {total / max(1, sum(tbs.values())):.1f}")
print("-- gadgets")
for x, n in g.most_common(top):
    print(f"{n:14,} {100 * n / total:5.1f}%  {x}")
print("-- pairs (share of gadgets executed)")
for (a, b), n in p.most_common(top * 2):
    print(f"{n:14,} {100 * n / total:5.1f}%  {a} -> {b}{'   fused' if (a, b) in fused else ''}")
