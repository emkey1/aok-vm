#!/bin/bash
# simboot.sh UDID MACHINE.utm [SECONDS] [FORWARD] -- one machine in AOK VM in a simulator, for a release: the bundle is
# cloned into the app under a name of its own, started by AOKVM_START, and pictured every quarter of SECONDS
# (90) into $OUT. FORWARD=HOST:GUEST adds a TCP port forward. Prints whether the app still runs, QEMU's version line
# of errors, and any crash report made meanwhile. Run one a simulator; several simulators at a time are fine.
D=$1; SRC=$2; S=${3:-90}; FWD=$4; OUT=${OUT:-$HOME/aok-vm-bench/b18/out}; mkdir -p "$OUT"
wd() { perl -e 'alarm shift; exec @ARGV' "$@"; }
n=$(basename "$SRC" .utm); T="chk $n"; f=$(echo "$n" | tr -c 'A-Za-z0-9.\n' _)
xcrun simctl boot "$D" 2> /dev/null; wd 120 xcrun simctl bootstatus "$D" > /dev/null 2>&1
xcrun simctl terminate "$D" app.ish.aok.vm > /dev/null 2>&1
c=$(xcrun simctl get_app_container "$D" app.ish.aok.vm data) || exit 1
M="$c/Documents/$T.utm"; mkdir -p "$c/Documents"; rm -rf "$M"; cp -Rc "$SRC" "$M"
python3 -I - "$M/config.plist" "$T" "$FWD" <<'PY'
import plistlib, sys, uuid
p, name, fwd = sys.argv[1:]
c = plistlib.load(open(p, "rb"))
c["Information"]["Name"] = name; c["Information"]["UUID"] = str(uuid.uuid4()).upper()
c["QEMU"]["DebugLog"] = True
if fwd:
    h, g = fwd.split(":")
    c["Network"][0]["PortForward"] = [{"Protocol": "TCP", "HostAddress": "127.0.0.1", "HostPort": int(h), "GuestPort": int(g)}]
plistlib.dump(c, open(p, "wb"))
PY
touch "$OUT/.$f"
SIMCTL_CHILD_AOKVM_START="$T" xcrun simctl launch "$D" app.ish.aok.vm > "$OUT/$f.launch" || exit 1
pid=$(awk '{print $NF}' "$OUT/$f.launch")
for i in 1 2 3 4; do sleep $((S / 4)); wd 20 xcrun simctl io "$D" screenshot "$OUT/$f-$i.png" > /dev/null 2>&1; done
kill -0 "$pid" 2> /dev/null && alive=running || alive=GONE
cp "$M/Data/debug.log" "$OUT/$f.log" 2> /dev/null
echo "$n: $alive after $S s; log $(wc -l < "$OUT/$f.log" | tr -d ' ') lines; errors: $(grep -aiE 'error|abort|assert|failed' "$OUT/$f.log" | grep -v 'Error: 0' | sort | uniq -c | sort -rn | head -3 | cut -c1-160 | tr '\n' '|')"
find ~/Library/Logs/DiagnosticReports -name 'AOK VM*' -newer "$OUT/.$f" 2> /dev/null
[ -n "$KEEP" ] || xcrun simctl terminate "$D" app.ish.aok.vm > /dev/null 2>&1
