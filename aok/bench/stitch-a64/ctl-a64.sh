cd ~/aok-hr; f=src-st/accel/tcg/aok.c; cp $f /tmp/aok.c.keep
perl -0pi -e 's/if \(f && aok_op_slot\(/if (0 && f && aok_op_slot(/' $f; grep -c "if (0 && f" $f
export PATH=/opt/homebrew/bin:$PATH; (cd b-st && ninja qemu-system-aarch64 > ninja-ctl.log 2>&1) || { echo CTL-BUILD-FAIL; cp /tmp/aok.c.keep $f; exit 1; }
cp b-st/qemu-system-aarch64-unsigned qa/q-a64-ctl; cp /tmp/aok.c.keep $f
(cd b-st && ninja qemu-system-aarch64 > ninja.log 2>&1) && echo RESTORED
cd ~/aok-vm-bench; export QBIN=$HOME/aok-hr/qa/q-a64-ctl
a() { ./a64run.sh "$@" > /dev/null 2>&1; }
a ctl-a1 check,fptest,memtest 1500 QEMU_AOK=1 & A64_SMP=4 a ctl-a4 check,stress,memtest 1500 QEMU_AOK=1 & wait
./a64cmp.sh ctl-a1 st-t1; ./a64cmp.sh ctl-a4 st-t4; echo CTL-DONE
