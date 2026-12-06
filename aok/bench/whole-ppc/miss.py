# miss.py nm.txt genstitch.py prof...: gadgets in mid-block position not in genstitch KINDS, by dispatches
import sys, collections, re
nmf, gs = sys.argv[1:3]
src = open(gs).read(); src = src[:src.index('\ndef parse')]
ns = {}; exec(compile(src.replace("here = os.path", "here = '' #"), 'gs', 'exec'), ns); K = ns['KINDS']
sym = {}
for l in open(nmf):
    p = l.split()
    if len(p) == 3 and p[1] in 'Tt': sym[int(p[0], 16)] = p[2].lstrip('_').replace('aok_gadget_ppc_', '')
look = [a for a, n in sym.items() if n == 'lookup'][0]
for pf in sys.argv[3:]:
    f = open(pf); slide = int(f.readline().split()[1], 16) - look
    c = collections.Counter(); tot = 0; cov = 0
    for l in f:
        w = l.split()
        if len(w) < 2: continue
        n = int(w[0]); words = w[2:]
        gs_ = [sym.get(int(words[j + 1], 16) - slide, '?') for j, x in enumerate(words[:-1]) if x == 'ffffffffffffffff' and (j == 0 or words[j-1] != 'ffffffffffffffff')]
        tot += n * len(gs_)
        for g in gs_[:-1]:
            if g not in K: c[g] += n
            else: cov += n
    print('==', pf, 'middles already bakeable: %.1f%% of dispatches' % (100 * cov / tot))
    print(' '.join('%s:%.1f' % (g, 100 * v / tot) for g, v in c.most_common(40)))
