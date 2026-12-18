#!/bin/bash
# x86 deep forwarding: build, whole-stream profiles, depth 1 and 15 tables, gates, controls A B C, HEAD build.
export PATH=/opt/homebrew/bin:$PATH
W=$HOME/aok-vm-bench; cd ~/aok-hr; A=$HOME/aok-hr/src-st/target/i386/tcg/aok
tar -x -m -f x86-dfw.tar -C src-st || { echo TAR-FAIL; exit 1; }
CONF="--python=/opt/homebrew/bin/python3.12 --target-list=x86_64-softmmu --without-default-features --enable-fdt=internal --enable-tcg --disable-werror --disable-docs --enable-tcg-threaded-interpreter --enable-aok-gadgets --enable-pixman"
bx() { (cd b-x86 && ninja qemu-system-x86_64 > ninja.log 2>&1) || { grep -E "error|FAILED" b-x86/ninja.log | head -20; echo "BUILD-FAIL $1"; return 1; }; }
mkdir -p b-x86; (cd b-x86; [ -f build.ninja ] || ../src-st/configure $CONF > conf.log 2>&1) || { echo CONF-FAIL; exit 1; }
bx prof || exit 1
grep -E "warning:" b-x86/ninja.log | grep -v "ld: warning" | grep -i aok | head -10
cp b-x86/qemu-system-x86_64 qa/q-x86-prof.new && mv -f qa/q-x86-prof.new qa/q-x86-prof
mkdir -p stx; nm b-x86/qemu-system-x86_64-unsigned > stx/nm.txt; echo BUILT-PROF
Q=$HOME/aok-hr/qa/q-x86-prof; E=QEMU_AOK_STITCH=0,QEMU_AOK_NO_PAIRS=1,QEMU_AOK_TBCOUNT_WORDS=1
for J in true forkexec shloop pipes pystart pydict pysort awkc sortu gz gunz xzc sha md5 findx treecopy tarx grepr coremark nbody; do
  n=$J; [ $J = true ] && n=boot
  d=stx/lws-$n; rm -rf $d; mkdir -p $d; cp lws/lws.sh lws/lwssum.py $d/
  sed "s/^for t in forkexec .*; do\$/for t in $J; do/" lws/lws-guest.sh > $d/lws-guest.sh
  grep -q "^for t in $J; do" $d/lws-guest.sh || { echo "SED-FAIL $J"; exit 1; }
  W=~/aok-hr/w SMP=1 PASSES=1 bash $d/lws.sh stx-$n 1 x86_64 x=$Q:$E,QEMU_AOK_TBCOUNT=$HOME/aok-hr/stx/$n.txt > stx/$n.log 2>&1
  echo "JOB $n $(ls -l stx/$n.txt 2>/dev/null | awk '{print $5}') $(grep -c BAD ~/aok-hr/w/logs-lws/stx-$n.txt)"
done
echo PROF-DONE
F=$(ls stx/*.txt | grep -v -E "boot|nm.txt|tab")
cp $A/stitch-table.txt stx/tab-head.txt
for D in 1 15; do
  python3.12 stitch3.py stx/nm.txt $A/pairs.txt $A $F --boot=stx/boot.txt --dump=1024:stx/tab-d$D.txt:all --maxlen=32 --depth=$D | tail -2
  echo "tab-d$D: $(wc -l < stx/tab-d$D.txt) lines, $(tr ' ' '\n' < stx/tab-d$D.txt | grep -c '+') forwarding tokens, $(tr ' ' '\n' < stx/tab-d$D.txt | grep -c '\.') deep"
done
for D in 1 15; do
  cp stx/tab-d$D.txt $A/stitch-table.txt; (cd $A && python3.12 genstitch.py stitch-table.txt) || { echo "GEN-FAIL $D"; exit 1; }
  bx d$D || exit 1
  cp b-x86/qemu-system-x86_64 qa/q-x86-d$D.new && mv -f qa/q-x86-d$D.new qa/q-x86-d$D; cp b-x86/qemu-system-x86_64-unsigned qa/q-x86-d$D-u
done
echo BUILT-D1-D15
cd $W; QEMU_AOK_STITCH_STATS=1 QBIN=$HOME/aok-hr/b-x86/qemu-system-x86_64-unsigned ./x64gate.sh 2400 2>/dev/null
grep -a "aok stitch" logs/x64/aok-g1.log logs/x64/aok-xt.log 2>/dev/null | tr -d '\r' | head -4
cd ~/aok-hr
xk() { cd $W; for t in g1:check,fptest,memtest xt:x86test; do
         QBIN=$HOME/aok-hr/b-x86/qemu-system-x86_64-unsigned ./x64run.sh c$1-${t%%:*} ${t#*:} 1200 > /dev/null 2>&1; ./x64cmp.sh c$1-${t%%:*} ref-${t%%:*}; done; cd ~/aok-hr; }
xctl() { cp $A/$2 /tmp/x86ctl.keep; perl -0pi -e "$3" $A/$2
  echo "control $1: $(cmp -s $A/$2 /tmp/x86ctl.keep && echo UNCHANGED || echo changed) $2"
  bx ctl-$1 && xk $1; cp /tmp/x86ctl.keep $A/$2; touch $A/$2; }
xctl A translate-x86.c 's/if \(e->c && e->c\[j\] && !x86_st_fwd_ok/if (0 && e->c && e->c[j] && !x86_st_fwd_ok/'
xctl B stitch.S.inc 's/^(\s+(?:mov [wx]\d+|sxtw x\d+)), ([wx])([1-4])$/"$1, $2".($3 % 4 + 1)/gme'
xctl C translate-x86.c 's/(static bool x86_st_writes\(uint8_t wr, const uint64_t \*st, uint64_t slot\)\n\{\n)/$1    return false;\n/'
bx restore && cmp -s b-x86/qemu-system-x86_64-unsigned qa/q-x86-d15-u && echo RESTORED-IDENTICAL || echo RESTORED-DIFFERS
mkdir -p b-x86-hd; (cd b-x86-hd; [ -f build.ninja ] || ../src-base/configure $CONF > conf.log 2>&1) || { echo HD-CONF-FAIL; exit 1; }
(cd b-x86-hd && ninja qemu-system-x86_64 > ninja.log 2>&1) || { echo HD-BUILD-FAIL; exit 1; }
cp b-x86-hd/qemu-system-x86_64 qa/q-x86-head.new && mv -f qa/q-x86-head.new qa/q-x86-head; echo BUILT-HEAD
echo X86-DFW-DONE
