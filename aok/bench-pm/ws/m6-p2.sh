#!/bin/bash
# on m6: m6-p2.sh -- the second round of pairs (QEMU_AOK_NO_PAIRS2=1 without): Xbench's Quartz and UI tests, three
# rounds interleaved (the suite runs separately, under ssh -A).
cd ~/aok-vm-bench; export XB_WAITS=10
for rep in 1 2 3; do for v in new:QEMU_AOK_X=0 old:QEMU_AOK_NO_PAIRS2=1; do IFS=: read n x <<< "$v"
  t=p2-$n-r$rep; echo "== $t $(date +%H:%M)"
  XB_MODE=ui bash xb-auto.sh $t:wc:$x 2>&1 | grep -a steady
done; done
echo M6-P2-DONE
