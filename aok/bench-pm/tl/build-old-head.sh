#!/bin/bash
# build-old-head.sh -- build-old from the engine's HEAD (the changes in the working tree set aside and put back)
export PATH=/opt/homebrew/bin:$PATH
set -e
cd ~/git/qemu-aok-vm
F=(accel/tcg/cputlb.c include/exec/cputlb.h target/ppc/helper_regs.c target/ppc/tcg/aok/translate.c)
S=~/aok-vm-bench/prof/runs-src; mkdir -p $S
for f in "${F[@]}"; do cp "$f" "$S/$(echo $f | tr / _)"; git show "HEAD:$f" > "$f"; done
git diff --stat | tail -1
(cd ~/aok-vm-bench/build-old && nice ninja > ninja3.out 2>&1) && echo "build-old at $(git log --oneline -1 | cut -c1-10)"
for f in "${F[@]}"; do cp "$S/$(echo $f | tr / _)" "$f"; done
git diff --stat | tail -1
(cd ~/aok-vm-bench/build-tl && nice ninja > ninja5.out 2>&1) && echo "build-tl current"
