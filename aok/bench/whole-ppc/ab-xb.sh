#!/bin/bash
# on MBP5: ab-xb.sh ROUNDS -- Xbench under Mac OS X 10.4 (xb-auto.sh), one machine at a time, interleaved: base
# (build-pst, 4f3af25316), twi (build-wb with QEMU_AOK_WHOLE=0), whole (build-wb); the CPU, thread and memory tests,
# then the Quartz and user interface tests. The result window's OCR to xbab/TAG.txt.
export PATH=/opt/homebrew/bin:$PATH
H=$HOME/aok-hr; W=$HOME/aok-vm-bench; R=${1:-2}; D=$H/xbab; mkdir -p $D
for mode in cpu ui; do
  for r in $(seq $R); do
    for c in base twi whole; do
      case $c in base) s=pst ;; twi) s=wb:QEMU_AOK_WHOLE=0 ;; whole) s=wb ;; esac
      t=x$mode$c$r
      (cd $W; XB_MODE=$mode bash xb-auto.sh $t:$s > $D/$t.log 2>&1)
      python3 -I $W/qmp.py $W/macosx/run/qmp-$t.sock hmp quit > /dev/null 2>&1; sleep 15
      $H/ocr $W/macosx/shots/$t-r.png > $D/$t.txt 2>&1
      echo "$t $(tail -1 $D/$t.log) $(tr '\n' ' ' < $D/$t.txt | cut -c1-400)"
    done
  done
done
echo AB-XB-DONE
