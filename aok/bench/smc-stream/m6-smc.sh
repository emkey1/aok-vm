#!/bin/bash
# x86 timing of the SMC fix on m6: c2bfa4c017 (before) against 182da19cb2 (fix), lws 19 workloads, 5 rounds.
export PATH=/opt/homebrew/bin:$PATH
cd ~/aok-vm-bench; set -e
rm -rf src-x0 src-x1; rsync -a src-rvd/ src-x0/; rsync -a src-x0/ src-x1/
(cd src-x1 && git apply --whitespace=nowarn ~/rv3/p-c2b-182.diff) || { echo PATCH-FAIL; exit 1; }
CONF="--python=/opt/homebrew/bin/python3.12 --target-list=x86_64-softmmu --without-default-features --enable-fdt=internal --enable-tcg --disable-werror --disable-docs --enable-tcg-threaded-interpreter --enable-aok-gadgets --enable-pixman"
for v in x0 x1; do
  rm -rf b-$v; mkdir -p b-$v; (cd b-$v; ../src-$v/configure $CONF > conf.log 2>&1) || { tail b-$v/conf.log; echo CONF-FAIL $v; exit 1; }
  (cd b-$v && ninja qemu-system-x86_64 > ninja.log 2>&1) || { grep -E "error|FAILED" b-$v/ninja.log | head; echo BUILD-FAIL $v; exit 1; }
  echo BUILT $v
done
set +e
ln -sfn ~/aok-vm-bench/src-x0 ~/aok-x86w/src-aok
W=~/aok-x86w SMP=1 caffeinate -ims bash lws/lws.sh smcx 5 x86_64 before=$HOME/aok-vm-bench/b-x0/qemu-system-x86_64: fix=$HOME/aok-vm-bench/b-x1/qemu-system-x86_64: > ~/aok-x86w/smcx.log 2>&1
echo M6-SMC-DONE
