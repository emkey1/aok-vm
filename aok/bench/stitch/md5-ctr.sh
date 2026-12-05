cd ~/aok-hr; rm -rf /tmp/aok-ctr; mkdir -p /tmp/aok-ctr
for v in "base:q-base:X=1" "all:q-st3:QEMU_AOK_STITCH=1" "m32:q-st2:QEMU_AOK_STITCH=1,QEMU_AOK_STITCH_MAXLEN=32"; do
  n=${v%%:*}; r=${v#*:}; b=${r%%:*}; e=${r#*:}
  sed "s/^for t in forkexec .*; do\$/for t in md5; do/; s/-lt 24 ]; do md5sum/-lt 400 ]; do md5sum/" lws/lws-guest.sh > lws-md5/lws-guest.sh
  PASSES=1 TAG=ctr-$n R=1 W=~/aok-hr/w SMP=1 bash lws-md5/lws.sh ctr-$n 1 x86_64 x=$HOME/aok-hr/$b:$e > /tmp/aok-ctr/$n.log 2>&1 &
  p=; while [ -z "$p" ]; do sleep 0.2; p=$(pgrep -f "[a]ok-hr/$b -M q35"); done
  sleep 12; xcrun xctrace record --template 'CPU Counters' --attach $p --time-limit 4s --output /tmp/aok-ctr/$n.trace > /tmp/aok-ctr/$n.xr 2>&1
  echo "$n rc=$?"; tail -2 /tmp/aok-ctr/$n.xr; wait
done
xcrun xctrace export --input /tmp/aok-ctr/all.trace --toc | head -60
