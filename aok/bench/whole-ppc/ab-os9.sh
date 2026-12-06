#!/bin/bash
# on MBP5: ab-os9.sh ROUNDS -- os9-work.sh's Mac OS 9 workload, one machine at a time, interleaved: base (4f3af25316,
# stitching), twi (whole-block engine with QEMU_AOK_WHOLE=0: twi and tw as gadgets only), whole (both).
H=$HOME/aok-hr; R=${1:-3}; cd $H
for r in $(seq $R); do
  for c in base twi whole; do
    case $c in
      base) b=$H/qa/q-pp-st; e=QEMU_AOK_X=1 ;;
      twi) b=$H/qa/q-pp-wb; e=QEMU_AOK_WHOLE=0 ;;
      whole) b=$H/qa/q-pp-wb; e=QEMU_AOK_X=1 ;;
    esac
    bash os9-work.sh ab$c$r $b $e > os9run/ab$c$r.out 2>&1
    echo "$c $r $(grep -h "^ab$c$r \(boot\|loop\|copy\)" os9run/ab$c$r.out | awk '{printf "%s=%s ", $2, ($2=="boot" ? $3 : $4)}') $(grep -h ' mem ' os9run/ab$c$r.out | awk '{printf "%s ", $3}')$(tail -1 os9run/ab$c$r.out)"
  done
done
echo AB-OS9-DONE
