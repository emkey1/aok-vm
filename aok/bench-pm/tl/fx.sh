#!/bin/bash
# on MBP5: fx.sh -- Tiger on build-tl, one CPU, alone, with the page-wise tlbie and with the old global flush
# (QEMU_AOK_TLBIE_GLOBAL=1), in turn twice each: over ssh, 300 runs of /usr/bin/true (fork and exec), and GCC 4.0
# compiling a C file five times. Seconds as the host measures them.
export PATH=/opt/homebrew/bin:$PATH
cd ~/aok-vm-bench/macosx
O=(-n -o BatchMode=yes -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR -o ConnectTimeout=30 -p 2224)
for v in new old new old; do
  if [ $v = old ]; then e=QEMU_AOK_TLBIE_GLOBAL=1; else e=QEMU_AOK_X=0; fi
  rm -f run-fx.log
  (KEEP=1 IMG=$PWD/work/tiger-final5.qcow2 nohup env $e bash ../osx-run.sh fx tl 120 app -netdev user,id=n0,hostfwd=tcp:127.0.0.1:2224-:22 -device sungem,netdev=n0,mac=52:54:00:A0:C0:FA > run-fx.log 2>&1 &)
  until grep -q "left running" run-fx.log 2>/dev/null; do sleep 2; done
  u=; for i in $(seq 1 20); do for n in mke timcook; do ssh "${O[@]}" $n@127.0.0.1 true 2>/dev/null && { u=$n; break 2; }; done; sleep 10; done
  [ -z "$u" ] && { echo "$v: no ssh"; continue; }
  sleep 60   # let the boot's own work settle
  ssh "${O[@]}" $u@127.0.0.1 'printf "int f(int x){int s=0;for(int i=0;i<x;i++)s+=i*i;return s;}\n#include <stdio.h>\nint main(){printf(\"%%d\\n\",f(10));return 0;}\n" > /tmp/fx.c'
  t0=$(date +%s.%N 2>/dev/null || python3 -c 'import time;print(time.time())')
  a=$(python3 -c 'import time;print(time.time())')
  ssh "${O[@]}" $u@127.0.0.1 'i=0; while [ $i -lt 300 ]; do /usr/bin/true; i=$((i+1)); done'
  b=$(python3 -c 'import time;print(time.time())')
  ssh "${O[@]}" $u@127.0.0.1 'cd /tmp; for i in 1 2 3 4 5; do gcc -std=c99 -O2 -o fx fx.c || exit 1; done; ./fx'
  c=$(python3 -c 'import time;print(time.time())')
  echo "$v: fork+exec x300 $(python3 -c "print(round($b-$a,1))") s, gcc x5 $(python3 -c "print(round($c-$b,1))") s"
  pid=$(grep "left running" run-fx.log | sed 's/.*pid //'); kill $pid; sleep 5; rm -f run/fx.qcow2
done
echo FX-DONE
