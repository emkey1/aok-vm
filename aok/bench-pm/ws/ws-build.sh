#!/bin/bash
# on MBP5: ws-build.sh COMMIT [DIFF] -- the engine at COMMIT (plus DIFF) as src-ws / build-ws, PowerPC only, slirp.
export PATH=/opt/homebrew/bin:$PATH
W=$HOME/aok-vm-bench; cd $W; c=$1
git -C src-aok fetch -q emkey1 aok-vm 2>/dev/null
[ -d src-ws ] || git -C src-aok worktree add --detach ../src-ws $c > /dev/null 2>&1
git -C src-ws checkout -q -- . && git -C src-ws checkout -q $c || { echo NO-COMMIT; exit 1; }
[ -n "$2" ] && { git -C src-ws apply $2 || { echo APPLY-FAIL; exit 1; }; }
git -C src-ws log -1 --oneline; git -C src-ws diff --stat | tail -1
mkdir -p build-ws && cd build-ws
[ -f build.ninja ] || ../src-ws/configure --python=/opt/homebrew/bin/python3.12 --target-list=ppc-softmmu --without-default-features --enable-fdt=internal --enable-tcg --disable-werror --disable-docs --enable-tcg-threaded-interpreter --enable-aok-gadgets --enable-pixman --enable-slirp > configure.out 2>&1 || { tail configure.out; echo CONF-FAIL; exit 1; }
ninja qemu-system-ppc qemu-img > ninja.out 2>&1 && echo "BUILD-OK build-ws" || { echo BUILD-FAILED; grep -n -E 'error|FAILED' ninja.out | head -30; }
echo WS-BUILD-DONE
