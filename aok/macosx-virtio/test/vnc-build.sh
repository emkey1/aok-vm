#!/bin/bash
# vnc-build.sh -- on m6: the gfx engine source (src-doze) as build-doze is, plus VNC, in ~/osx-vgpu/build-vnc.
set -e
export PATH=/opt/homebrew/bin:$PATH
mkdir -p ~/osx-vgpu/build-vnc && cd ~/osx-vgpu/build-vnc
[ -f build.ninja ] || ~/aok-vm-bench/src-doze/configure --python=/opt/homebrew/bin/python3.12 --target-list=ppc-softmmu --without-default-features --enable-fdt=internal --enable-tcg --disable-werror --disable-docs --enable-tcg-threaded-interpreter --enable-aok-gadgets --enable-pixman --enable-slirp --enable-trace-backends=log --enable-vnc > configure.log 2>&1
nice ninja qemu-system-ppc > ninja.log 2>&1
ls -la qemu-system-ppc && echo VNC-BUILT
