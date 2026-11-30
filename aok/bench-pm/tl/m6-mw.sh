#!/bin/bash
export PATH=/opt/homebrew/bin:$PATH
cd ~/aok-vm-bench/src-tl && git checkout -q 3566e026fd && git apply ../mw.diff && git log -1 --oneline && git diff --stat || { echo APPLY-FAIL; exit 1; }
cd ~/aok-vm-bench/build-tl && ninja qemu-system-ppc > ../logs/m6-mw.log 2>&1 || { tail -20 ../logs/m6-mw.log; echo FAIL; exit 1; }
cd ~/aok-vm-bench && QEMU_AOK_PPC_MW=0 bash ctx/ctx-test.sh build-tl | grep -v '^    ' | head -2
export XB_WAITS=20 XB_MODE=cpu
for rep in 1 2 3 4 5; do for v in mw1:tl:QEMU_AOK_PPC_MW=1 mw0:tl:QEMU_AOK_PPC_MW=0 b0b:b0b45c889e:QEMU_AOK_X=0; do
  IFS=: read n e x <<< "$v"; t=m-$n-r$rep
  echo "== $t $(date +%H:%M) load $(sysctl -n vm.loadavg)"
  XARGS="-smp 1" bash xb-auto.sh $t:$e:$x 2>&1 | grep -v '^$' | tail -2
done; done
echo M6-MW-DONE
