#!/usr/bin/env python3
# tbleft.py TBCOUNT NM-OLD NM-NEW [N] -- replays greedy left-to-right pair fusion (the pairs in NM-NEW) over each
# TB's recorded gadgets (named with NM-OLD, the binary that recorded them) and ranks the adjacent pairs left
# unfused, by dynamic count; and the dispatches saved and left.
import sys, collections
def syms(f):
    d = {}
    for l in open(f):
        w = l.split()
        if len(w) == 3 and w[2].lstrip('_').startswith('aok_gadget_ppc_'):
            d[int(w[0], 16)] = w[2].lstrip('_')[15:]
    return d
old = syms(sys.argv[2]); look = next(a for a, n in old.items() if n == 'lookup')
fused = set()
for n in syms(sys.argv[3]).values():
    if n.startswith('f2_'):
        a, _, b = n[3:].partition('__'); fused.add((a, b))
left = collections.Counter(); tot = 0; disp = 0; slide = 0
for line in open(sys.argv[1]):
    w = line.split()
    if w[0] == 'base':
        slide = int(w[1], 16) - look; continue
    n = int(w[0]); seq = [old.get(int(x, 16) - slide, '?') for x in w[2:]]
    tot += n * len(seq); i = 0; d = 0
    while i < len(seq):
        if i + 1 < len(seq) and (seq[i], seq[i + 1]) in fused:
            i += 2
        else:
            if i + 1 < len(seq):
                left[(seq[i], seq[i + 1])] += n
            i += 1
        d += 1
    disp += n * d
print(f'gadgets {tot:,}, dispatches after fusion {disp:,} ({100 * disp / tot:.1f}%)')
for (a, b), c in left.most_common(int(sys.argv[4]) if len(sys.argv) > 4 else 60):
    print(f'{c:14,} {100 * c / tot:5.2f}%  {a} -> {b}')
