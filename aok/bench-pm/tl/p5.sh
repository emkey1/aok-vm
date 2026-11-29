#!/bin/bash
# on the Air: p5.sh -- build-tl (victim TLBs of dirty modes only, tlbie flushes dirty modes only, lmw/stmw as
# lwz/stw gadgets): Xbench's CPU tests and then its UI tests, each sampled from the start (60 s), with
# QEMU_AOK_STATS=2; at most 10 waits for the result (Tiger's screensaver keeps the picture moving after).
W=$HOME/aok-vm-bench; cd $W/macosx
XB_WAITS=10 SAMPLE=pa SAMPLE_AT=1 SAMPLE_FOR=40 bash $W/xb-auto.sh pa:tl:QEMU_AOK_STATS=2 2>&1 | grep -a steady
cp run/sample-pa.txt run/p5-cpu.txt; cp run/qemu-pa.log run/p5-cpu.log; cp shots/pa-r.png shots/p5-cpu.png
XB_MODE=ui XB_WAITS=10 SAMPLE=pa SAMPLE_AT=1 SAMPLE_FOR=60 bash $W/xb-auto.sh pa:tl:QEMU_AOK_STATS=2 2>&1 | grep -a steady
cp run/sample-pa.txt run/p5-ui.txt; cp run/qemu-pa.log run/p5-ui.log; cp shots/pa-r.png shots/p5-ui.png
echo P5-DONE
