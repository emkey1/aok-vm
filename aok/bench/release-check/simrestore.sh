#!/bin/bash
# simrestore.sh UDID MACHINE.utm [BOOT_S] -- a machine boots, the app goes to the background and saves it, the app is
# ended and started again, and the machine must be back where it was: debug.log's snapshot-load and the picture 6 s
# after the start say so (a fresh boot is not done by then). The machine needs a qcow2 disk and no sound card.
D=$1; SRC=$2; B=${3:-45}; OUT=${OUT:-$HOME/aok-vm-bench/b18/out}; A=app.ish.aok.vm; mkdir -p "$OUT"
wd() { perl -e 'alarm shift; exec @ARGV' "$@"; }
n=$(basename "$SRC" .utm); T="rst $n"; f=rst_$(echo "$n" | tr -c 'A-Za-z0-9.\n' _)
xcrun simctl terminate "$D" $A > /dev/null 2>&1
c=$(xcrun simctl get_app_container "$D" $A data) || exit 1
M="$c/Documents/$T.utm"; rm -rf "$M"; cp -Rc "$SRC" "$M"
python3 -I - "$M/config.plist" "$T" <<'PY'
import plistlib, sys, uuid
c = plistlib.load(open(sys.argv[1], "rb"))
c["Information"]["Name"] = sys.argv[2]; c["Information"]["UUID"] = str(uuid.uuid4()).upper()
c["QEMU"]["DebugLog"] = True; c["Sound"] = []
plistlib.dump(c, open(sys.argv[1], "wb"))
PY
wd 20 xcrun simctl spawn "$D" defaults write $A AutosaveBackground -bool YES
SIMCTL_CHILD_AOKVM_START="$T" wd 30 xcrun simctl launch "$D" $A > /dev/null || { echo "$n: did not start"; exit 1; }
sleep "$B"; wd 20 xcrun simctl io "$D" screenshot "$OUT/$f-before.png" > /dev/null 2>&1
wd 30 xcrun simctl launch "$D" com.apple.Preferences > /dev/null
S=no; for i in $(seq 25); do sleep 1; grep -aq SuspendIdentifier "$M"/Data/snapshots.plist "$M"/snapshots.plist 2> /dev/null && { S="yes, after $i s"; break; }; done
sleep 2; cp "$M/Data/debug.log" "$OUT/$f-save.log" 2> /dev/null
wd 20 xcrun simctl terminate "$D" $A > /dev/null 2>&1; sleep 1
SIMCTL_CHILD_AOKVM_START="$T" wd 30 xcrun simctl launch "$D" $A > /dev/null
sleep 6; wd 20 xcrun simctl io "$D" screenshot "$OUT/$f-after.png" > /dev/null 2>&1
sleep 4; cp "$M/Data/debug.log" "$OUT/$f-load.log" 2> /dev/null
echo "$n: saved $S; snapshot-load in the second start's log: $(grep -ac snapshot-load "$OUT/$f-load.log"); running: $(xcrun simctl spawn "$D" launchctl list | grep -c "$A")"
xcrun simctl terminate "$D" $A > /dev/null 2>&1
