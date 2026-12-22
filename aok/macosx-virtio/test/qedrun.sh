# qedrun.sh LABEL -- in the guest: QEDemo, 20 s each: moving and fading only; plus the cube; growing windows without the cube
Q=$HOME/qed/demo/QEDemo.app/Contents/MacOS/QEDemo
for v in "-grow NO -cube NO" "-grow NO -cube YES" "-grow YES -cube NO"; do
  echo "== $1: $v"; $Q -seconds 20 -windows 8 $v 2>&1 | grep -E "^windows|^cube:|Quartz"
done
