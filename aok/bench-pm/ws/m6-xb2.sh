#!/bin/bash
# on m6: m6-xb2.sh -- Xbench, the day's engine (build-wc, 00ac8433d2) against b0b45c889e (the morning's), one
# machine at a time, interleaved, one CPU: the CPU/thread/memory tests and the Quartz/UI tests, two rounds each.
cd ~/aok-vm-bench; export XB_WAITS=20
for rep in 1 2; do for mode in all ui; do for e in wc b0b45c889e; do
  t=x2-$e-$mode-r$rep
  echo "== $t $(date +%H:%M) load $(sysctl -n vm.loadavg)"
  if [ $mode = ui ]; then XB_MODE=ui XARGS="-smp 1" bash xb-auto.sh $t:$e 2>&1 | grep -v '^$' | tail -1
  else XARGS="-smp 1" bash xb-auto.sh $t:$e 2>&1 | grep -v '^$' | tail -1; fi
done; done; done
echo M6-XB2-DONE
