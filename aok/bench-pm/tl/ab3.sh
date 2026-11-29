#!/bin/bash
# on the Air: ab3.sh -- Xbench under Tiger (the A9's disk), one machine at a time: build-tl (victim TLBs copied
# only for dirty modes) and build-old (b0b45c889e) in turn, new old new old, for the CPU/thread/memory tests and
# then the Quartz/UI tests; result pictures as shots/ab3-MODE-N-V.png. Then a UI run of build-tl sampled throughout.
W=$HOME/aok-vm-bench; cd $W/macosx
for mode in cpu ui; do n=0
  for v in new old new old; do n=$((n+1)); [ $v = new ] && e=tl || e=old
    if [ $mode = ui ]; then XB_MODE=ui bash $W/xb-auto.sh ta:$e:QEMU_AOK_X=0 2>&1 | grep -a steady; else bash $W/xb-auto.sh ta:$e:QEMU_AOK_X=0 2>&1 | grep -a steady; fi
    cp shots/ta-r.png shots/ab3-$mode-$n-$v.png; echo "$mode $n $v done"
  done
done
XB_MODE=ui SAMPLE=pa SAMPLE_AT=1 SAMPLE_FOR=60 bash $W/xb-auto.sh pa:tl:QEMU_AOK_STATS=2 2>&1 | grep -a steady
cp run/sample-pa.txt run/p3-ui.txt; cp run/qemu-pa.log run/p3-ui.log
echo AB3-DONE
