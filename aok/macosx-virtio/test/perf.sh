#!/bin/bash
# perf.sh TAG DISPLAY -- on m6: QEMU's host CPU over 30 s with the guest idle, then over a 20 s
# full-screen fill of guest display DISPLAY (dispctl fill), with the fill rate the guest reports.
cd ~/osx-vgpu; T=$1; D=${2:-0}
GS=./gs.sh; [ "$OS" = leo ] && GS=./lgs.sh   # OS=leo: the Leopard machine
pid=$(pgrep -f "[q]emu-system-ppc.*$T.qmp")
cpu() { ps -o cputime= -p $pid | awk -F'[:.]' '{ if (NF==4) print $1*3600+$2*60+$3+$4/100; else print $1*60+$2+$3/100 }'; }
uptime | sed 's/.*load/load/'
sleep 10; a=$(cpu); sleep 30; b=$(cpu)
echo "idle: QEMU $(echo "($b-$a)*100/30" | bc -l | cut -c1-5)% of a host core"
a=$(cpu); $GS "~/vg/tools/dispctl fill $D 20"; b=$(cpu)
echo "fill: QEMU $(echo "($b-$a)*100/20" | bc -l | cut -c1-5)% of a host core"
$GS "top -l 2 -s 5 | grep -E '^CPU usage' | tail -1"
