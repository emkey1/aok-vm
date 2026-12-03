D=00008132-000948C93483001C; S=$(cd $(dirname $0)&&pwd); cd $S
for x in 64 32; do xcrun devicectl device copy to --device $D --domain-type appDataContainer --domain-identifier app.ish.aok.vm --source "$(ls -d $S/d$x/vms/*.utm)" --destination "Documents/$(basename "$(ls -d $S/d$x/vms/*.utm)")" 2>&1 | grep -E "Path|rror"; done
for x in 32 64; do
 [ $x = 64 ] && { N="AOK Bench x86 4 CPU"; P=4558; } || { N="AOK Bench x86 32-bit 4 CPU"; P=4559; }
 : > r$x.txt
 for k in 1 2 3; do v="off on"; [ $k = 2 ] && v="on off"
 for m in $v; do e=; [ $m = off ] && e='"QEMU_AOK_NO_PAIRS":"1"'
  for t in 1 2 3; do
   AOKVM_ENV="$e" bash ~/git/aok-vm/aok/app/start-vm.sh $D "$N" > start.log 2>&1 || { echo "launch failed $x $k $m"; tail -2 start.log; sleep 8; continue; }
   for i in $(seq 40); do nc -z -G 3 100.80.152.33 $P 2>/dev/null && break; sleep 1; done
   python3 rd.py $P raw.$x.$m.$k; grep -aq LWS-END raw.$x.$m.$k && break; echo "INCOMPLETE $x $k $m try $t"; cp raw.$x.$m.$k bad.$x.$m.$k.$t
  done
  tr -d '\r' < raw.$x.$m.$k | awk -v r=$k -v n=$m '/ROUND /{p=1} /^T /&&NF==3{print r,n,1,$2,$3} /^sum /{print r,n,"sum",$2,$3} /LWS-END/{print r,n,"end"}' >> r$x.txt
 done; done
 echo "== $x"; python3 -I ~/git/aok-vm/aok/bench/lws/lwssum.py r$x.txt
done; bash ~/git/aok-vm/aok/app/start-vm.sh $D --stop; echo ALL-DONE
