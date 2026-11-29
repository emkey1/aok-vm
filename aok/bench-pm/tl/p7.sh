#!/bin/bash
# on the Air: p7.sh -- the tlbie queue as runs (build-tl) against 1fc7a15bf5 (build-old): Xbench's UI tests on
# each with QEMU_AOK_STATS=2 (the context counts), then new old new old for the UI and the CPU tests.
W=$HOME/aok-vm-bench; cd $W/macosx
for e in tl old; do
  XB_MODE=ui XB_WAITS=10 bash $W/xb-auto.sh pa:$e:QEMU_AOK_STATS=2 2>&1 | grep -a steady
  echo "$e: $(grep -a 'tlb contexts' run/qemu-pa.log)"; cp shots/pa-r.png shots/p7-stats-$e.png
done
for mode in ui cpu; do n=0
  for v in new old new old; do n=$((n+1)); [ $v = new ] && e=tl || e=old
    if [ $mode = ui ]; then XB_MODE=ui XB_WAITS=10 bash $W/xb-auto.sh ta:$e:QEMU_AOK_X=0 2>&1 | grep -a steady; else XB_WAITS=10 bash $W/xb-auto.sh ta:$e:QEMU_AOK_X=0 2>&1 | grep -a steady; fi
    cp shots/ta-r.png shots/ab7-$mode-$n-$v.png; echo "$mode $n $v done"
  done
done
echo P7-DONE
