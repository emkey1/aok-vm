#!/bin/bash
# after ppc-dfw.sh: PowerPC timing, the reversed ARM64/RISC-V timing, then x86 (builds), then x86 timing. One at a time.
cd ~/aok-hr
until grep -q PPC-DFW-DONE ppc-dfw.log 2>/dev/null; do sleep 30; done
caffeinate -ims bash ab-pdfw.sh > ab-pdfw.log 2>&1
SMP=1 caffeinate -ims bash lws/lws.sh dfwa64r 5 aarch64 dfw=$HOME/aok-hr/qa/q-a64-dfw: head=$HOME/aok-hr/qa/q-a64-head: > dfwr.log 2>&1
SMP=1 caffeinate -ims bash lws/lws.sh dfwrvr 5 riscv64 dfw=$HOME/aok-hr/qa/q-rv-dfw: head=$HOME/aok-hr/qa/q-rv-head: >> dfwr.log 2>&1
echo DFWR-DONE >> dfwr.log
bash x86-dfw.sh > x86-dfw.log 2>&1
grep -q X86-DFW-DONE x86-dfw.log && W=~/aok-hr/w SMP=1 caffeinate -ims bash lws/lws.sh xdfw 5 x86_64 head=$HOME/aok-hr/qa/q-x86-head: d1=$HOME/aok-hr/qa/q-x86-d1: d15=$HOME/aok-hr/qa/q-x86-d15: > xdfw.log 2>&1
echo QUEUE2-DONE >> xdfw.log
