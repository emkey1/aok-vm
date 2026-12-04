#!/bin/bash
# per-program TBCOUNT profiles of lws, x86_64, one CPU, one pass
cd ~/aok-hr; mkdir -p st
for J in forkexec shloop pipes pystart pydict pysort awkc sortu gz gunz xzc sha md5 findx treecopy tarx grepr coremark nbody; do
  d=st/lws-$J; rm -rf $d; mkdir -p $d; cp lws/lws.sh lws/lwssum.py $d/
  sed "s/^for t in forkexec .*; do\$/for t in $J; do/" lws/lws-guest.sh > $d/lws-guest.sh
  grep -q "^for t in $J; do" $d/lws-guest.sh || { echo "SED-FAIL $J"; exit 1; }
  W=~/aok-hr/w SMP=1 PASSES=1 bash $d/lws.sh st-$J 1 x86_64 x=$HOME/aok-hr/qx:QEMU_AOK_TBCOUNT=$HOME/aok-hr/st/$J.txt > st/$J.log 2>&1
  echo "JOB $J $(ls -l st/$J.txt 2>/dev/null | awk '{print $5}') $(grep -c BAD w/logs-lws/st-$J.txt)"
done
echo STITCH-DONE
