#!/bin/bash
# leo-cpuline.sh PID MINUTES -- the QEMU's host CPU in each minute after its start
p=$1; prev=0
for m in $(seq 1 $2); do
  sleep 60
  t=$(ps -o time= -p $p | tr -d ' '); s=$(echo "$t" | awk -F: '{print $1*60+$2}')
  echo "min $m: $(echo "($s-$prev)/0.6" | bc)%"; prev=$s
done
echo CPULINE-DONE
