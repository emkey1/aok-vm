#!/bin/bash
# glrun.sh DEVICE LABEL [setup] -- (TRACE="events": QEMU trace events into debug.log) gljob.sh in "GL Test ARM64" on an iPad. setup: the machine made from
# "Devuan Ultimate ARM64.utm" (in $W, from MBP5's engines/vms-arm64-devuan) and copied to the device whole,
# 1.2 GB; later runs copy only the job and an empty output disk. The machine runs the job and powers off;
# the output disk and QEMU's debug.log come back to $W/LABEL.tar and LABEL.log, and the job's log is printed.
D=$1; L=$2; W=$HOME/aok-vm-work/gl-test; R=/Users/mke/git/aok-vm/aok
B=$(cd "$(dirname "$0")" && pwd)
N="GL Test ARM64"; V="$W/$N.utm"
mkjob() {
    rm -rf $W/job && mkdir -p $W/job && command cp ${JOB:-$B/gljob.sh} $W/job/run.sh &&
        tar -cf "$V/Data/job.img" -C $W/job run.sh && dd if=/dev/zero bs=512 count=64 >> "$V/Data/job.img" 2>/dev/null
    dd if=/dev/zero of="$V/Data/out.img" bs=1m count=16 2>/dev/null
}
put() {
    xcrun devicectl device copy to --device $D --domain-type appDataContainer --domain-identifier app.ish.aok.vm \
        --source "$1" --destination "Documents/$N.utm/$2" 2>&1 | grep -q Path: || { echo "COPY-FAILED $2"; exit 1; }
}
# the machine's configuration, from the Ultimate's each time; TRACE: QEMU trace events to add
mkconf() {
    python3 - "$V" "$W/Devuan Ultimate ARM64.utm/config.plist" <<'PY'
import os, plistlib, sys, uuid
c = plistlib.load(open(sys.argv[2], "rb"))
c["Information"]["Name"] = "GL Test ARM64"
c["Information"]["UUID"] = "A0C0A0C0-0000-4000-8000-0000000000F4"
c["QEMU"]["AdditionalArguments"] = [a.replace('quiet"', 'quiet aokjob=vdb"') for a in c["QEMU"]["AdditionalArguments"]]
c["QEMU"]["AdditionalArguments"] += ['-msg timestamp=on'] + ['-trace ' + t for t in os.environ.get("TRACE", "").split()]
c["Sound"] = []
for i, n in enumerate(("job.img", "out.img")):
    c["Drive"].append({"ImageName": n, "ImageType": "Disk", "Interface": "VirtIO", "InterfaceVersion": 1,
                       "Identifier": str(uuid.UUID(int=0xA0C0A0C0_0000_4000_8000_0000000000F5 + i)).upper(),
                       "ReadOnly": i == 0})
plistlib.dump(c, open(sys.argv[1] + "/config.plist", "wb"))
PY
}
if [ "$3" = setup ]; then
    rm -rf "$V"; command cp -R "$W/Devuan Ultimate ARM64.utm" "$V"
    mkconf; mkjob
    xcrun devicectl device copy to --device $D --domain-type appDataContainer --domain-identifier app.ish.aok.vm \
        --source "$V" --destination "Documents/$N.utm" 2>&1 | grep -q Path: || { echo "COPY-FAILED bundle"; exit 1; }
else
    mkconf; mkjob; put "$V/config.plist" config.plist; put "$V/Data/job.img" Data/job.img; put "$V/Data/out.img" Data/out.img
fi
$R/app/start-vm.sh $D "$N" > /dev/null 2>&1 || { echo "launch failed"; exit 1; }
t0=$(date +%s)
# the job ends with the machine powered off: wait for out.img to hold a tar, up to 20 minutes
while [ $(( $(date +%s) - t0 )) -lt 1200 ]; do
    sleep 30
    xcrun devicectl device copy from --device $D --domain-type appDataContainer --domain-identifier app.ish.aok.vm \
        --source "Documents/$N.utm/Data/out.img" --destination $W/$L.tar > /dev/null 2>&1
    tar -tf $W/$L.tar 2>/dev/null | grep -q gl.log && break
    [ $(( ($(date +%s) - t0) % 120 )) -lt 30 ] && xcrun devicectl device capture screenshot --device $D \
        --destination $W/$L-$(( $(date +%s) - t0 )).png > /dev/null 2>&1
done
echo "GLRUN $L after $(( $(date +%s) - t0 )) s"
xcrun devicectl device copy from --device $D --domain-type appDataContainer --domain-identifier app.ish.aok.vm \
    --source "Documents/$N.utm/Data/debug.log" --destination $W/$L.log > /dev/null 2>&1
$R/app/start-vm.sh $D --stop > /dev/null 2>&1 &
tar -xOf $W/$L.tar gl.log 2>/dev/null || echo "GLRUN no log"
echo GLRUN-DONE
