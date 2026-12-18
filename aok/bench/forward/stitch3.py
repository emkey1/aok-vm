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
SHAPES = '--no-shape' not in sys.argv
# --depth=D: a word may come from up to D bodies back ("g+k.d"), from the body that wrote its register last in
# the TB, when that body's result is that register's (genpairs.py's out_info, writes_of); two words a body.
DEPTH = int(next((a[8:] for a in sys.argv if a.startswith('--depth=')), '1'))
_wc = {}
def WR(g):
    if g not in _wc: _wc[g] = gp.writes_of(g)
    return _wc[g]
RSP = 4 * 8                     # AOK_X86_ENV_RSP (aok-i386-asm.h: regs[] is at env's start)
def writes(g, ops, slot):
    w = WR(g)
    if w & 0x80: return True
    if w & 0x40 and slot == RSP: return True
    return any(w >> k & 1 and k < len(ops) and ops[k] == slot for k in range(5))
_oc = {}; _ic = {}
def OUT(g):
    if g not in _oc: _oc[g] = gp.out_info(g)
    return _oc[g]
def FWIN(g):
    if g not in _ic: _ic[g] = gp.fw_in(g)
    return _ic[g]
def middle(g):
    if g not in mid_c: mid_c[g] = gp.ok(gp.split(g)[0], True)
    return mid_c[g]
def ender(g):
    if g not in end_c: end_c[g] = gp.ok(gp.split(g)[0], False)
    return end_c[g]

def load(path):
    global slide
    f = open(path); slide = int(f.readline().split()[1], 16) - look
    blocks = []
    for line in f:
        w = line.split()
        if len(w) < 2: continue
        n = int(w[0]); words = [int(x, 16) for x in w[2:]]
        if 0xffffffffffffffff in words:     # whole streams: forwarding shapes, "g+k" (genpairs.py)
            steps = []; cur = None
            for j, x in enumerate(words):
                if x == 0xffffffffffffffff:
                    if j + 1 < len(words) and name(words[j + 1]) is not None:
                        cur = [name(words[j + 1]), []]; steps.append(cur)
                    else: cur = None
                elif cur is not None and j > 0 and words[j - 1] != 0xffffffffffffffff:
                    cur[1].append(x)
            seq = []
            for i, (g, ops) in enumerate(steps):
                t = g
                if SHAPES and i and DEPTH == 1:
                    pg, pops = steps[i - 1]; o = OUT(pg)
                    if o and o[0] < len(pops):
                        for k in FWIN(g):
                            if k < len(ops) and ops[k] == pops[o[0]]: t = f'{g}+{k}'; break
                elif SHAPES and i:
                    for k in FWIN(g)[:2]:
                        if k >= len(ops): continue
                        for m in range(i - 1, max(0, i - DEPTH) - 1, -1):
                            pg, pops = steps[m]
                            if writes(pg, pops, ops[k]):
                                o = OUT(pg)
                                if o and o[0] < len(pops) and pops[o[0]] == ops[k]:
                                    t += f'+{k}' + (f'.{i - m}' if i - m > 1 else '')
                                break
                seq.append(t)
        else:                   # a profile of gadget words alone
            seq = [x for x in map(name, words) if x is not None]
        if n and seq: blocks.append((n, seq))
    return blocks
def pairmarks(seq):
    fused = [False] * len(seq); i = 0
    while i + 1 < len(seq):
        if (gp.split(seq[i])[0], gp.split(seq[i + 1])[0]) in P: fused[i + 1] = True; i += 2
        else: i += 1
    return fused
def cut(toks):                  # a run's tokens, with no word taken from before its start
    out = []
    for j, t in enumerate(toks):
        g, f = gp.fwd_of(t)
        out.append(g + ''.join(f'+{k}' + (f'.{d}' if d > 1 else '') for k, d in f if d <= j))
    return tuple(out)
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
            key = cut(seq[a:b]); pd = sum(1 for k in range(a, b) if not (k > a and fm[k]))
            ceil += n * (pd - 1); sav[key] += n * (pd - 1); R.append(None)
            R[-1] = (n, key, pd, fm[a:b])
    ST[tag] = dict(none=none, pairs=pairs, ceil=pairs - ceil, sav=sav, R=R)
def table(train, k):
    sc = collections.Counter()
    for t in train:
        for key, v in ST[t]['sav'].items(): sc[key] += v / ST[t]['none']
    return set(x for x, _ in sc.most_common(k))
FRAG = '--frag' in sys.argv
MAXLEN = int(next((a[9:] for a in sys.argv if a.startswith('--maxlen=')), '32'))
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
for a in sys.argv:
    if a.startswith('--dump='):
        k, out, train = a[7:].split(':')
        tr = tags if train == 'all' else train.split(',')
        sc = collections.Counter()
        for t in tr:
            for key, v in ST[t]['sav'].items(): sc[key] += v / ST[t]['none']
        top = [x for x, _ in sc.most_common() if len(x) <= MAXLEN][:int(k)]
        open(out, 'w').write(''.join(' '.join(x) + '\n' for x in top))
        print('wrote', out)
if any(a.startswith('--dump=') for a in sys.argv): sys.exit(0)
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
