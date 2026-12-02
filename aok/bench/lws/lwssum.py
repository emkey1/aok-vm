#!/usr/bin/env python3
# lwssum.py FILE -- per test: each variant's median of the last pass, ratio to the first; geometric mean; checksums agree?
import sys, statistics as st, math
from collections import defaultdict
t=defaultdict(list); sums=defaultdict(set); names=[]; tests=[]; last={}; ends=0; bad=[]
for l in open(sys.argv[1]):
    f=l.split()
    if len(f)<3: continue
    if f[1] not in names: names.append(f[1])
    if f[2]=='end': ends+=1
    elif f[2]=='BAD': bad.append(l.strip())
    elif f[2]=='sum': sums[f[3]].add(f[4])
    else:
        if f[3] not in tests: tests.append(f[3])
        last[(f[0],f[1],f[3])]=(int(f[2]),float(f[4]))
for (r,n,x),(p,s) in last.items(): t[(n,x)].append(s)
print('%-10s'%'test',*['%22s'%n for n in names])
for x in tests:
    m=[st.median(t[(n,x)]) if t[(n,x)] else float('nan') for n in names]
    print('%-10s'%x,*['%9.2f (%.2f-%.2f)'%(v,min(t[(n,x)]),max(t[(n,x)])) for n,v in zip(names,m)],*['%.3f'%(v/m[0]) for v in m[1:]])
for n in names[1:]:
    g=[math.log(st.median(t[(n,x)])/st.median(t[(names[0],x)])) for x in tests if t[(n,x)] and min(t[(names[0],x)])>0]
    print('geomean %s / %s: %.3f over %d'%(n,names[0],math.exp(sum(g)/len(g)),len(g)))
d=[k for k,v in sums.items() if len(v)>1]; print('sums:', 'all agree' if not d else 'DIFFER: '+' '.join(d), '| runs finished:',ends, *bad)
