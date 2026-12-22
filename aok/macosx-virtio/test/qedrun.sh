# qedrun.sh LABEL -- in the guest: QEDemo, 12 s each: moving and fading only; plus the cube; growing windows without the cube; 16 windows
Q=$HOME/qed/demo/QEDemo.app/Contents/MacOS/QEDemo
for v in "-grow NO -cube NO" "-grow NO -cube YES" "-grow YES -cube NO" "-grow NO -cube NO -windows 16"; do
  echo "== $1: $v"; $Q -seconds 12 $v 2>&1 | grep -E "^windows|^cube:|Quartz"
done
