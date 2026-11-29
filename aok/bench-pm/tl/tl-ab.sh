#!/bin/bash
# on MBP5: tl-ab.sh -- Xbench under Tiger, build-tl's page-wise tlbie (ta) beside the old global flush in the same
# binary (tb, QEMU_AOK_TLBIE_GLOBAL=1), at once: the Quartz and UI tests, then the CPU, thread and memory tests,
# then the same two with the sides swapped (tc new on the other slot's turn). Result pictures in macosx/shots.
W=$HOME/aok-vm-bench; cd $W/macosx
XB_MODE=ui bash $W/xb-auto.sh ta:tl:QEMU_AOK_STATS=2 tb:tl:QEMU_AOK_TLBIE_GLOBAL=1 2>&1 | grep -a "steady\|DONE"
cp shots/ta-r.png shots/tl-ui-new.png; cp shots/tb-r.png shots/tl-ui-old.png
grep -a "tlb contexts\|main loop entered" run/qemu-ta.log | cut -c1-200
bash $W/xb-auto.sh tb:tl:QEMU_AOK_TLBIE_GLOBAL=1 ta:tl:QEMU_AOK_X=0 2>&1 | grep -a "steady\|DONE"
cp shots/ta-r.png shots/tl-cpu-new.png; cp shots/tb-r.png shots/tl-cpu-old.png
echo TL-AB-DONE
