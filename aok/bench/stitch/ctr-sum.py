import re, sys
for n in ('base', 'all', 'm32'):
    x = open(f'/tmp/aok-ctr/{n}.xml').read()
    ids = {}; tot = [0.0]*4; T = 0
    for row in re.findall(r'<row>(.*?)</row>', x, re.S):
        d = re.search(r'<duration (?:id="(\d+)" fmt="[^"]*">(\d+)</duration>|ref="(\d+)"/>)', row)
        if d.group(1): ids['d'+d.group(1)] = int(d.group(2)); dur = int(d.group(2))
        else: dur = ids['d'+d.group(3)]
        t = re.search(r'<thread (?:id="(\d+)" fmt="([^"]*)"|ref="(\d+)")', row)
        if t.group(1): ids['t'+t.group(1)] = t.group(2); th = t.group(2)
        else: th = ids['t'+t.group(3)]
        a = re.search(r'<uint64-array (?:id="(\d+)" fmt="[^"]*">([^<]*)</uint64-array>|ref="(\d+)"/>)', row)
        if a.group(1): ids['a'+a.group(1)] = a.group(2); v = a.group(2)
        else: v = ids['a'+a.group(3)]
        if 'TCG' not in th: continue
        v = [int(z) for z in v.split()]
        for i in range(4): tot[i] += v[i]*dur
        T += dur
    print(n, 'useful %.1f processing %.1f delivery %.1f discarded %.1f  (%% of TCG thread cycles, %.2fs)' % tuple([t/T/100 for t in tot] + [T/1e9]))
