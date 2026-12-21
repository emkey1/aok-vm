import sys
def rd(n):
    b=open(n,'rb').read(); w,h=int.from_bytes(b[:4],'big'),int.from_bytes(b[4:8],'big'); return w,h,b[8:]
w,h,a=rd(sys.argv[1])
for n in sys.argv[2:]:
    w2,h2,b=rd(n); assert (w,h)==(w2,h2)
    hist={}; big=[]
    for i in range(0,w*h*4,4):
        if a[i+1:i+4]!=b[i+1:i+4]:
            d=max(abs(a[i+k]-b[i+k]) for k in (1,2,3)); hist[d]=hist.get(d,0)+1
            if d>2: big.append((i//4%w,i//4//w))
    print(n, 'differ',sum(hist.values()),'of',w*h,'by1',hist.get(1,0),'by2',hist.get(2,0),'more',len(big), 'max',max(hist or [0]))
    if big:
        from collections import Counter
        print('  where (64px cells):',Counter((x//64*64,y//64*64) for x,y in big).most_common(12))
