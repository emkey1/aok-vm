# huge pages given back with MADV_DONTNEED must read as zeros; and single pages of them
import mmap
H=2<<20; bad=0; rounds=0; kb=0
for k in range(60):
    m=mmap.mmap(-1,4*H,flags=mmap.MAP_PRIVATE|mmap.MAP_ANONYMOUS); m.madvise(mmap.MADV_HUGEPAGE)
    for p in range(0,4*H,4096): m[p]=1
    if k==0:
        for l in open("/proc/self/smaps"):
            if l.startswith("AnonHugePages"): kb+=int(l.split()[1])
    for p in range(0,4*H,4096): bad+= m[p]!=1
    if k&1: m.madvise(mmap.MADV_DONTNEED,H,H*2); z=range(H,3*H,4096)
    else: m.madvise(mmap.MADV_DONTNEED,H+8192,4096); z=range(H+8192,H+12288,4096)
    for p in z: bad+= m[p]!=0
    rounds+=1; m.close()
print("HUGETEST rounds",rounds,"stale",bad,"hugeKB",kb,flush=True)
