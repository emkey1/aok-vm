#!/bin/bash
# on MBP5: ctl2.sh -- the gates on build-tl (one CPU: ctxtest four ways, the kit's transcripts, vectest), then the
# control for two CPUs: build-tl with the pages never sent to the other CPU (build-tlc), under fx2.sh's stress.
export PATH=/opt/homebrew/bin:$PATH
W=$HOME/aok-vm-bench; cd $W
bash ctx/ctx-test.sh build-tl 2>&1 | grep -a "PASS\|FAIL"
bash fp/ppc-gates.sh build-tl 2>&1 | grep -v "Terminated\|many-"
bash i3/vec-gate.sh build-tl 2>&1 | grep -a "differ\|DONE"
# the control
[ -d src-tlc ] || git -C src-aok worktree add --detach ../src-tlc 58c886455a > /dev/null 2>&1
git -C src-tlc checkout -q -- . && git -C src-tlc checkout -q --detach 58c886455a && git -C src-tlc apply $W/prof/tl2.diff
python3 -I - src-tlc/target/ppc/helper_regs.c <<'PY'
import sys; p=sys.argv[1]; t=open(p).read(); old='tlb_flush_pages_all_contexts_others_synced(cs, pages, n);'
assert t.count(old)==1; open(p,'w').write(t.replace(old,'(void)n; /* CONTROL: not sent */'))
PY
mkdir -p build-tlc && cd build-tlc
[ -f build.ninja ] || ../src-tlc/configure --target-list=ppc-softmmu --without-default-features --enable-fdt=internal --enable-tcg --disable-werror --disable-docs --enable-tcg-threaded-interpreter --enable-aok-gadgets --enable-pixman --enable-slirp > configure.out 2>&1
ninja > ninja.out 2>&1 && echo "BUILD-OK build-tlc" || { echo "CONTROL BUILD FAILED"; grep -n error ninja.out | head; exit 1; }
cd $W
# fx2.sh's stress part alone, on build-tlc
sed -e 's/osx-run.sh fx tl /osx-run.sh fx tlc /' -e 's/^for v in new old new old; do/for v in; do/' prof/fx2.sh > prof/fx2c.sh
bash prof/fx2c.sh
echo CTL2-DONE
