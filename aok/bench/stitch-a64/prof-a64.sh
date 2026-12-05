#!/bin/bash
# TBCOUNT profiles of the arm64 guest, per lws job (+ boot). Pairs and stitches off.
A=${A:-aarch64}; Q=${Q:-$HOME/aok-hr/q-a64-prof}; D=${D:-sta}
cd ~/aok-hr; mkdir -p $D; E=QEMU_AOK_STITCH=0,QEMU_AOK_NO_PAIRS=1
for J in true forkexec shloop pipes pystart pydict pysort awkc sortu gz gunz xzc sha md5 findx treecopy tarx grepr coremark nbody; do
  n=$J; [ $J = true ] && n=boot
  d=$D/lws-$n; rm -rf $d; mkdir -p $d; cp lws/lws.sh lws/lwssum.py $d/
  sed "s/^for t in forkexec .*; do\$/for t in $J; do/" lws/lws-guest.sh > $d/lws-guest.sh
  grep -q "^for t in $J; do" $d/lws-guest.sh || { echo "SED-FAIL $J"; exit 1; }
  SMP=1 PASSES=1 bash $d/lws.sh $D-$n 1 $A x=$Q:$E,QEMU_AOK_TBCOUNT=$HOME/aok-hr/$D/$n.txt > $D/$n.log 2>&1
  echo "JOB $n $(ls -l $D/$n.txt 2>/dev/null | awk '{print $5}') $(grep -c BAD ~/aok-vm-bench/logs-lws/$D-$n.txt)"
done
echo PROF-DONE
