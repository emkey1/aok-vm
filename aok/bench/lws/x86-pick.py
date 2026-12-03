# pick.py TB NM N: pairs chosen by greedy simulation
import sys,collections,importlib.util
sp=importlib.util.spec_from_file_location('gp','/Users/mke/git/qemu-aok-vm/target/i386/tcg/aok/genpairs.py');gp=importlib.util.module_from_spec(sp);sys.dont_write_bytecode=True;sp.loader.exec_module(gp)
syms={}
for l in open(sys.argv[2]):
    w=l.split()
    if len(w)==3 and w[2].lstrip('_').startswith('aok_gadget_x86_'): syms[int(w[0],16)]=w[2].lstrip('_')[15:]
look=next(a for a,n in syms.items() if n=='lookup'); T=collections.Counter(); total=0
for l in open(sys.argv[1]):
    w=l.split()
    if w[0]=='base': sl=int(w[1],16)-look; continue
    q=tuple(syms.get(int(x,16)-sl,'?') for x in w[2:]); T[q]+=int(w[0]); total+=int(w[0])*len(q)
F={};G={}
def can(a,b):
    if a not in F:F[a]=gp.ok(a,True)
    if b not in G:G[b]=gp.ok(b,False)
    return F[a] and G[b]
allow=None
def run(allow):
    c=collections.Counter()
    for q,n in T.items():
        i=0
        while i+1<len(q):
            p=(q[i],q[i+1])
            if can(*p) and (allow is None or p in allow): c[p]+=n;i+=2
            else:i+=1
    return c
c=run(None); N=int(sys.argv[3])
for k in (4*N,3*N//2,N):
    c=run(set(p for p,_ in c.most_common(k)))
print('# fused share of steps',round(sum(c.values())/total,4),file=sys.stderr)
for p,_ in c.most_common(N): print(*p)
