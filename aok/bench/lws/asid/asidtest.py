# B truncates and regrows a shared file that A has mapped, while A is not running; A must see B's new bytes.
import os,mmap,sys
N=int(sys.argv[1]); bad=0; rounds=0
for npages in (1,3,20,200,700):
    fd=os.open("/dev/shm/f%d"%npages if os.path.isdir("/dev/shm") else "/tmp/f%d"%npages,os.O_RDWR|os.O_CREAT); os.ftruncate(fd,npages*4096)
    m=mmap.mmap(fd,npages*4096)
    a,b=os.pipe(); c,d=os.pipe()
    if os.fork()==0:
        while os.read(a,1):
            r=os.read(a,1)[0]
            os.ftruncate(fd,0); os.ftruncate(fd,npages*4096)
            for p in range(npages): os.pwrite(fd,bytes([(r+p)&255]),p*4096)
            os.write(d,b'x')
        os._exit(0)
    for i in range(N):
        os.write(b,b'g'+bytes([i&255])); os.read(c,1); rounds+=1
        for p in range(npages):
            if m[p*4096]!=(i+p)&255: bad+=1
    os.write(b,b''); os.close(b); os.kill(0,0)
print("ASIDTEST rounds",rounds,"stale",bad,flush=True)
