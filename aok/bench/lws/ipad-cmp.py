import math,collections
D=collections.defaultdict(lambda:collections.defaultdict(list));S=collections.defaultdict(set)
for n in("before","after","afterold"):
  for l in open("ipad-"+n+".txt"):
    f=l.split()
    if len(f)!=5: continue
    if f[2]=="sum": S[f[3]].add(f[4])
    else: D[f[3]][n].append((f[0],f[2],float(f[4])))
med=lambda v:sorted(v)[len(v)//2] if len(v)%2 else sum(sorted(v)[len(v)//2-1:len(v)//2+1])/2
for p in("1","2","all"):
  R=collections.defaultdict(list)
  for t in D:
    m={n:med([x for r,q,x in D[t][n] if p in(q,"all")]) for n in("before","after","afterold")}
    a,b,c=m["after"]/m["before"],m["after"]/m["afterold"],m["afterold"]/m["before"]
    for k,v in zip("abc",(a,b,c)):R[k].append(v)
    if p=="all":print(t,m,[len(D[t][n]) for n in m],round(a,3),round(b,3),[min(x for _,_,x in D[t][n]) for n in m])
  print("pass",p,"after/before, after/ctxoff, ctxoff/before",[round(math.exp(sum(map(math.log,R[k]))/len(R[k])),3) for k in"abc"])
print("sums agree",all(len(v)==1 for v in S.values()),len(S))
