#!/bin/bash
# RISC-V: head (aa1ff63735), dfw (c2bfa4c017), dfw code + depth-1 table. Build on m6 for timing there.
export PATH=/opt/homebrew/bin:$PATH
cd ~/aok-vm-bench; set -e
mk() { rm -rf $1; rsync -a --exclude .git src-1fc7a15bf5/ $1/; }
mk src-rvh; (cd src-rvh && git apply --whitespace=nowarn ~/rv3/p-1fc-aa1.diff) || { echo PATCH-FAIL-H; exit 1; }
rm -rf src-rvd; rsync -a src-rvh/ src-rvd/; (cd src-rvd && git apply --whitespace=nowarn ~/rv3/p-aa1-c2b.diff) || { echo PATCH-FAIL-D; exit 1; }
rm -rf src-rvd1; rsync -a src-rvd/ src-rvd1/
cp ~/rv3/rv-tab-d1.txt src-rvd1/target/riscv/tcg/aok/stitch-table.txt
(cd src-rvd1/target/riscv/tcg/aok && python3.12 genstitch.py stitch-table.txt)
echo SRC-READY
CONF="--python=/opt/homebrew/bin/python3.12 --target-list=riscv64-softmmu --without-default-features --enable-fdt=internal --enable-tcg --disable-werror --disable-docs --enable-tcg-threaded-interpreter --enable-aok-gadgets --enable-pixman"
for v in rvh rvd rvd1; do
  mkdir -p b-$v; (cd b-$v; [ -f build.ninja ] || ../src-$v/configure $CONF > conf.log 2>&1) || { tail b-$v/conf.log; echo CONF-FAIL $v; exit 1; }
  (cd b-$v && ninja qemu-system-riscv64 > ninja.log 2>&1) || { grep -E "error|FAILED" b-$v/ninja.log | head; echo BUILD-FAIL $v; exit 1; }
  echo BUILT $v
done
ln -sfn src-rvd src-aok
echo RV3-BUILT
