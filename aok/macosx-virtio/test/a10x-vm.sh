#!/bin/bash
# a10x-vm.sh -- on m6: ~/osx-vgpu/a10x-vm/Tiger GL.utm for the A10X: the flattened Tiger disk (newest kext and plugin),
# virtio-gpu-gl-pci as the display the app shows, VGA second, two CPUs, 1 GB, debug log on.
set -e; W=$HOME/osx-vgpu; B=$HOME/aok-vm-bench; M="$W/a10x-vm/Tiger GL.utm"
rm -rf "$W/a10x-vm"; mkdir -p "$M/Data"; mv $W/a10x-tiger.qcow2 "$M/Data/hd.qcow2"
python3 -I - "$M" "$B/engines/vms/AOK RISC-V Display.utm/config.plist" <<'PY'
import plistlib, sys
c = plistlib.load(open(sys.argv[2], "rb"))
c["Information"].update(Name="Tiger GL", UUID="A0C0A0C0-0000-4000-8000-0000000000F8", Icon="mac")
c["System"].update(Architecture="ppc", Target="mac99", CPU="default", CPUCount=2, MemorySize=1024)
c["Drive"] = [{"ImageName": "hd.qcow2", "ImageType": "Disk", "Interface": "IDE", "InterfaceVersion": 1, "Identifier": "A0C0A0C0-0000-4000-8000-0000000001F8", "ReadOnly": False}]
c["Sound"] = []; c["Serial"] = []; c["Input"]["UsbBusSupport"] = "2.0"
d = {"DynamicResolution": False, "UpscalingFilter": "Linear", "DownscalingFilter": "Linear", "NativeResolution": False}
c["Display"] = [dict(d, Hardware="virtio-gpu-gl-pci"), dict(d, Hardware="VGA")]
c["Network"] = [{"Hardware": "sungem", "Mode": "Emulated", "MacAddress": "52:54:00:12:34:56", "IsolateFromHost": False}]
c["QEMU"]["AdditionalArguments"] = []
c["QEMU"]["DebugLog"] = True
plistlib.dump(c, open(sys.argv[1] + "/config.plist", "wb"))
print("config written")
PY
ls -la "$M" "$M/Data"
