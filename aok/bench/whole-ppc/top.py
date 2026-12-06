# top.py nm.txt prof.txt [N]: hottest TBs by gadget dispatches, named; and
# coverage when identical streams (by gadget names + middle operands) merge.
import sys, collections
nmf, pf = sys.argv[1:3]; N = int(sys.argv[3]) if len(sys.argv) > 3 else 20
sym = {}
for l in open(nmf):
    p = l.split()
    if len(p) == 3 and p[1] in 'Tt': sym[int(p[0], 16)] = p[2].lstrip('_').replace('aok_gadget_ppc_', '')
look = [a for a, n in sym.items() if n == 'lookup'][0]
f = open(pf); slide = int(f.readline().split()[1], 16) - look
rows = []; merged = collections.Counter(); lens = collections.Counter()
for l in f:
    w = l.split()
    if len(w) < 2: continue
    n = int(w[0]); words = [int(x, 16) for x in w[2:]]
    steps = []; cur = None
    for j, x in enumerate(words):
        if x == 0xffffffffffffffff:
            cur = None
            if j + 1 < len(words):
                cur = [sym.get(words[j + 1] - slide, '?%x' % words[j + 1]), []]; steps.append(cur)
        elif cur is not None and words[j - 1] != 0xffffffffffffffff:
            cur[1].append(x)
    if not steps: continue
    key = tuple((g, tuple(o)) for g, o in steps[:-1]) + ((steps[-1][0],),)
    merged[key] += n * len(steps); lens[key] = len(steps)
    rows.append((n * len(steps), n, w[1], steps))
rows.sort(key=lambda r: -r[0]); tot = sum(r[0] for r in rows)
print('TBs', len(rows), 'distinct streams', len(merged))
acc = 0
for k, (key, d) in enumerate(merged.most_common(), 1):
    acc += d
    if k in (10, 50, 100, 500, 1000, 5000): print('merged top %5d: %.1f%%' % (k, 100 * acc / tot))
L = [lens[k] for k, _ in merged.most_common(500)]
print('top-500 streams: mean gadgets %.1f, max %d' % (sum(L) / len(L), max(L)))
for d, n, pc, steps in rows[:N]:
    print('%5.2f%% n=%d pc=%s %d gadgets: %s' % (100 * d / tot, n, pc, len(steps), ' '.join(g for g, _ in steps)))
