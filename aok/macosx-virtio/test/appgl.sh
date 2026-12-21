#!/bin/bash
# appgl.sh NAME [seconds] -- on m6: Tiger in AOK VM in the simulator "AOK vgpu", with virtio-gpu-gl-pci as its first display (the
# one the app shows), the patched virglrenderer in the app, and ssh on 2290. Screenshots shots/NAME-*.png
N=$1; W=$HOME/osx-vgpu; B=$HOME/aok-vm-bench; cd $W; D=$(cat sim.udid); ID=app.ish.aok.vm
xcrun simctl boot $D 2>/dev/null; perl -e 'alarm 120; exec @ARGV' xcrun simctl bootstatus $D >/dev/null 2>&1
A="$W/app/AOK VM.app"
if [ -n "$REINSTALL" ] || [ ! -d "$A" ]; then
  mkdir -p app; [ -d "$A" ] || ditto "$B/gfx/AOK VM.app" "$A"
  F="$A/Frameworks/virglrenderer.1.framework"; cp $B/virgl/fw-be-ios_simulator-tci/virglrenderer.1.framework/virglrenderer.1 "$F/virglrenderer.1"
  codesign -f -s - "$F" >/dev/null 2>&1; codesign -f -s - --preserve-metadata=entitlements "$A" >/dev/null 2>&1
  xcrun simctl install $D "$A" || exit 1
fi
xcrun simctl terminate $D $ID 2>/dev/null
C=$(xcrun simctl get_app_container $D $ID data) || exit 1
M="$C/Documents/Tiger GL.utm"; mkdir -p "$M/Data"
[ -f "$M/Data/hd.qcow2" ] || $B/build-tl/qemu-img create -q -f qcow2 -b $W/tiger-build.qcow2 -F qcow2 "$M/Data/hd.qcow2"
python3 -I - "$M" "$B/engines/vms/AOK RISC-V Display.utm/config.plist" "$W" <<'PY'
import plistlib, sys
c = plistlib.load(open(sys.argv[2], "rb"))
c["Information"].update(Name="Tiger GL", UUID="A0C0A0C0-0000-4000-8000-0000000000F7", Icon="mac")
c["System"].update(Architecture="ppc", Target="mac99", CPU="default", CPUCount=2, MemorySize=1536)
print("template drive", c["Drive"][:1], "net", c["Network"][:1], "disp", c["Display"][:1])
c["Drive"] = [{"ImageName": "hd.qcow2", "ImageType": "Disk", "Interface": "IDE", "InterfaceVersion": 1, "Identifier": "A0C0A0C0-0000-4000-8000-0000000001F7", "ReadOnly": False}]
c["Sound"] = []; c["Serial"] = []; c["Input"]["UsbBusSupport"] = "2.0"
d = {"DynamicResolution": False, "UpscalingFilter": "Linear", "DownscalingFilter": "Linear", "NativeResolution": False}
c["Display"] = [dict(d, Hardware="virtio-gpu-gl-pci"), dict(d, Hardware="VGA")]
c["Network"] = [{"Hardware": "sungem", "Mode": "Emulated", "MacAddress": "52:54:00:12:34:56", "IsolateFromHost": False,
  "PortForward": [{"Protocol": "TCP", "HostAddress": "127.0.0.1", "HostPort": 2290, "GuestPort": 22}]}]
c["QEMU"]["AdditionalArguments"] = ["-qmp unix:%s/app.qmp,server=on,wait=off" % sys.argv[3]]
c["QEMU"]["DebugLog"] = True
plistlib.dump(c, open(sys.argv[1] + "/config.plist", "wb"))
PY
rm -f app.qmp
SIMCTL_CHILD_AOKVM_START="Tiger GL" xcrun simctl launch --terminate-running-process $D $ID || exit 1
mkdir -p shots; t0=$(date +%s)
for i in $(seq 1 ${2:-40}); do ./gs.sh true 2>/dev/null && { echo "ssh after $(( $(date +%s)-t0 ))s"; break; }; sleep 2; done
sleep 8; xcrun simctl io $D screenshot shots/$N.png >/dev/null 2>&1
L="$M/Data/debug.log"; ls -la "$L"; head -c 3500 "$L"; echo; tail -5 "$L" | cut -c1-300
