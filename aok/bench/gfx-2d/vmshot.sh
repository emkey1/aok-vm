#!/bin/bash
# vmshot.sh VM LABEL WAIT_S [ENV_JSON_MEMBERS] -- start a VM in the simulator, screenshot it after WAIT_S
G=$HOME/aok-vm-bench/gfx; D=$(cat $G/sim.udid); V=$1; L=$2
xcrun simctl terminate $D app.ish.aok.vm > /dev/null 2>&1
env=$(python3 -c 'import json,sys; e=json.loads("{"+sys.argv[1]+"}"); print(" ".join("SIMCTL_CHILD_%s=%s" % kv for kv in e.items()))' "$4")
env $env SIMCTL_CHILD_AOKVM_START="$V" xcrun simctl launch $D app.ish.aok.vm > /dev/null
sleep $3
xcrun simctl io $D screenshot $G/$L.png > /dev/null 2>&1
c=$(xcrun simctl get_app_container $D app.ish.aok.vm data)
grep -a -i -E "IOSurface|critical|scanout|error" "$c/Documents/$V.utm/Data/debug.log" 2>/dev/null | head -4 | cut -c1-200
xcrun simctl terminate $D app.ish.aok.vm > /dev/null 2>&1
echo "VMSHOT $L"
