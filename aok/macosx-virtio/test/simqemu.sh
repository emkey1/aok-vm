#!/bin/bash
# simqemu.sh ARGS... -- on m6: the GL-capable PowerPC engine (iOS Simulator build, ANGLE + virglrenderer) in the
# simulator "AOK vgpu" (its id in sim.udid), standalone, without the app. Use: ENGINE=./simqemu.sh GPU=virtio-gpu-gl-pci,id=vgpu tvm.sh ...
E=$HOME/aok-vm-bench/engines; S=$E/UTM/sysroot-ios_simulator-tci-arm64; O=${GLOUT:-$E/qemu-out-gfx-ios_simulator-tci}
export SIMCTL_CHILD_DYLD_LIBRARY_PATH=${VIRGL:+$VIRGL:}$O/lib:$S/lib SIMCTL_CHILD_DYLD_FRAMEWORK_PATH=$S/Frameworks
exec xcrun simctl spawn "$(cat $HOME/osx-vgpu/sim.udid)" $O/bin/qemu-system-ppc "$@" -spice unix=on,addr=${SPICE:-$HOME/osx-vgpu/gl.spice},disable-ticketing=on,gl=es
