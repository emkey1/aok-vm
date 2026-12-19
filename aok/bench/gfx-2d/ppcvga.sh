#!/bin/bash
# ppcvga.sh LABEL [ENV_JSON_MEMBERS] -- a big-endian 32-bit screen in AOK VM in the simulator: a mac99 with
# std VGA and no disk, whose OpenBIOS runs a Forth script from nvramrc. The script draws a red, a green and a
# blue box (BOXES=1: only them, to check the colours: screenshots LABEL-boxes-N.png), then fills the whole screen with
# a new grey every 8 ms for ever. Meanwhile: QEMU's refreshes, the app's CPU and (PROFILE=1) its stacks.
G=$HOME/aok-vm-bench/gfx; L=$1
D=$(cat $G/sim.udid)
wd() { perl -e 'alarm shift; exec @ARGV' "$@"; }
xcrun simctl boot $D 2>/dev/null; wd 120 xcrun simctl bootstatus $D > /dev/null 2>&1
xcrun simctl terminate $D app.ish.aok.vm > /dev/null 2>&1
c=$(xcrun simctl get_app_container $D app.ish.aok.vm data)
M="$c/Documents/PPC VGA Test.utm"
rm -rf "$M"; mkdir -p "$M/Data"
python3 - "$M" "$HOME/aok-vm-bench/engines/vms/AOK RISC-V Display.utm/config.plist" <<'PY'
import os, plistlib, sys
c = plistlib.load(open(sys.argv[2], "rb"))
c["Information"]["Name"] = "PPC VGA Test"
c["Information"]["UUID"] = "A0C0A0C0-0000-4000-8000-0000000000F3"
c["Information"]["Icon"] = "mac"
c["System"].update(Architecture="ppc", Target="mac99", CPU="default", CPUCount=1, MemorySize=512)
c["Drive"] = []; c["Network"] = []; c["Sound"] = []; c["Serial"] = []
c["Input"]["UsbBusSupport"] = "2.0"
c["Display"] = [{"Hardware": "VGA", "DynamicResolution": False, "UpscalingFilter": "Linear",
                 "DownscalingFilter": "Linear", "NativeResolution": False}]
# OpenBIOS reads hex. box ( colour x y -- ): a 64-pixel square, one big-endian l! a pixel.
rc = (": box 40 0 do 40 0 do 2 pick frame-buffer-adr 2 pick j + line-bytes * + 3 pick i + 4 * + l! "
      "loop loop drop drop drop ; "
      ": pnt frame-buffer-adr line-bytes screen-height * rot fill ; "
      ": go 0 begin dup pnt 20 + ff and 8 ms again ; "
      ": t ff0000 10 10 box ff00 60 10 box ff b0 10 box %s ; " % ("" if os.environ.get("BOXES") else "go"))
# nvramrc runs before the display is up, so it only defines; boot-command runs t once it is (no quotes:
# UTM's argument splitting would break them)
c["QEMU"]["AdditionalArguments"] = [
    '-prom-env "use-nvramrc?=true"', '-prom-env "nvramrc=%s"' % rc, '-prom-env "boot-command=t"', '-g 1024x768x32',
    '-trace qemu_spice_display_refresh', '-msg timestamp=on'] + [
    '-trace ' + t for t in os.environ.get('TRACE', '').split()]
plistlib.dump(c, open(sys.argv[1] + "/config.plist", "wb"))
PY
env=$(python3 -c 'import json,sys; e=json.loads("{"+sys.argv[1]+"}"); print(" ".join("SIMCTL_CHILD_%s=%s" % kv for kv in e.items()))' "$2")
env $env SIMCTL_CHILD_AOKVM_START="PPC VGA Test" xcrun simctl launch $D app.ish.aok.vm > /dev/null
# OpenBIOS's boot-command comes some seconds in: a screenshot every 3 s, LABEL-boxes-N.png
for n in 1 2 3 4 5 6 7 8; do sleep 3; wd 60 xcrun simctl io $D screenshot $G/$L-boxes-$n.png > /dev/null 2>&1; done
sleep 6
pid=$(pgrep -f '[A]OK VM.app/AOK VM' | head -1)
cpu() { ps -o time= -p $pid | awk -F: '{ print $1 * 60 + $2 }'; }
c0=$(cpu)
[ -n "$PROFILE" ] && sample $pid 10 -file $G/$L.sample.txt > /dev/null 2>&1 &
sleep 20
c1=$(cpu)
wd 60 xcrun simctl io $D screenshot $G/$L-fill.png > /dev/null 2>&1
echo "$L CPU busy $(echo "($c1 - $c0) / 20 * 100" | bc -l | cut -c1-5)% of a core"
grep -a -E "Error|warn|nvramrc" "$M/Data/debug.log" | head -5 | cut -c1-200
xcrun simctl terminate $D app.ish.aok.vm > /dev/null 2>&1
echo "$L refresh $(python3 $G/refresh-stats.py "$M/Data/debug.log" 22 20)"
cp "$M/Data/debug.log" $G/$L.debug.log
[ -n "$PROFILE" ] && python3 $G/thread-busy.py $G/$L.sample.txt | head -8 | sed "s/^/$L /"
echo PPCVGA-DONE
