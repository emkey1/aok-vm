#!/bin/bash
# vkrun.sh DEVICE LABEL [BGAT [BGFOR]] (BGAT 0: no background) -- vkjob.sh in "GL Test ARM64" (glrun.sh setup puts the machine on the
# device) with Run in Background on; BGAT (240) seconds after the start the bench app comes to the front, so AOK
# VM goes to the background for BGFOR (25) seconds, then AOK VM comes back. The job's log and QEMU's debug.log
# come back to $W/LABEL.tar and LABEL.log, and the job's log is printed with the host times of the switch.
D=$1; L=$2; BGAT=${3:-240}; BGFOR=${4:-25}; W=$HOME/aok-vm-work/gl-test
B=$(cd "$(dirname "$0")" && pwd)
N="GL Test ARM64"; V="$W/$N.utm"
put() {
    xcrun devicectl device copy to --device $D --domain-type appDataContainer --domain-identifier app.ish.aok.vm \
        --source "$1" --destination "Documents/$N.utm/$2" 2>&1 | grep -q Path: || { echo "COPY-FAILED $2"; exit 1; }
}
rm -rf $W/job && mkdir -p $W/job && command cp ${JOB:-$B/vkjob.sh} $W/job/run.sh && command cp $B/vkloop.c $W/job/ &&
    tar -cf "$V/Data/job.img" -C $W/job run.sh vkloop.c && dd if=/dev/zero bs=512 count=64 >> "$V/Data/job.img" 2>/dev/null
dd if=/dev/zero of="$V/Data/out.img" bs=1m count=16 2>/dev/null
put "$V/Data/job.img" Data/job.img; put "$V/Data/out.img" Data/out.img
# start-vm.sh's launch, with the app's Run in Background setting on for this launch (an argument domain default)
xcrun devicectl device process launch --device $D --terminate-existing \
    --environment-variables "{\"AOKVM_START\":\"$N\"}" app.ish.aok.vm -RunInBackground YES > /dev/null 2>&1 ||
    { echo "launch failed"; exit 1; }
t0=$(date +%s)
if [ "$BGAT" != 0 ]; then
sleep $BGAT
echo "VKRUN background at $(( $(date +%s) - t0 )) s"
xcrun devicectl device process launch --device $D --terminate-existing \
    --environment-variables '{"AOKQ_HOLD_ONLY":"1","AOKQ_HOLD":"3600"}' app.ish.aok-qemu-bench > /dev/null 2>&1
sleep $BGFOR
xcrun devicectl device process launch --device $D app.ish.aok.vm -RunInBackground YES 2>&1 | grep -iE "error|fail" | head -2
echo "VKRUN foreground at $(( $(date +%s) - t0 )) s"
fi
while [ $(( $(date +%s) - t0 )) -lt 1200 ]; do
    sleep 30
    xcrun devicectl device copy from --device $D --domain-type appDataContainer --domain-identifier app.ish.aok.vm \
        --source "Documents/$N.utm/Data/out.img" --destination $W/$L.tar > /dev/null 2>&1
    # the job may save its log early; it is finished once the log's last line is VK ... done
    tar -xOf $W/$L.tar vk.log 2>/dev/null | grep -qE '^VK [0-9.]+ done' && break
done
echo "VKRUN $L after $(( $(date +%s) - t0 )) s"
xcrun devicectl device capture screenshot --device $D --destination $W/$L.png > /dev/null 2>&1
xcrun devicectl device copy from --device $D --domain-type appDataContainer --domain-identifier app.ish.aok.vm \
    --source "Documents/$N.utm/Data/debug.log" --destination $W/$L.log > /dev/null 2>&1
/Users/mke/git/aok-vm/aok/app/start-vm.sh $D --stop > /dev/null 2>&1 &
tar -xOf $W/$L.tar vk.log 2>/dev/null || echo "VKRUN no log"
echo VKRUN-DONE
