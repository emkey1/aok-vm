#!/usr/bin/env python3
# stitch-a64.py NM PAIRS_H HOST_H PROFILE... [--boot=BOOT] [--dump=K:OUT] [--maxlen=32] [--no-shape]
#     [--depth=D] [--fwd-stats] [--genstitch=GENSTITCH_PY] [--any-last] [--prefix=P]
# The arm64/riscv64 engines' stitch table from QEMU_AOK_TBCOUNT profiles (translate-a64.c's format):
# "base LOOKUP REG_BASE", then "entries pc" and each step as ~0 and its words. Runs are steps of one
# gadget and its operands (NP_ of pairs.h), the last may be any gadget with a body. Each step after a
# run's first gets "+n<d>"/"+m<d>" for an operand whose slot the step d back wrote last in the run
# (d up to --depth, default 1: the body before only; "+n" is "+n1"), when that step leaves its result
# in a register (R_). What writes what is genstitch.py's WR (--genstitch, needed for a depth over 1),
# or the header's WR_ lines (PowerPC's genstitch.py --desc). --any-last: the last may be any gadget.
# --fwd-stats: the share of run steps' forwardable operands each distance could give.
import sys, re, collections
nmf, pairsf, hostf = sys.argv[1:4]; files = [a for a in sys.argv[4:] if not a.startswith('--')]
opt = lambda k, d: next((a[len(k) + 3:] for a in sys.argv if a.startswith('--' + k + '=')), d)
MAXLEN = int(opt('maxlen', '32')); SHAPES = '--no-shape' not in sys.argv; DEPTH = int(opt('depth', '1'))
ANYLAST = '--any-last' in sys.argv
FWSTATS = '--fwd-stats' in sys.argv
PREFIX = opt('prefix', 'aok_gadget_a64_')
src = open(pairsf).read()
fam = dict(re.findall(r'^#define F_(\w+) (.*)$', src, re.M))  # (riscv64: F_ is 1)
np = {k: int(v) for k, v in re.findall(r'^#define NP_(\w+) (\d+)\s*$', src, re.M)}
res = {k: v.strip() for k, v in re.findall(r'^#define R_(\w+) (.*)$', src, re.M)}
for k, v in re.findall(r'^#define HR_(\w+) (\d+)\s*$', src, re.M):     # (riscv64: HR_ only; the result is in x12)
    if v == '1': res.setdefault(k, '12')
kk = {k: int(v) for k, v in re.findall(r'^#define K_(\w+) (\d+)\s*$', src, re.M)}
ops = {k: [(int(i), t) for i, t in re.findall(r'\{(\d+), (PAIR_OP_\w+)\}', v)] for k, v in re.findall(r'^#define OPS_(\w+) (.*)$', src, re.M)}
host = {k for k, v in re.findall(r'^#define HOST_(\w+) (\d)', open(hostf).read(), re.M) if v == '1'}
P = {p for p in re.findall(r'^FUSE2\((\w+), (\w+)\)', src, re.M) if p[0] in host and p[1] in host}
body = lambda g: g in fam and g in host
sym = {}
for l in open(nmf):
    p = l.split()
    if len(p) == 3 and p[1] in 'Tt': sym[int(p[0], 16)] = p[2].lstrip('_')
look = [a for a, n in sym.items() if n == PREFIX + 'lookup'][0]
M = 0xffffffffffffffff
def opslot(w, kind, rb):
    if kind == 'PAIR_OP_SLOT': return w
    if kind == 'PAIR_OP_REG': return rb + 8 * (w & 31)
    if kind == 'PAIR_OP_REG8': return rb + 8 * ((w >> 8) & 31)
    if kind == 'PAIR_OP_REG_NOT31': return None if (w & 31) == 31 else rb + 8 * (w & 31)
WRK = {k: int(v) for k, v in re.findall(r'^#define WR_(\w+) (\d+)\s*$', src, re.M)}
if DEPTH > 1 and not WRK:
    import importlib.util, types
    gsrc = open(opt('genstitch', '')).read()
    gsrc = gsrc[gsrc.index('WR_NONE, WR_P1'):gsrc.index('CLOB = ')]
    # arm64's genstitch.py says it by family (WR), riscv64's by gadget (WRK, from HR_)
    gmod = {'fam': fam, 'np': np, 'hr': {g for g, r in res.items() if r != '_'}}; exec(gsrc, gmod)
    WRK = gmod['WRK'] if 'WRK' in gmod else {g: gmod['WR'][f.split(',')[0].strip()] for g, f in fam.items()}
def writes(g, st, slot):
    """Does step ST, of gadget G, write SLOT? (genstitch.py's WR, aok_stitch_writes)"""
    k = WRK[g]
    if k == 0: return False
    if k == 1: return st[1] == slot
    if k == 4: return st[2] == slot
    if k == 6: return st[1] == slot or st[2] == slot
    if k in (2, 3):
        return (k == 3 and st[2] == slot) or (st[1] & 0xffff) == slot or ((st[1] >> 16) & 0xffff) == slot
    return True
