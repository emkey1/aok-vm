#!/bin/sh
# lws-guest.sh ROUNDS -- the workload suite in a Linux guest (the bench images: Alpine, busybox, python3): prints
# "T NAME SECONDS" and "sum NAME HASH" per round. A pass is ROUND N.
cd /bench
nproc | sed "s/^/CPUS /"
T() { n=$1; shift; a=$(cut -d' ' -f1 /proc/uptime)
      for w in 1 2 3 4; do W=$w; "$@" > /tmp/o$w 2>/tmp/e$w & done; wait; b=$(cut -d' ' -f1 /proc/uptime)
      echo "T $n $(awk "BEGIN{print $b-$a}")"; }
S() { for w in 1 2 3 4; do [ $1 = coremark ] && { grep crcfinal /tmp/o$w > /tmp/o; } || cp /tmp/o$w /tmp/o; echo "sum $1 $(md5sum < /tmp/o | cut -c1-12)"; done; }
forkexec() { i=0; while [ $i -lt 800 ]; do /bin/busybox true; i=$((i+1)); done; }
shloop()   { i=0; s=0; while [ $i -lt 40000 ]; do s=$(( (s*31+i*i)%1000003 )); i=$((i+1)); done; echo $s; }
pipes()    { i=0; while [ $i -lt 130 ]; do echo $i | sed s/1/x/ | tr x y | cat; i=$((i+1)); done; }
pystart()  { i=0; while [ $i -lt 6 ]; do python3 -c 'import json,re;print(1)'; i=$((i+1)); done; }
pydict()   { python3 -c '
d={}
for i in range(250000): d["k%d"%(i%50021)]=d.get("k%d"%(i%50021),0)+i
print(len(d),sum(d.values()))'; }
pysort()   { python3 -c '
import random
random.seed(5); a=[random.random() for _ in range(200000)]; a.sort(); print(sum(a[:1000]))
s=sorted(str(x) for x in a); print(s[77])'; }
awkc()     { awk '{for(i=1;i<=NF;i++)c[$i]++} END{n=0;for(w in c)n+=c[w]*length(w);print n}' data1.bin; }
sortu()    { tr ' ' '\n' < data1.bin | sort | uniq -c | sort -rn | head -200; }
gz()       { i=0; while [ $i -lt 12 ]; do gzip -6 -c data1.bin | md5sum; i=$((i+1)); done; }
gunz()     { i=0; while [ $i -lt 24 ]; do gunzip -c /tmp/d.gz | md5sum; i=$((i+1)); done; }
xzc()      { i=0; while [ $i -lt 2 ]; do xz -T1 -2 -c data1.bin | md5sum; i=$((i+1)); done; }
sha()      { i=0; while [ $i -lt 24 ]; do sha256sum data2.bin; i=$((i+1)); done; }
md5()      { i=0; while [ $i -lt 24 ]; do md5sum data2.bin data2.bin; i=$((i+1)); done; }
findx()    { i=0; while [ $i -lt 12 ]; do find /usr /bin /lib /etc -xdev -type f 2>/dev/null | sort | md5sum; i=$((i+1)); done; }
treecopy() { rm -rf /tmp/t$W; cp -a /usr/lib/python3* /tmp/t$W; find /tmp/t$W -type f | wc -l; rm -rf /tmp/t$W; }
tarx()     { i=0; while [ $i -lt 3 ]; do tar cf - /usr/lib/python3* 2>/dev/null | md5sum; i=$((i+1)); done; }
grepr()    { grep -c import /usr/lib/python3*/*.py 2>/dev/null; }
gzip -6 -c data1.bin > /tmp/d.gz
r=1; while [ $r -le ${1:-2} ]; do echo "ROUND $r"
for t in forkexec shloop pipes pystart pydict pysort awkc sortu gz gunz xzc sha md5 findx treecopy tarx grepr coremark nbody; do
  case $t in coremark) T coremark ./coremark 0x0 0x0 0x66 7000 7 1 2000;;
  nbody) T nbody ./nbody 4000000 ;; *) T $t $t ;; esac
  S $t
done; r=$((r+1)); done
echo LWS-END
