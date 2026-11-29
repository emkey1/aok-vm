#!/bin/bash
# on MBP5: tl-build.sh -- the engine at fa91339fb7 plus tl/tl.diff (engine 58c886455a) (tlbie flushes its page in every TLB context) as src-tl / build-tl (PowerPC only).
export PATH=/opt/homebrew/bin:$PATH
set -e
W=$HOME/aok-vm-bench; cd $W
git -C src-aok fetch -q emkey1 aok-vm 2>/dev/null || true
git -C src-aok cat-file -e fa91339fb7 || { echo "no fa91339fb7"; exit 1; }
[ -d src-tl ] || git -C src-aok worktree add --detach ../src-tl fa91339fb7 > /dev/null 2>&1
git -C src-tl checkout -q -- . && git -C src-tl apply $W/tl/tl.diff (engine 58c886455a)
git -C src-tl diff --stat | tail -1
mkdir -p build-tl && cd build-tl
[ -f build.ninja ] || ../src-tl/configure --target-list=ppc-softmmu --without-default-features --enable-fdt=internal --enable-tcg --disable-werror --disable-docs --enable-tcg-threaded-interpreter --enable-aok-gadgets --enable-pixman --enable-slirp > configure.out 2>&1
ninja > ninja.out 2>&1 && echo "BUILD-OK build-tl" || { echo BUILD-FAILED; grep -n -E 'error|FAILED' ninja.out | head -30; }
grep -n "warning" ninja.out | grep -E "cputlb|aok/translate" | head
echo TL-BUILD-DONE
