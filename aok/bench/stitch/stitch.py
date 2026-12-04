#!/usr/bin/env python3
# stitch.py nm.txt tbc.txt pairs.txt genpairs_dir: AOK VM x86 version of
# AOK-Workstation's tools/jitprof-stitch.py (one profile: ceiling and self tables).
import sys, collections, importlib.util
nmf, pairsf, gpdir = sys.argv[1:4]; files = [a for a in sys.argv[4:] if not a.startswith('--')]
spec = importlib.util.spec_from_file_location('gp', gpdir + '/genpairs.py'); gp = importlib.util.module_from_spec(spec); spec.loader.exec_module(gp)
sym = {}
for l in open(nmf):
    p = l.split()
    if len(p) == 3 and p[1] in 'Tt': sym[int(p[0], 16)] = p[2].lstrip('_')
look = [a for a, n in sym.items() if n == 'aok_gadget_x86_lookup'][0]
slide = 0
def name(a):
    n = sym.get(a - slide)
    if n is None: return None
    for p in ('aok_gadget_x86_', 'aok_gadget_'):
        if n.startswith(p): return n[len(p):]
    return n
P = set(tuple(l.split()) for l in open(pairsf) if l.strip() and l[0] != '#')
mid_c = {}; end_c = {}
def middle(g):
    if g not in mid_c: mid_c[g] = gp.ok(g, True)
    return mid_c[g]
def ender(g):
    if g not in end_c: end_c[g] = gp.ok(g, False)
    return end_c[g]

def load(path):
    global slide
    f = open(path); slide = int(f.readline().split()[1], 16) - look
    blocks = []
    for line in f:
        w = line.split()
        if len(w) < 2: continue
        n = int(w[0]); words = [int(x, 16) for x in w[2:]]
        seq = [name(words[j + 1]) for j, x in enumerate(words)
               if x == 0xffffffffffffffff and j + 1 < len(words) and name(words[j + 1]) is not None]
        if n and seq: blocks.append((n, seq))
    return blocks
def pairmarks(seq):
    fused = [False] * len(seq); i = 0
    while i + 1 < len(seq):
        if (seq[i], seq[i + 1]) in P: fused[i + 1] = True; i += 2
        else: i += 1
    return fused
def runs(seq):
    out = []; i = 0
    while i < len(seq):
        if not middle(seq[i]): i += 1; continue
        j = i
        while j < len(seq) and middle(seq[j]): j += 1
        if j < len(seq) and ender(seq[j]): j += 1
        out.append((i, j)); i = j
    return out
BOOT = collections.Counter()
bootf = [a[7:] for a in sys.argv if a.startswith('--boot=')]
if bootf:
    for n, seq in load(bootf[0]): BOOT[tuple(seq)] += n
def loadsub(path):
    c = collections.Counter()
    for n, seq in load(path): c[tuple(seq)] += n
    out = []
    for seq, n in c.items():
        n -= BOOT.get(seq, 0)
        if n > 0: out.append((n, list(seq)))
    return out
ST = {}
for path in files:
    tag = path.split('/')[-1].rsplit('.', 1)[0]
    none = pairs = ceil = 0; sav = collections.Counter(); R = []
    for n, seq in loadsub(path):
        fm = pairmarks(seq); none += n * len(seq); pairs += n * sum(1 for x in fm if not x)
        for a, b in runs(seq):
            if b - a < 2: continue
            key = tuple(seq[a:b]); pd = sum(1 for k in range(a, b) if not (k > a and fm[k]))
            ceil += n * (pd - 1); sav[key] += n * (pd - 1); R.append(None)
            R[-1] = (n, key, pd, fm[a:b])
    ST[tag] = dict(none=none, pairs=pairs, ceil=pairs - ceil, sav=sav, R=R)
def table(train, k):
    sc = collections.Counter()
    for t in train:
        for key, v in ST[t]['sav'].items(): sc[key] += v / ST[t]['none']
    return set(x for x, _ in sc.most_common(k))
FRAG = '--frag' in sys.argv
def score(t, tab):
    st = ST[t]; d = st['pairs']
    byf = collections.defaultdict(list)
    if FRAG:
        for x in tab: byf[x[0]].append(x)
    for n, key, pd, fm in st['R']:
        if key in tab: d -= n * (pd - 1); continue
        if not FRAG: continue
        inside = [False] * len(key); pieces = 0; i = 0
        while i < len(key):
            best = 0
            for c in byf.get(key[i], ()):
                if len(c) > best and key[i:i + len(c)] == c: best = len(c)
            if best >= 2:
                for k in range(i, i + best): inside[k] = True
                pieces += 1; i += best
            else: i += 1
        if pieces:
            nd = pieces + sum(1 for k in range(len(key)) if not inside[k] and not (fm[k] and k > 0 and not inside[k - 1]))
            d -= n * (pd - nd)
    return d
pct = lambda t, d: 100 * (1 - d / ST[t]['none'])
KS = (64, 256, 1024, 4096); tags = sorted(ST)
full = {k: table(tags, k) for k in KS}
print('%% of unfused dispatches removed. self = table from all 19; loo = from the other 18')
print('%-9s %6s %6s %6s' % ('program', 'Mdisp', 'pairs', 'ceil') + ''.join(' | K=%-4d self  loo' % k for k in KS))
agg = collections.defaultdict(list)
for t in tags:
    st = ST[t]; o = [x for x in tags if x != t]
    line = '%-9s %6.0f %5.1f%% %5.1f%%' % (t, st['none'] / 1e6, pct(t, st['pairs']), pct(t, st['ceil']))
    agg['pairs'].append(pct(t, st['pairs'])); agg['ceil'].append(pct(t, st['ceil']))
    for k in KS:
        s = pct(t, score(t, full[k])); l = pct(t, score(t, table(o, k)))
        agg['s%d' % k].append(s); agg['l%d' % k].append(l)
        line += ' |       %5.1f %5.1f' % (s, l)
    print(line)
m = lambda k: sum(agg[k]) / len(agg[k])
print('%-9s %6s %5.1f%% %5.1f%%' % ('mean', '', m('pairs'), m('ceil')) + ''.join(' |       %5.1f %5.1f' % (m('s%d' % k), m('l%d' % k)) for k in KS))
for k in KS:
    L = [len(x) for x in full[k]]; print('K=%d: mean length %.1f, longest %d, total gadget bodies %d' % (k, sum(L) / len(L), max(L), sum(L)))
