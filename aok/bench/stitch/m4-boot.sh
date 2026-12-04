#!/bin/bash
cd ~/aok-hr; J=true; d=st/lws-boot; rm -rf $d; mkdir -p $d; cp lws/lws.sh lws/lwssum.py $d/
sed "s/^for t in forkexec .*; do\$/for t in $J; do/" lws/lws-guest.sh > $d/lws-guest.sh
grep -q "^for t in $J; do" $d/lws-guest.sh || { echo SED-FAIL; exit 1; }
W=~/aok-hr/w SMP=1 PASSES=1 bash $d/lws.sh st-boot 1 x86_64 x=$HOME/aok-hr/qx:QEMU_AOK_TBCOUNT=$HOME/aok-hr/st/boot.txt > st/boot.log 2>&1
echo "BOOT-DONE $(ls -l st/boot.txt | awk '{print $5}')"
