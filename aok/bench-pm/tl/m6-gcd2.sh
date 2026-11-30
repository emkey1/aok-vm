#!/bin/bash
# GCD Loop: the page cap (build-tl, 266cc522cf + cap) at 128 pages, at 512, at 2048 (266cc522cf's own), and 1fc7a15bf5.
cd ~/aok-vm-bench; export XB_WAITS=20 XB_MODE=cpu
for rep in 1 2 3 4; do for v in p128:tl:QEMU_AOK_CTX_PAGES=128 p2048:tl:QEMU_AOK_CTX_PAGES=2048 p512:tl:QEMU_AOK_CTX_PAGES=512 o1fc:1fc7a15bf5:QEMU_AOK_X=0; do
  IFS=: read n e x <<< "$v"; t=h-$n-r$rep
  echo "== $t $(date +%H:%M) load $(sysctl -n vm.loadavg)"
  XARGS="-smp 1" bash xb-auto.sh $t:$e:$x 2>&1 | grep -v '^$' | tail -2
done; done
echo M6-GCD2-DONE
