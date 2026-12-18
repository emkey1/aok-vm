#!/bin/bash
# m4run.sh LABEL [ENV_JSON_MEMBERS] -- gfx2d.sh on the M4 iPad: "GFX 2D Test" started by start-vm.sh, its
# screen recorded over USB for 20 s while the counter runs (ipadrec), then the app ended.
D=00008132-000948C93483001C; G=$HOME/aok-vm-work/gfx-m4; R=/Users/mke/git/aok-vm/aok; L=$1
AOKVM_ENV="$2" $R/app/start-vm.sh $D "GFX 2D Test" 2>&1 | grep -i -E "error|fail|locked" && exit 1
sleep 40
xcrun devicectl device capture screenshot --device $D --destination $G/$L.png > /dev/null 2>&1
$G/ipadrec "iPad (2)" 20 $G/$L.mov | grep -v "^IPADREC finished"
sleep 2
$R/app/start-vm.sh $D --stop > /dev/null 2>&1 &
sleep 8
echo "M4RUN-DONE $L"
