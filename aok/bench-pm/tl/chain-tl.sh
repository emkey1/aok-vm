#!/bin/bash
# on MBP5: chain-tl.sh -- build-tl (tlbie flushes its page in every TLB context): ctxtest with and without the
# gadgets, two faults that must fail it, every PowerPC gate, the vector gates, and Mac OS 9.
export PATH=/opt/homebrew/bin:$PATH
W=$HOME/aok-vm-bench; T=$W/prof; cd $W; b=build-tl
bash ctx/ctx-test.sh $b 2>&1 | tail -4
# controls: (nopend) a context set aside is not told of the flush; (noapply) it is told, and not flushed on return
F=accel/tcg/cputlb.c; mkdir -p $T/q; cp src-tl/$F $T/cputlb.good.c
for v in nopend noapply; do
    cp $T/cputlb.good.c src-tl/$F
    python3 -I - src-tl/$F $v <<'PY'
import sys; p, v = sys.argv[1:]; t = open(p).read()
old = {'nopend': 'c->pend[c->npend++] = addr;', 'noapply': 'tlb_flush_page_locked(cpu, i, to->pend[j]);'}[v]
assert t.count(old) == 1; open(p, 'w').write(t.replace(old, ';'))
PY
    (cd $b && ninja > ninja-$v.out 2>&1) && cp $b/qemu-system-ppc-unsigned $T/q/qemu-$v || echo "$v: BUILD-FAILED"
done
cp $T/cputlb.good.c src-tl/$F; (cd $b && ninja > ninja.out 2>&1) && echo "restored and rebuilt" || echo "RESTORE BUILD FAILED"
clean() { tr -d '\r' | sed 's/\x1b\[[0-9;]*[A-Za-z]//g'; }
for v in nopend noapply; do
    $T/q/qemu-$v --version > /dev/null 2>&1
    ( sleep 4; echo 'xp /44wx 0x3000'; sleep 1; echo quit ) | QEMU_AOK=1 $T/q/qemu-$v -L $W/src-aok/pc-bios -M mac99 -m 128 -bios $W/ctx/ctxtest.bin -display none -serial none -monitor stdio 2>&1 | clean | python3 -I $W/ctx/ctxcheck.py "control $v"
done
bash fp/ppc-gates.sh $b 2>&1 | grep -v "Terminated\|many-"
bash i3/vec-gate.sh $b 2>&1 | grep -a "differ\|DONE"
bash av/av-gate.sh $b 2>&1 | grep -a "differ\|main loop\|DONE"
STEP=10 bash i3/os9-try.sh tl 60 > logs/os9-tl.log 2>&1; echo "os9 pictures: $(ls macos9/shots/try-tl-*.png 2>/dev/null | wc -l)"
echo CHAIN-TL-DONE
