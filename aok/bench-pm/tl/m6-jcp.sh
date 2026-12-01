#!/bin/bash
# on m6: m6-jcp.sh -- after m6-jc.sh: Xbench's UI tests sampled from 1 s (they end within about 40 s), twice
# each way, the jump-cache clearing's share of the vCPU.
export PATH=/opt/homebrew/bin:$PATH
W=~/aok-vm-bench; cd $W/macosx
until grep -q M6-JC-DONE $W/logs/m6-jc-run.log; do sleep 30; done
for rep in 1 2; do for v in new:0 old:1; do IFS=: read n x <<< "$v"
  XB_MODE=ui XB_WAITS=10 SAMPLE=jq$n SAMPLE_AT=1 SAMPLE_FOR=30 bash $W/xb-auto.sh jq$n:tl:QEMU_AOK_JC_ALL=$x 2>&1 | grep -a steady
  echo "== profile $n r$rep"; python3 $W/prof/selfprof.py run/sample-jq$n.txt 40
  cp run/sample-jq$n.txt run/sample-jq$n-r$rep.txt
done; done
echo M6-JCP-DONE
