#!/bin/bash
# a10x-wrap.sh -- on m6: the ppc device engine of ~/osx-vgpu/W wrapped as a framework, as wrap-dev.sh does,
# into ~/osx-vgpu/a10x-fw, with the patched virglrenderer framework next to it.
set -e
W=$HOME/aok-vm-bench; E=$W/engines; REAL=$E/UTM/sysroot-ios-tci-arm64; T=$HOME/osx-vgpu/a10x-scratch; O=$HOME/osx-vgpu/a10x-fw
rm -rf $T $O; mkdir -p $T/Frameworks $O; ln -s $REAL/lib $T/lib
for f in $REAL/Frameworks/*.framework; do ln -s $f $T/Frameworks/; done
rm -f $T/Frameworks/qemu-ppc-softmmu.framework
$E/UTM/scripts/fixup.sh -p ios-tci -s $T -m 15.0 $HOME/osx-vgpu/W/engines/qemu-out-ios-tci-gl/lib/libqemu-ppc-softmmu.dylib > /dev/null
cp -R $T/Frameworks/qemu-ppc-softmmu.framework $O/
cp -R $W/virgl/fw-be-ios-tci/virglrenderer.1.framework $O/
otool -L $O/qemu-ppc-softmmu.framework/qemu-ppc-softmmu | grep -i -E "virgl|epoxy|spice" 
otool -L $O/virglrenderer.1.framework/virglrenderer.1 | head -4
strings $O/qemu-ppc-softmmu.framework/qemu-ppc-softmmu | grep -c "aok: zero" || true
nm $O/qemu-ppc-softmmu.framework/qemu-ppc-softmmu | grep -c spice_agent_standin || true
echo WRAP-DONE
