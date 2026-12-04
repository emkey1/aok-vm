import json, sys, re, collections
g = {int(k, 16): v['name'] for k, v in json.load(open('g.json')).items()}
spec = set(re.findall(r'X\((\w+), \d\)', open('/Users/mke/git/qemu-aok-vm/target/i386/tcg/aok/hr.h.inc').read()))
f = open('tbc64.txt'); base = int(f.readline().split()[1], 16); slide = base - 0x100056400
T = collections.Counter()
for line in f:
    w = line.split(); n = int(w[0]); words = [int(x, 16) for x in w[2:]]
    valid = False
    for j, x in enumerate(words):
        if x == 0xffffffffffffffff and j + 1 < len(words) and (words[j+1] - slide) in g:
            name = g[words[j+1] - slide]; T['all'] += n
            if name in spec:
                T['hr'] += n
                if not valid: T['L'] += n
                valid = True
            else:
                valid = False
print('dispatches %d: hr forms %.1f%%, of which L (run starts) %.1f%%' % (T['all'], 100*T['hr']/T['all'], 100*T['L']/T['hr']))
