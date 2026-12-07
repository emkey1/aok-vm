#!/bin/bash
# on MBP5: ab-ua.sh ROUNDS -- os9-work.sh's Mac OS 9 workload, interleaved: whole (q-pp-wb, 20abf93d59) against ua
# (q-pp-ua: the same with the PowerPC gadgets' TLB probe taking unaligned accesses inside a page; QEMU_AOK_TLBPROF off)
H=$HOME/aok-hr; R=${1:-3}; cd $H
for r in $(seq $R); do
  for c in whole ua; do
    case $c in whole) b=$H/qa/q-pp-wb ;; ua) b=$H/qa/q-pp-ua ;; esac
    bash os9-work.sh ua$c$r $b QEMU_AOK_X=1 > os9run/ua$c$r.out 2>&1
    echo "$c $r $(grep -h "^ua$c$r \(boot\|loop\|copy\)" os9run/ua$c$r.out | awk '{printf "%s=%s ", $2, ($2=="boot" ? $3 : $4)}') $(grep -h ' mem ' os9run/ua$c$r.out | awk '{printf "%s ", $3}')$(tail -1 os9run/ua$c$r.out)"
  done
done
echo AB-UA-DONE
