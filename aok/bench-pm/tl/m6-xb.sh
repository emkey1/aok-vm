#!/bin/bash
# Xbench CPU tests on m6, one machine at a time, engines interleaved, 1 and 2 CPUs.
cd ~/aok-vm-bench; export XB_WAITS=20
for rep in 1 2; do for smp in 1 2; do for e in tl 1fc7a15bf5 b0b45c889e; do
  t=m6-$e-c$smp-r$rep
  echo "== $t $(date +%H:%M) load $(sysctl -n vm.loadavg)"
  XARGS="-smp $smp" bash xb-auto.sh $t:$e 2>&1 | grep -v '^$' | tail -2
done; done; done
echo M6-XB-DONE
