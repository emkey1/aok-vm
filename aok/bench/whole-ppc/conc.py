import sys
rows=[]
f=open(sys.argv[1]); f.readline()
for l in f:
    w=l.split()
    if len(w)<2: continue
    n=int(w[0]); g=sum(1 for x in w[2:] if x=='ffffffffffffffff')
    rows.append((n*g,n,g,w[1]))
rows.sort(reverse=True); tot=sum(r[0] for r in rows)
print('TBs',len(rows),'gadget dispatches %.2fG'%(tot/1e9))
acc=0
for k,(d,n,g,pc) in enumerate(rows,1):
    acc+=d
    if k in (10,50,100,500,1000,5000): print('top %5d TBs: %.1f%%'%(k,100*acc/tot))
