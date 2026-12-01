#!/bin/bash
# on m6: m6-jc.sh -- a tlbie's jump-cache pages cleared once (jcab.diff: the change, with QEMU_AOK_JC_ALL=1, a
# measuring switch, clearing them for every page as before), on 3566e026fd. ctxtest both ways; Xbench's UI tests
# sampled on each (the vCPU's share in the jump-cache clearing); then UI and CPU tests, new and old interleaved.
export PATH=/opt/homebrew/bin:$PATH
W=~/aok-vm-bench
cd $W/src-tl && git checkout -q -- . && git checkout -q 3566e026fd && git apply ../jcab.diff && git log -1 --oneline && git diff --stat || { echo APPLY-FAIL; exit 1; }
cd $W/build-tl && ninja qemu-system-ppc > ../logs/m6-jc.log 2>&1 || { tail -20 ../logs/m6-jc.log; echo FAIL; exit 1; }
cd $W
for x in 0 1; do echo "ctxtest JC_ALL=$x: $(QEMU_AOK_JC_ALL=$x bash ctx/ctx-test.sh build-tl | grep -v '^    ' | head -2 | tr '\n' ' ')"; done
cd $W/macosx
for v in new:0 old:1; do IFS=: read n x <<< "$v"
  XB_MODE=ui XB_WAITS=10 SAMPLE=jp$n SAMPLE_AT=60 bash $W/xb-auto.sh jp$n:tl:QEMU_AOK_JC_ALL=$x 2>&1 | grep -a steady
  echo "== profile $n"; python3 $W/prof/selfprof.py run/sample-jp$n.txt 25
done
for mode in ui cpu; do for rep in 1 2 3; do for v in new:0 old:1; do IFS=: read n x <<< "$v"
  t=j-$mode-$n-r$rep; echo "== $t $(date +%H:%M) load $(sysctl -n vm.loadavg)"
  if [ $mode = ui ]; then XB_MODE=ui XB_WAITS=10 bash $W/xb-auto.sh $t:tl:QEMU_AOK_JC_ALL=$x 2>&1 | grep -a steady
  else XB_MODE=cpu XB_WAITS=20 bash $W/xb-auto.sh $t:tl:QEMU_AOK_JC_ALL=$x 2>&1 | grep -a steady; fi
done; done; done
echo M6-JC-DONE
