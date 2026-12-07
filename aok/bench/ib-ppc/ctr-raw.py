import re, sys, collections
d = open(sys.argv[1]).read(); names = {}; tot = collections.defaultdict(lambda: [0]*4); cur = None; vals = {}
for m in re.finditer(r'<thread id="(\d+)" fmt="([^"]*)"|<thread ref="(\d+)"/>|<uint64-array id="(\d+)" fmt="[^"]*">([\d ]+)</uint64-array>|<uint64-array ref="(\d+)"/>', d):
    if m.group(1): names[m.group(1)] = m.group(2).split(' (')[0]; cur = m.group(1)
    elif m.group(3): cur = m.group(3)
    else:
        if m.group(4): vals[m.group(4)] = list(map(int, m.group(5).split()))
        v = vals[m.group(4) or m.group(6)]
        for i in range(4): tot[cur][i] += v[i]
for t, v in sorted(tot.items(), key=lambda kv: -sum(kv[1]))[:3]:
    s = sum(v) or 1
    print(f"{names.get(t, t)[:20]:20} " + "  ".join(f"m{i} {100*x/s:5.1f}%" for i, x in enumerate(v)) + f"  sum {s}")
