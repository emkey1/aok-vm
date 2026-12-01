#!/bin/bash
# on m6: m6-wc-build.sh COMMIT [DIFF] -- src-wc (a worktree of src-tl's repo) at COMMIT plus DIFF, built as build-wc:
# PowerPC only, with slirp (ssh into the guest).
export PATH=/opt/homebrew/bin:$PATH
W=$HOME/aok-vm-bench; cd $W; c=$1
git -C src-tl fetch -q origin aok-vm
[ -d src-wc ] || git -C src-tl worktree add --detach ../src-wc $c > /dev/null 2>&1
git -C src-wc checkout -q -- . && git -C src-wc checkout -q $c || { echo NO-COMMIT; exit 1; }
[ -n "$2" ] && { git -C src-wc apply $2 || { echo APPLY-FAIL; exit 1; }; }
for d in dtc berkeley-softfloat-3 berkeley-testfloat-3 keycodemapdb; do [ -f src-wc/subprojects/$d/meson.build -o -f src-wc/subprojects/$d/Makefile ] || { rm -rf src-wc/subprojects/$d; cp -R src-tl/subprojects/$d src-wc/subprojects/; }; done
git -C src-wc log -1 --oneline; git -C src-wc diff --stat | tail -1
mkdir -p build-wc && cd build-wc
[ -f build.ninja ] || ../src-wc/configure --python=/opt/homebrew/bin/python3.12 --target-list=ppc-softmmu --without-default-features --enable-fdt=internal --enable-tcg --disable-werror --disable-docs --enable-tcg-threaded-interpreter --enable-aok-gadgets --enable-pixman --enable-slirp > configure.out 2>&1 || { tail configure.out; echo CONF-FAIL; exit 1; }
nice ninja qemu-system-ppc > ninja.out 2>&1 && echo "BUILD-OK build-wc" || { echo BUILD-FAILED; grep -n -E 'error:|FAILED' ninja.out | head -30; }
echo WC-BUILD-DONE