FWD = collections.Counter()
def load(path):
    f = open(path); h = f.readline().split(); slide = int(h[1], 16) - look; rb = int(h[2], 16)
    def name(a):
        n = sym.get(a - slide)
        return n[len(PREFIX):] if n and n.startswith(PREFIX) else None
    out = []
    for line in f:
        w = line.split()
        if len(w) < 3: continue
        n = int(w[0]); words = [int(x, 16) for x in w[2:]]
        steps = []; cur = None
        for x in words:
            if x == M: cur = []; steps.append(cur)
            elif cur is not None: cur.append(x)
        S = []                  # (gadget or None, single, step)
        for st in steps:
            g = name(st[0]) if st else None
            if g is None or (not body(g) and not ANYLAST): S.append((None, False, st)); continue
            S.append((g, g in np and len(st) == 1 + np[g], st))
        out.append((n, S, rb))
    return out
def shapes(S, a, b, rb, n=0):
    """The run S[a:b]'s tokens, with each step's distances counted inside the run."""
    toks = []
    for j in range(a, b):
        g, _, st = S[j]; d = [0, 0]
        if SHAPES and j > a:
            for o, (idx, kind) in enumerate(ops.get(g, [])[:min(2, kk.get(g, 0))]):
                if 1 + idx >= len(st): continue
                slot = opslot(st[1 + idx], kind, rb)
                if slot is None: continue
                if DEPTH == 1:
                    pg, _, pst = S[j - 1]
                    if res.get(pg, '_') != '_' and pst[1] == slot: d[o] = 1
                    continue
                for k in range(j - 1, max(a, j - DEPTH) - 1, -1):
                    pg, _, pst = S[k]
                    if writes(pg, pst, slot):
                        if WRK[pg] in (1, 6) and pst[1] == slot and not (WRK[pg] == 6 and pst[2] == slot) \
                                and res.get(pg, '_') != '_':
                            d[o] = j - k
                        break
                if FWSTATS: FWD[d[o]] += n
            if DEPTH == 1 and d[0] and d[1]: d[1] = 0     # the first form: one operand
        toks.append((g, d[0], d[1]))
    return toks
def tok(g, dn, dm):
    t = g
    for o, d in (('n', dn), ('m', dm)):
        if d: t += '+' + o + (str(d) if d > 1 else '')
    return t
def runs(S):                    # (a, b): S[a:b-1] single middles, S[b-1] the last
    out = []; i = 0
    while i < len(S):
        if S[i][0] is None or not S[i][1]: i += 1; continue
        j = i
        while j < len(S) and S[j][0] is not None and S[j][1]: j += 1
        if j < len(S) and S[j][0] is not None and (ANYLAST or S[j][0] in np or j == len(S) - 1): j += 1
        if j - i >= 2: out.append((i, j))
        i = j
    return out
def pairmarks(toks):
    fused = [False] * len(toks); i = 0
    while i + 1 < len(toks):
        if (toks[i].split('+')[0], toks[i + 1].split('+')[0]) in P: fused[i + 1] = True; i += 2
        else: i += 1
    return fused
def chunks(key):                # keys of at most MAXLEN, distances cut at each chunk's start
    out = []
    for a in range(0, len(key), MAXLEN):
        c = [(g, dn if dn <= j else 0, dm if dm <= j else 0) for j, (g, dn, dm) in enumerate(key[a:a + MAXLEN])]
        if len(c) >= 2: out.append(tuple(tok(*t) for t in c))
    return out
def blocks(path):
    c = collections.Counter()
    for n, S, rb in load(path):
        for a, b in runs(S):
            c[tuple(shapes(S, a, b, rb, n))] += n
    return c
BOOT = blocks(opt('boot', '')) if opt('boot', '') else collections.Counter()
sc = collections.Counter(); summ = []
for path in files:
    tag = path.split('/')[-1].rsplit('.', 1)[0]
    c = blocks(path); disp = 0; sav = collections.Counter()
    for key, n in c.items():
        n -= BOOT.get(key, 0)
        if n <= 0: continue
        for ch in chunks(key):
            fm = pairmarks(ch); pd = sum(1 for k in range(len(ch)) if not (k and fm[k]))
            sav[ch] += n * (pd - 1)
    tot = sum(sav.values()) or 1
    for k, v in sav.items(): sc[k] += v / tot
    summ.append((tag, tot))
for tag, tot in summ: print('%-10s dispatches a full table would save: %.1fM' % (tag, tot / 1e6))
if FWSTATS:
    T = sum(FWD.values()) or 1
    print('operands of run steps (executions), by distance: ' +
          ', '.join('%s %.1f%%' % ('none' if d == 0 else 'd=%d' % d, 100 * v / T) for d, v in sorted(FWD.items())))
K, out = opt('dump', '1024:stitch-table.txt').split(':')
top = [k for k, _ in sc.most_common(int(K))]
open(out, 'w').write(''.join(' '.join(k) + '\n' for k in top))
L = [len(k) for k in top]; F = sum(1 for k in top for t in k if '+' in t)
print('wrote %s: %d runs, mean length %.1f, longest %d, %d bodies, %d forwarding' % (out, len(top), sum(L) / max(1, len(L)), max(L or [0]), sum(L), F))
