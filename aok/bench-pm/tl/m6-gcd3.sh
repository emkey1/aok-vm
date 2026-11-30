#!/bin/bash
# GCD Loop at b0b45c889e, f6eb83651c (dirty-mode copies) and 1fc7a15bf5 (lmw/stmw, dcbz gadgets): which lost 5%?
cd ~/aok-vm-bench; export XB_WAITS=20 XB_MODE=cpu
for rep in 1 2 3 4; do for e in b0b45c889e f6eb83651c 1fc7a15bf5; do
  t=k-$e-r$rep
  echo "== $t $(date +%H:%M) load $(sysctl -n vm.loadavg)"
  XARGS="-smp 1" bash xb-auto.sh $t:$e 2>&1 | grep -v '^$' | tail -2
done; done
echo M6-GCD3-DONE
