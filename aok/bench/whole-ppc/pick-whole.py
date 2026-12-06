#!/usr/bin/env python3
"""pick-whole.py nm.txt genblock.py K OUT PROFILE... -- the whole-block table.

From QEMU_AOK_TBCOUNT profiles (taken with QEMU_AOK_STITCH=0, so that each step
is a gadget and its operands as the translator emits them), every run of steps
genblock.py can compile (its KIND middles, each with exactly its operand words)
together with the step after it (the last gadget, any at all). Each run is
scored by the dispatches it saves, len - 1 per execution, as a share of its
profile's dispatches, so that each profile counts the same; the K best go to
OUT, a line each, best first. --maxmid=N splits longer runs (default 96).
"""
import sys, collections, importlib.util
nmf, gbf, K, out = sys.argv[1], sys.argv[2], int(sys.argv[3]), sys.argv[4]
profs = [a for a in sys.argv[5:] if not a.startswith('--')]
MAXMID = int(next((a[9:] for a in sys.argv if a.startswith('--maxmid=')), '96'))
spec = importlib.util.spec_from_file_location('gb', gbf)
gb = importlib.util.module_from_spec(spec); spec.loader.exec_module(gb)
sym = {}
for l in open(nmf):
    p = l.split()
    if len(p) == 3 and p[1] in 'Tt' and p[2].lstrip('_').startswith('aok_gadget_ppc_'):
        sym[int(p[0], 16)] = p[2].lstrip('_')[len('aok_gadget_ppc_'):]
look = [a for a, n in sym.items() if n == 'lookup'][0]
SEP = 0xffffffffffffffff

score = collections.Counter()
stats = []
for pf in profs:
    f = open(pf)
    slide = int(f.readline().split()[1], 16) - look
    runs = collections.Counter(); tot = 0
    for line in f:
        w = line.split()
        if len(w) < 2:
            continue
        n = int(w[0]); words = [int(x, 16) for x in w[2:]]
        steps = []; j = 0
        while j < len(words):
            x = words[j]
            if x == SEP and j + 1 < len(words) and (words[j + 1] - slide) in sym:
                steps.append((sym[words[j + 1] - slide], [])); j += 2
            else:
                if steps:
                    steps[-1][1].append(x)
                j += 1
        tot += n * len(steps)
        i = 0
        while i < len(steps):
            j = i
            while j < len(steps) and j - i < MAXMID and steps[j][0] in gb.KIND and \
                    len(steps[j][1]) == gb.KIND[steps[j][0]][1]:
                j += 1
            if j > i and j < len(steps):
                key = tuple((g, tuple(o)) for g, o in steps[i:j]) + (steps[j][0],)
                runs[key] += n
                i = j + 1
            else:
                i = max(j, i + 1)
    for key, n in runs.items():
        score[key] += n * (len(key) - 1) / tot
    stats.append((pf, tot, sum(n * (len(k) - 1) for k, n in runs.items()) / tot))
top = score.most_common(K)
with open(out, 'w') as o:
    for key, v in top:
        o.write(' '.join(f'{g}:' + ','.join(f'{x:x}' for x in ops) for g, ops in key[:-1]) + ' ' + key[-1] + '\n')
for pf, tot, ceil in stats:
    print(f'{pf}: {tot / 1e9:.2f}G dispatches; every run: {100 * ceil:.1f}% of them saved')
got = sum(v for _, v in top) / len(profs)
print(f'{len(score)} runs; the top {K}: {100 * got:.1f}% saved on average; mean length '
      f'{sum(len(k) for k, _ in top) / max(1, len(top)):.1f}')
