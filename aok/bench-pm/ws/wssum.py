#!/usr/bin/env python3
# wssum.py RESULTS.txt -- ws.sh's "round engine env test value..." lines: per test, each variant's times and median,
# and the median ratio of each variant to the first; then whether every "sum" (output checksum) agrees across runs.
import sys, statistics, collections
t = collections.defaultdict(lambda: collections.defaultdict(list))
sums = collections.defaultdict(set)
order = []
for l in open(sys.argv[1]):
    w = l.split()
    if len(w) < 5 or not w[0].isdigit():
        continue
    v = w[1] + ':' + w[2]
    if v not in order:
        order.append(v)
    if w[3] == 'sum':
        sums[w[4]].add(' '.join(w[5:]))
        continue
    try:
        t[w[3]][v].append(float(w[4]))
    except ValueError:
        pass
base = order[0]
print('test        ' + ''.join(f'{v[:28]:>32}' for v in order) + '   ratio')
geo = collections.defaultdict(list)
for name, d in t.items():
    if name == 'size':
        continue
    cells = []
    for v in order:
        xs = d.get(v, [])
        cells.append(f"{(' '.join(f'{x:.2f}' for x in xs) + ' | ' + (f'{statistics.median(xs):.2f}' if xs else '-')):>32}")
    r = ''
    for v in order[1:]:
        if d.get(v) and d.get(base):
            q = statistics.median(d[v]) / statistics.median(d[base]); geo[v].append(q); r += f' {q:.3f}'
    print(f'{name:12}' + ''.join(cells) + r)
for v, qs in geo.items():
    print(f'geomean {v} / {base}: {statistics.geometric_mean(qs):.3f} over {len(qs)} tests')
bad = {k: s for k, s in sums.items() if len(s) != 1}
print('sums: ' + ('all agree (' + ', '.join(sorted(sums)) + ')' if not bad and sums else f'DIFFER {bad}' if bad else 'none'))
