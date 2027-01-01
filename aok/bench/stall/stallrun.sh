#!/bin/bash
# stallrun.sh UDID-FILE APP MACHINE.utm STALL_SECONDS OUTNAME [SECONDS] [STALL_AT]
W=$(cd "$(dirname "$0")" && pwd); mkdir -p $W/out; D=$(cat "$1" 2>/dev/null || echo "$1"); APP=$2; SRC=$3; n=$5; S=${6:-28}
xcrun simctl boot $D 2>/dev/null; xcrun simctl bootstatus $D >/dev/null 2>&1
xcrun simctl terminate $D app.ish.aok.vm >/dev/null 2>&1
xcrun simctl install $D "$APP" || exit 1
c=$(xcrun simctl get_app_container $D app.ish.aok.vm data); T="stall $n"; M="$c/Documents/$T.utm"; mkdir -p "$c/Documents"
rm -rf "$M"; cp -Rc "$SRC" "$M"
python3 -I - "$M/config.plist" "$T" <<'PY'
import plistlib, sys, uuid
p, name = sys.argv[1:]
c = plistlib.load(open(p, "rb")); c["Information"]["Name"] = name; c["Information"]["UUID"] = str(uuid.uuid4()).upper(); c["QEMU"]["DebugLog"] = True
plistlib.dump(c, open(p, "wb"))
PY
touch $W/out/.$n
SIMCTL_CHILD_TAPS="$TAPS" SIMCTL_CHILD_STALL_AT="$7" SIMCTL_CHILD_DYLD_INSERT_LIBRARIES=$W/stall.dylib SIMCTL_CHILD_STALL_SECONDS=$4 SIMCTL_CHILD_AOKVM_START="$T" \
  xcrun simctl launch --stdout=$W/out/$n.out --stderr=$W/out/$n.err $D app.ish.aok.vm $ARGS > $W/out/$n.launch
pid=$(awk '{print $NF}' $W/out/$n.launch)
for i in 1 2 3 4; do sleep $((S / 4)); xcrun simctl io $D screenshot $W/out/$n-$i.png >/dev/null 2>&1; done
kill -0 $pid 2>/dev/null && a=running || a=GONE
cp "$M/Data/debug.log" $W/out/$n.log 2>/dev/null
echo "== $n: $a"; grep -ahE 'STALL|DRIVE|already running|imed out|Loading qemu|ate reply|qemuHas|memory warning|error pausing' $W/out/$n.err | cut -c1-200 | head -20
find ~/Library/Logs/DiagnosticReports -name 'AOK VM*' -newer $W/out/.$n
xcrun simctl terminate $D app.ish.aok.vm >/dev/null 2>&1; echo STALL-DONE
