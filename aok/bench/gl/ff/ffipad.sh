#!/bin/bash
# ffipad.sh DEVICE LABEL -- on the Mac the iPad is connected to: ffgames.sh in "GL Test ARM64" (../glrun.sh DEVICE LABEL
# setup makes that machine once), and a picture of the iPad's screen every 7 s to ~/aok-vm-work/gl-test/LABEL-shots.
D=$1; L=$2; H=$(cd "$(dirname "$0")" && pwd); S=$HOME/aok-vm-work/gl-test/$L-shots; rm -rf "$S"; mkdir -p "$S"
( i=0; while [ ! -e "$S/end" ]; do sleep 7; i=$((i+1)); xcrun devicectl device capture screenshot --device $D \
    --destination "$S/$(printf %03d $i).png" > /dev/null 2>&1; done ) & 
JOB=$H/ffgames.sh bash "$H/../glrun.sh" $D $L; touch "$S/end"; wait
