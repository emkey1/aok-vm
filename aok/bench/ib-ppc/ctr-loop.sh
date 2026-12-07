#!/bin/bash
# on MBP5: ctr-loop.sh TAG QEMU AT SECS [ENV...] -- os9-work.sh, and xctrace CPU Counters (default Bottlenecks
# mode) attached AT seconds in for SECS; trace in os9run/TAG.trace, the per-thread table in os9run/TAG.ctr.xml
H=$HOME/aok-hr; T=$1; Q=$2; AT=$3; S=$4; shift 4; cd $H; rm -rf os9run/$T.trace
( sleep $AT; p=$(pgrep -f "[q]mp-$T.sock" | head -1); [ $p ] && xcrun xctrace record --template 'CPU Counters' --attach $p --time-limit ${S}s --output os9run/$T.trace > os9run/$T.xr 2>&1; echo "xctrace rc=$? pid=$p" ) &
t0=$(date +%s); bash os9-work.sh $T $Q "$@" 2>&1 | while IFS= read -r l; do echo "$(( $(date +%s)-t0 )) $l"; done > os9run/$T.out
wait
xcrun xctrace export --input os9run/$T.trace --xpath '/trace-toc/run[@number="1"]/data/table[@schema="CounterMetricByThread"]' > os9run/$T.ctr.xml 2>&1
grep -a -E " (boot|loop|copy) " os9run/$T.out; python3 ctr-raw.py os9run/$T.ctr.xml; echo "CTR-$T-DONE"
