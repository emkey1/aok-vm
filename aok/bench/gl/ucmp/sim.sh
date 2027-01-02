#!/bin/bash
# sim.sh LABEL UDID APP -- the job in a Devuan ARM64 machine in this app, in this simulator; out/LABEL.tar
L=$1; D=$2; APP=$3; W=$HOME/aok-vm-bench/b19; A=app.ish.aok.vm; cd $W || exit 1; mkdir -p out
U="$HOME/aok-vm-bench/engines/vms-arm64-devuan/Devuan Ultimate ARM64.utm"
xcrun simctl boot $D 2> /dev/null; xcrun simctl bootstatus $D > /dev/null 2>&1; xcrun simctl terminate $D $A > /dev/null 2>&1
xcrun simctl install $D "$APP" || exit 1
c=$(xcrun simctl get_app_container $D $A data); M="$c/Documents/b19.utm"; mkdir -p "$c/Documents"; rm -rf "$M"; cp -Rc "$U" "$M"
python3 -I - "$M/config.plist" <<'PY'
import plistlib, sys, uuid
p = sys.argv[1]; c = plistlib.load(open(p, "rb"))
c["Information"]["Name"] = "b19"; c["Information"]["UUID"] = str(uuid.uuid4()).upper(); c["Sound"] = []; c["QEMU"]["DebugLog"] = True
c["QEMU"]["AdditionalArguments"] = [a.replace('quiet"', 'quiet aokjob=vdb"') for a in c["QEMU"]["AdditionalArguments"]]
for i, n in enumerate(("job.img", "out.img")):
    c["Drive"].append({"ImageName": n, "ImageType": "Disk", "Interface": "VirtIO", "InterfaceVersion": 1, "Identifier": str(uuid.uuid4()).upper(), "ReadOnly": i == 0})
plistlib.dump(c, open(p, "wb")); print("aokjob" in " ".join(c["QEMU"]["AdditionalArguments"]) and "CONF-OK" or "CONF-BAD")
PY
mkdir -p job-$L; cp job.sh job-$L/run.sh; cp vsel.c mask.html ../ffsim/ffgl.c job-$L/
tar -cf "$M/Data/job.img" -C job-$L run.sh vsel.c mask.html ffgl.c; dd if=/dev/zero bs=512 count=64 >> "$M/Data/job.img" 2> /dev/null
dd if=/dev/zero of="$M/Data/out.img" bs=1m count=32 2> /dev/null
SIMCTL_CHILD_AOKVM_START=b19 xcrun simctl launch $D $A || exit 1
for i in $(seq 80); do sleep 10; tar -xOf "$M/Data/out.img" b19.log 2> /dev/null | grep -q B19-DONE && break; done
cp "$M/Data/out.img" out/$L.tar; cp "$M/Data/debug.log" out/$L.log; xcrun simctl terminate $D $A
echo "=== $L $(dwarfdump --uuid "$APP/Frameworks/virglrenderer.1.framework/virglrenderer.1" | awk '{print $2}')"; tar -xOf out/$L.tar b19.log
grep -a -i 'shader.*fail\|compile\|cannot\|illegal\|Unknown format\|context error' out/$L.log | sort | uniq -c | sort -rn | head -8
