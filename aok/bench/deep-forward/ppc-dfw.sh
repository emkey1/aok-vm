#!/bin/bash
# PowerPC deep forwarding: build, gates, controls A B D, restore, HEAD baseline, Mac OS 9 on both.
export PATH=/opt/homebrew/bin:$PATH
W=$HOME/aok-vm-bench; cd ~/aok-hr
tar -x -m -f ppc-dfw.tar -C src-st || { echo TAR-FAIL; exit 1; }
CONF="--python=/opt/homebrew/bin/python3.12 --target-list=ppc-softmmu --without-default-features --enable-fdt=internal --enable-tcg --disable-werror --disable-docs --enable-tcg-threaded-interpreter --enable-aok-gadgets --enable-pixman"
bpp() { (cd b-pp && ninja qemu-system-ppc > ninja.log 2>&1) || { grep -E "error|FAILED" b-pp/ninja.log | head -20; echo "BUILD-FAIL $1"; return 1; }; }
bpp main || exit 1
grep -E "warning:" b-pp/ninja.log | grep -v "ld: warning" | grep -i aok | head -10
cp b-pp/qemu-system-ppc qa/q-pp-dfw.new && mv -f qa/q-pp-dfw.new qa/q-pp-dfw; cp b-pp/qemu-system-ppc-unsigned qa/q-pp-dfw-u
echo BUILT-DFW
mkdir -p b-pp-hd; ( cd b-pp-hd; [ -f build.ninja ] || ../src-base/configure $CONF > conf.log 2>&1 ) || { echo HD-CONF-FAIL; exit 1; }
(cd b-pp-hd && ninja qemu-system-ppc > ninja.log 2>&1) || { echo HD-BUILD-FAIL; exit 1; }
cp b-pp-hd/qemu-system-ppc qa/q-pp-head.new && mv -f qa/q-pp-head.new qa/q-pp-head
ln -sfn ~/aok-hr/b-pp-hd $W/build-pphd; echo BUILT-HEAD
bash gates-ppc.sh build-pst
# controls: each must fail the kit's gate
ext() { tr -d "\r" < "$1" | sed -n "/^BENCH-START/,/^BENCH-END/p" | grep -av "^RESULT\|^aok:\|^BENCH-START\|^WL "; }
kit() { L=$W/logs/build-ppctl; mkdir -p $L
  (cd $W; INITRD=$W/kit/ppc/initramfs-stress.cpio QBIN=$HOME/aok-hr/b-ppctl/qemu-system-ppc-unsigned ./ppc-run.sh 1 check,fptest,memtest,fpstress,heapstress,tlbfold $L/ctl-$1.log 1500 > /dev/null)
  ext $L/ctl-$1.log > $L/.a; ext $W/logs/build-pst/ppc-t.log > $L/.b; n=$(wc -l < $L/.a | tr -d ' ')
  if [ "$n" -gt 0 ] && cmp -s $L/.a $L/.b; then v="IDENTICAL (control PASSED: bad)"; else v="DIFFERENT (control failed: good)"; fi
  echo "control $1: $n lines $v; $(grep -a 'TIMEOUT\|aok stitch' $L/ctl-$1.log | tr -d '\r' | head -2 | tr '\n' ' ')"; }
mkdir -p b-ppctl; ln -sfn ~/aok-hr/b-ppctl $W/build-ppctl
ctl() { # name file perl-expr
  cp src-st/$2 /tmp/ppcctl.keep; perl -0pi -e "$3" src-st/$2
  echo "control $1: $(cmp -s src-st/$2 /tmp/ppcctl.keep && echo UNCHANGED || echo changed) $2"
  bpp ctl-$1 && cp b-pp/qemu-system-ppc-unsigned b-ppctl/ && kit $1
  cp /tmp/ppcctl.keep src-st/$2; touch src-st/$2; }
ctl A accel/tcg/aok.c 's/if \(s->shape\[x\] &&/if (0 && s->shape[x] &&/'
ctl B target/ppc/tcg/aok/stitch.S.inc 's/^(\s+mov w(?:6|9|10|11)), w([1-5])$/$1.", w".($2 % 5 + 1)/gme'
ctl D target/ppc/tcg/aok/stitch.S.inc 's/ldp x5, x8, \[sp, #32\]\n    ldp x3, x4, \[sp, #16\]\n    ldp x1, x2, \[sp\], #48/ldr x8, [sp, #40]\n    add sp, sp, #48/g'
bpp restore && cmp -s b-pp/qemu-system-ppc-unsigned qa/q-pp-dfw-u && echo RESTORED-IDENTICAL || echo RESTORED-DIFFERS
STATS=1 bash $W/i3/os9-try.sh pst 150
STATS=1 bash $W/i3/os9-try.sh pphd 150
echo PPC-DFW-DONE
