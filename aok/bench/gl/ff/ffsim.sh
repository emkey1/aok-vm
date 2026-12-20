#!/bin/bash
# ffsim.sh LABEL stock|ff -- the fixed-function GL job (ffjob.sh, ffgl.c) in a Devuan Ultimate ARM64 machine in
# AOK VM in this session's own simulator "AOK ff" (not the graphics session's "AOK gfx"), with the app's own
# virglrenderer (stock) or the patched one (ff: m6 fw-ff-ios_simulator-tci). Prints the job's log.
L=$1; FW=$2; W=$HOME/aok-vm-bench/ffsim; mkdir -p $W; cd $W || exit 1
N="${FFNAME:-FF Test}"; V="$W/$N.utm"; APPID=app.ish.aok.vm
DEV=$(xcrun simctl list devices | awk -F'[()]' '/AOK ff /{print $2; exit}')
if [ -z "$DEV" ]; then
    RT=$(xcrun simctl list runtimes | awk '/iOS 27/{print $NF; exit}')
    DEV=$(xcrun simctl create "AOK ff" "com.apple.CoreSimulator.SimDeviceType.iPad-Pro-13-inch-M5-16GB" "$RT") || exit 1
fi
xcrun simctl boot $DEV 2>/dev/null
if [ ! -d "$W/app-stock/AOK VM.app" ]; then
    SRC=$(xcrun simctl get_app_container 4AFFE84F-46AF-4FAC-BAB9-21BB484DD435 $APPID) || exit 1
    mkdir -p $W/app-stock && ditto "$SRC" "$W/app-stock/AOK VM.app"
fi
rm -rf "$W/inst-$FW"; mkdir -p "$W/inst-$FW"; ditto "$W/app-stock/AOK VM.app" "$W/inst-$FW/AOK VM.app"
if [ "$FW" = ff ]; then
    F="$W/inst-ff/AOK VM.app/Frameworks/virglrenderer.1.framework"
    [ -d "$F" ] || { echo "NO FRAMEWORK IN APP"; exit 1; }
    cp $W/fw-ff/virglrenderer.1.framework/virglrenderer.1 "$F/virglrenderer.1"
    codesign -f -s - "$F" > /dev/null 2>&1; codesign -f -s - --preserve-metadata=entitlements "$W/inst-ff/AOK VM.app" > /dev/null 2>&1
fi
xcrun simctl terminate $DEV $APPID 2>/dev/null
xcrun simctl install $DEV "$W/inst-$FW/AOK VM.app" || { echo INSTALL-FAILED; exit 1; }
DATA=$(xcrun simctl get_app_container $DEV $APPID data) || exit 1
U="${FFSRC:-$HOME/aok-vm-bench/engines/vms-arm64-devuan/Devuan Ultimate ARM64.utm}"
if [ ! -d "$DATA/Documents/$N.utm" ]; then
    mkdir -p "$DATA/Documents" && ditto "$U" "$DATA/Documents/$N.utm"
fi
V="$DATA/Documents/$N.utm"
python3 - "$V" "$U/config.plist" <<'PY'
import plistlib, sys, uuid
c = plistlib.load(open(sys.argv[2], "rb"))
c["Information"]["Name"] = sys.argv[1].split("/")[-1][:-4]
c["Information"]["UUID"] = str(uuid.uuid5(uuid.NAMESPACE_URL, sys.argv[1].split("/")[-1])).upper()
c["QEMU"]["AdditionalArguments"] = [a.replace('quiet"', 'quiet aokjob=vdb"') for a in c["QEMU"]["AdditionalArguments"]]
c["Sound"] = []
for i, n in enumerate(("job.img", "out.img")):
    c["Drive"].append({"ImageName": n, "ImageType": "Disk", "Interface": "VirtIO", "InterfaceVersion": 1,
                       "Identifier": str(uuid.UUID(int=0xA0C0A0C0_0000_4000_8000_0000000001F5 + i)).upper(),
                       "ReadOnly": i == 0})
plistlib.dump(c, open(sys.argv[1] + "/config.plist", "wb"))
print("aokjob" in " ".join(c["QEMU"]["AdditionalArguments"]) and "CONF-OK" or "CONF-NO-AOKJOB")
PY
rm -rf $W/job && mkdir -p $W/job && cp $W/ffjob.sh $W/job/run.sh && cp $W/ffgl.c $W/job/
tar -cf "$V/Data/job.img" -C $W/job run.sh ffgl.c && dd if=/dev/zero bs=512 count=64 >> "$V/Data/job.img" 2>/dev/null
dd if=/dev/zero of="$V/Data/out.img" bs=1m count=16 2>/dev/null
rm -f "$V/Data/debug.log"
SIMCTL_CHILD_AOKVM_START="$N" xcrun simctl launch --terminate-running-process $DEV $APPID > /dev/null || { echo LAUNCH-FAILED; exit 1; }
t0=$(date +%s)
while [ $(( $(date +%s) - t0 )) -lt 3000 ]; do
    sleep 20
    xcrun simctl io $DEV screenshot $W/$L-$(( $(date +%s) - t0 )).png > /dev/null 2>&1
    tar -tf "$V/Data/out.img" 2>/dev/null | grep -q ff.log && break
done
echo "FFSIM $L $FW after $(( $(date +%s) - t0 )) s"
xcrun simctl io $DEV screenshot $W/$L.png > /dev/null 2>&1
cp "$V/Data/debug.log" $W/$L.log 2>/dev/null
cp "$V/Data/out.img" $W/$L.tar
xcrun simctl terminate $DEV $APPID
tar -xOf $W/$L.tar ff.log 2>/dev/null || echo "FFSIM no log"
grep -c -i "cannot declare arrays" $W/$L.log; grep -i -m6 "cannot declare\|Dropping rendering\|FFGAME\|shader.*fail\|compile" $W/$L.log
echo FFSIM-DONE
