#!/bin/bash
# m4trace.sh LABEL [ENV_JSON_MEMBERS] -- "GFX 2D Test" on the M4 with QEMU's refresh trace: started by
# start-vm.sh, ended 95 s later, its debug.log copied back; then refresh-stats.py over the counter's run
# (30-60 s after QEMU's first refresh) and the idle console after it (75-90 s).
D=00008132-000948C93483001C; G=$HOME/aok-vm-work/gfx-m4; R=/Users/mke/git/aok-vm/aok; L=$1
AOKVM_ENV="$2" $R/app/start-vm.sh $D "GFX 2D Test" > /dev/null 2>&1 || { echo "launch failed"; exit 1; }
sleep 50
xcrun devicectl device capture screenshot --device $D --destination $G/$L.png > /dev/null 2>&1
sleep 45
$R/app/start-vm.sh $D --stop > /dev/null 2>&1 &
sleep 6
xcrun devicectl device copy from --device $D --domain-type appDataContainer --domain-identifier app.ish.aok.vm \
    --source "Documents/GFX 2D Test.utm/Data/debug.log" --destination $G/$L.log > /dev/null 2>&1
echo "$L busy $($G/refresh-stats.py $G/$L.log 30 30)"
echo "$L idle $($G/refresh-stats.py $G/$L.log 75 15)"
