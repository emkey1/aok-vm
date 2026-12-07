cd ~/aok-hr; mkdir -p ctl; cc -O2 -o ctl/ibctl ~/aok-hr/ibctl.c  # ibctl.c from this directory || exit 1
for m in p r; do
  rm -rf ctl/$m.trace; ctl/ibctl $m 8 & p=$!; sleep 1
  xcrun xctrace record --template 'CPU Counters' --attach $p --time-limit 4s --output ctl/$m.trace > ctl/$m.xr 2>&1; wait
  xcrun xctrace export --input ctl/$m.trace --xpath '/trace-toc/run[@number="1"]/data/table[@schema="CounterMetricByThread"]' > ctl/$m.xml
  echo "== $m"; python3 ctr-sum.py ctl/$m.xml
done; echo IBCTL-DONE
