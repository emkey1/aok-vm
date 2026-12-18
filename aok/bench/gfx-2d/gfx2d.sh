#!/bin/bash
# gfx2d.sh LABEL [ENV_JSON_MEMBERS] -- the 2D display's frame rate in AOK VM in the simulator: the RISC-V
# display machine with a job that prints a counter to the console flat out, the simulator's screen recorded
# for 20 s meanwhile, and the distinct frames in it counted (frames.swift).
G=$HOME/aok-vm-bench/gfx; L=$1
D=$(cat $G/sim.udid)
wd() { perl -e 'alarm shift; exec @ARGV' "$@"; }
xcrun simctl boot $D 2>/dev/null; wd 120 xcrun simctl bootstatus $D > /dev/null 2>&1
xcrun simctl terminate $D app.ish.aok.vm > /dev/null 2>&1
c=$(xcrun simctl get_app_container $D app.ish.aok.vm data)
M="$c/Documents/GFX 2D Test.utm"
rm -rf "$M"; cp -R "$HOME/aok-vm-bench/engines/vms/AOK RISC-V Display.utm" "$M"
(cd $G && rm -rf job && mkdir job && { echo "RATE=${RATE:-0}"; cat ${JOB:-run.sh}; } > job/run.sh && tar -cf - -C job run.sh > job.tar && dd if=/dev/zero bs=512 count=64 >> job.tar 2>/dev/null)
cp $G/job.tar "$M/Data/job.img"
python3 - "$M" <<'PY'
import os, plistlib, sys
p = sys.argv[1] + "/config.plist"; c = plistlib.load(open(p, "rb"))
c["Information"]["Name"] = "GFX 2D Test"
c["Information"]["UUID"] = "A0C0A0C0-0000-4000-8000-0000000000F2"
c["QEMU"]["AdditionalArguments"] = [
    '-append "console=ttyS0 console=tty0 rdinit=/init quiet bench=none script=vda then=shell"',
    '-drive "file=%s/Data/job.img,if=virtio,format=raw,readonly=on"' % sys.argv[1],
    '-trace qemu_spice_display_refresh', '-msg timestamp=on'] + [
    '-trace ' + t for t in os.environ.get('TRACE', '').split()]
plistlib.dump(c, open(p, "wb"))
PY
env=$(python3 -c 'import json,sys; e=json.loads("{"+sys.argv[1]+"}"); print(" ".join("SIMCTL_CHILD_%s=%s" % kv for kv in e.items()))' "$2")
env $env SIMCTL_CHILD_AOKVM_START="GFX 2D Test" xcrun simctl launch $D app.ish.aok.vm > /dev/null
t0=$(date +%s)
# the counter starts 20 s after the guest's /init reaches the job; boot is about 15-30 s in the simulator
sleep 45
wd 60 xcrun simctl io $D screenshot $G/$L-before.png > /dev/null 2>&1
pid=$(pgrep -f '[A]OK VM.app/AOK VM' | head -1)
cpu() { ps -o time= -p $pid | awk -F: '{ print $1 * 60 + $2 }'; }
c0=$(cpu)
xcrun simctl io $D recordVideo --force $G/$L.mov > /dev/null 2>&1 & rp=$!
# PROFILE=1: the app's stacks sampled for 10 s meanwhile (sample(1)), to see where the time goes
[ -n "$PROFILE" ] && sample $pid 10 -file $G/$L.sample.txt > /dev/null 2>&1 &
sleep 20; kill -INT $rp; wait $rp 2>/dev/null
c1=$(cpu)
wd 60 xcrun simctl io $D screenshot $G/$L-after.png > /dev/null 2>&1
sleep 30     # the counter has stopped: an idle console with a blinking cursor
c2=$(cpu); sleep 20; c3=$(cpu)
wd 60 xcrun simctl io $D screenshot $G/$L-end.png > /dev/null 2>&1
echo "$L CPU busy $(echo "($c1 - $c0) / 20 * 100" | bc -l | cut -c1-5)% (20 s recorded; it includes the recorder's pull) idle $(echo "($c3 - $c2) / 20 * 100" | bc -l | cut -c1-5)% of a core"
grep -a -E "spice|qemu-system|-append|Error" "$M/Data/debug.log" | head -3 | cut -c1-300
xcrun simctl terminate $D app.ish.aok.vm > /dev/null 2>&1
# QEMU's refreshes a second: the counter's run, then the idle console (seconds after QEMU's first refresh)
echo "$L refresh busy $(python3 $G/refresh-stats.py "$M/Data/debug.log" 30 25)"
echo "$L refresh idle $(python3 $G/refresh-stats.py "$M/Data/debug.log" 95 15)"
[ -n "$TRACE" ] && echo "$L events busy $(python3 $G/event-stats.py "$M/Data/debug.log" 30 25 $TRACE)"
cp "$M/Data/debug.log" $G/$L.debug.log
$G/frames $G/$L.mov 1 0,660,32,760 | sed "s/^/$L /"
echo GFX2D-DONE
