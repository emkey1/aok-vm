#!/bin/bash
# on MBP5 or m6 (WS_IMG: the Tiger disk, if not work/tiger-final5.qcow2): ws.sh TAG ROUNDS SMP ENGINE:ENV [ENGINE:ENV ...] -- Tiger (tiger-final5) on each engine in turn,
# ROUNDS times, -smp SMP: the workload suite (ws-guest.sh) over ssh after a 60 s settle. Results in
# logs-ws/TAG.txt as "round engine env test seconds".
export PATH=/opt/homebrew/bin:$PATH
W=~/aok-vm-bench; cd $W/macosx; tag=$1; rounds=$2; smp=$3; shift 3
mkdir -p $W/logs-ws; out=$W/logs-ws/$tag.txt; : > $out
O=(-o BatchMode=yes -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR -o ConnectTimeout=30 -o ServerAliveInterval=30)
stop() { pid=$(grep "left running" run-ws.log | sed 's/.*pid //'); [ -n "$pid" ] && kill $pid; sleep 5; rm -f run/ws.qcow2; }
for r in $(seq 1 $rounds); do for v in "$@"; do IFS=: read e x <<< "$v"
  rm -f run-ws.log
  (KEEP=1 IMG=${WS_IMG:-$PWD/work/tiger-final5.qcow2} nohup env $x bash ../osx-run.sh ws $e 60 app -smp $smp -netdev user,id=n0,hostfwd=tcp:127.0.0.1:2224-:22 -device sungem,netdev=n0,mac=52:54:00:A0:C0:FA > run-ws.log 2>&1 &)
  until grep -q "left running" run-ws.log 2>/dev/null; do sleep 2; done
  u=; for i in $(seq 1 30); do for n in mke timcook; do ssh -n "${O[@]}" -p 2224 $n@127.0.0.1 true 2>/dev/null && { u=$n; break 2; }; done; sleep 10; done
  [ -z "$u" ] && { echo "$r $e no-ssh" | tee -a $out; stop; continue; }
  sleep 60
  scp -q -P 2224 "${O[@]}" $W/ws-guest.sh $u@127.0.0.1:/tmp/ws-guest.sh
  echo "== round $r $e $x $(date +%H:%M) host load $(sysctl -n vm.loadavg)"
  ssh -n "${O[@]}" -p 2224 $u@127.0.0.1 'sh /tmp/ws-guest.sh' 2>&1 | while read a b; do echo "$r $e $x $a $b" | tee -a $out; done
  stop
done; done
echo WS-DONE $tag
