#!/bin/bash
# on MBP5: fx2.sh -- Tiger on build-tl with two CPUs: new (page-wise tlbie, the other CPU told at the sync) and old
# (QEMU_AOK_TLBIE_GLOBAL=1) in turn, twice each: 300 fork+exec over ssh. Then on the new: fpmig for 300 s, and
# 6 minutes of fork+exec on both CPUs while checksums of system files are read again and compared.
export PATH=/opt/homebrew/bin:$PATH
cd ~/aok-vm-bench/macosx; P=~/aok-vm-bench/prof
O=(-n -o BatchMode=yes -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR -o ConnectTimeout=30 -o ServerAliveInterval=30 -p 2224)
boot() {  # ENV
  rm -f run-fx.log
  (KEEP=1 IMG=$PWD/work/tiger-final5.qcow2 nohup env $1 bash ../osx-run.sh fx tl 120 app -smp 2 -netdev user,id=n0,hostfwd=tcp:127.0.0.1:2224-:22 -device sungem,netdev=n0,mac=52:54:00:A0:C0:FA > run-fx.log 2>&1 &)
  until grep -q "left running" run-fx.log 2>/dev/null; do sleep 2; done
  u=; for i in $(seq 1 30); do for n in mke timcook; do ssh "${O[@]}" $n@127.0.0.1 true 2>/dev/null && { u=$n; return 0; }; done; sleep 10; done
  return 1
}
stop() { pid=$(grep "left running" run-fx.log | sed 's/.*pid //'); kill $pid; sleep 5; rm -f run/fx.qcow2; }
now() { python3 -c 'import time;print(time.time())'; }
for v in new old new old; do
  if [ $v = old ]; then e=QEMU_AOK_TLBIE_GLOBAL=1; else e=QEMU_AOK_X=0; fi
  boot $e || { echo "$v: no ssh"; stop; continue; }
  sleep 60
  echo "$v: cpus $(ssh "${O[@]}" $u@127.0.0.1 'sysctl -n hw.activecpu')"
  a=$(now); ssh "${O[@]}" $u@127.0.0.1 'i=0; while [ $i -lt 300 ]; do /usr/bin/true; i=$((i+1)); done'; b=$(now)
  echo "$v: fork+exec x300 $(python3 -c "print(round($b-$a,1))") s"
  stop
done
boot QEMU_AOK_X=0 || { echo "stress: no ssh"; stop; echo FX2-DONE; exit; }
sleep 30
scp -q -P 2224 -o BatchMode=yes -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR $P/fpmig $u@127.0.0.1:/tmp/fpmig
ssh "${O[@]}" $u@127.0.0.1 '/tmp/fpmig 300 6'
ssh "${O[@]}" $u@127.0.0.1 'cd /tmp; F="/usr/lib/libSystem.B.dylib /usr/bin/perl /usr/lib/libcrypto.0.9.7.dylib /usr/bin/ssh /bin/bash /usr/lib/libstdc++.6.dylib"; md5 -q $F > ref.txt
  churn() { e=$(( $(date +%s) + 360 )); while [ $(date +%s) -lt $e ]; do /usr/bin/true; /bin/ls / > /dev/null; done; }
  check() { e=$(( $(date +%s) + 360 )); n=0; bad=0; while [ $(date +%s) -lt $e ]; do md5 -q $F > now.$1; cmp -s ref.txt now.$1 || bad=$((bad+1)); n=$((n+1)); done; echo "checker $1: $n rounds, $bad wrong"; }
  churn & churn & check a & check b & wait; uptime'
ssh "${O[@]}" $u@127.0.0.1 'dmesg | grep -i -E "panic|fault|lock timeout" | tail -3'
grep -a "tlb contexts" qemu-fx.log run-fx.log 2>/dev/null | tail -1
stop
echo FX2-DONE
