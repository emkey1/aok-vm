#!/bin/bash
# Xbench's CPU tests alone on m6, one CPU, the three engines interleaved, five rounds: is GCD Loop slower?
cd ~/aok-vm-bench; export XB_WAITS=20 XB_MODE=cpu
for rep in 1 2 3 4 5; do for e in tl 1fc7a15bf5 b0b45c889e; do
  t=g-$e-r$rep
  echo "== $t $(date +%H:%M) load $(sysctl -n vm.loadavg)"
  XARGS="-smp 1" bash xb-auto.sh $t:$e 2>&1 | grep -v '^$' | tail -2
done; done
echo M6-GCD-DONE
