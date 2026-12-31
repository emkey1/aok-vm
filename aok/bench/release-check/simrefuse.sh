#!/bin/bash
# simrefuse.sh UDID MACHINE.utm [BOOT_S] -- a saved state that QEMU refuses is kept: a machine is saved in the background as in
# simrestore.sh, then started with another memory size (which QEMU does not load the state into), then with its own again,
# and must come back as it was. Pictures of the refusal's message and of the end are in $OUT.
D=$1; SRC=$2; B=${3:-45}; OUT=${OUT:-$HOME/aok-vm-bench/b18/out}; A=app.ish.aok.vm; mkdir -p "$OUT"
wd() { perl -e 'alarm shift; exec @ARGV' "$@"; }
n=$(basename "$SRC" .utm); T="ref $n"; f=ref_$(echo "$n" | tr -c 'A-Za-z0-9.\n' _)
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
mem() { python3 -I - "$M/config.plist" "$1" <<'PY'
import plistlib, sys
c = plistlib.load(open(sys.argv[1], "rb")); c["System"]["MemorySize"] += int(sys.argv[2])
plistlib.dump(c, open(sys.argv[1], "wb"))
PY
}
start() { SIMCTL_CHILD_AOKVM_START="$T" wd 30 xcrun simctl launch "$D" $A > /dev/null; }
end() { wd 20 xcrun simctl terminate "$D" $A > /dev/null 2>&1; sleep 1; }
wd 20 xcrun simctl spawn "$D" defaults write $A AutosaveBackground -bool YES
start; sleep "$B"; wd 20 xcrun simctl io "$D" screenshot "$OUT/$f-before.png" > /dev/null 2>&1
wd 30 xcrun simctl launch "$D" com.apple.Preferences > /dev/null; sleep 12; end
mem 256; start; sleep 10; wd 20 xcrun simctl io "$D" screenshot "$OUT/$f-refused.png" > /dev/null 2>&1
cp "$M/Data/debug.log" "$OUT/$f-refused.log"; end
mem -256; start; sleep 6; wd 20 xcrun simctl io "$D" screenshot "$OUT/$f-after.png" > /dev/null 2>&1
sleep 4; cp "$M/Data/debug.log" "$OUT/$f-load.log"; end
echo "$n: refused start asked for the state $(grep -ac snapshot-load "$OUT/$f-refused.log") times, the start after it $(grep -ac snapshot-load "$OUT/$f-load.log") (0: it was forgotten)"
