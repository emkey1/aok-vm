#!/bin/bash
# on MBP5: tl-ab2.sh -- Xbench's Quartz and UI tests under Tiger, one machine at a time: build-tl's page-wise tlbie
# and the old global flush (QEMU_AOK_TLBIE_GLOBAL=1) in turn, new old new old.
W=$HOME/aok-vm-bench; cd $W/macosx
n=0; for v in new old new old; do n=$((n+1))
    if [ $v = new ]; then x=QEMU_AOK_X=0; else x=QEMU_AOK_TLBIE_GLOBAL=1; fi
    XB_MODE=ui bash $W/xb-auto.sh ta:tl:$x 2>&1 | grep -a "steady"
    cp shots/ta-r.png shots/tl2-$n-$v.png; echo "run $n $v done"
done
echo TL-AB2-DONE
