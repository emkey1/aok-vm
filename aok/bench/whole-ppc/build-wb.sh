#!/bin/bash
# on MBP5: build-wb.sh -- PPC-only build of src-wb (whole-block gadgets) in b-wb
export PATH=/opt/homebrew/bin:$PATH
cd ~/aok-hr
if [ ! -f b-wb/build.ninja ]; then
  mkdir -p b-wb && cd b-wb && ../src-wb/configure --python=/opt/homebrew/bin/python3.12 --target-list=ppc-softmmu \
    --without-default-features --enable-fdt=internal --enable-tcg --disable-werror --disable-docs \
    --enable-tcg-threaded-interpreter --enable-aok-gadgets --enable-pixman > ../b-wb-conf.log 2>&1 || { echo CONF-FAIL; exit 1; }
  cd ..
fi
cd b-wb && ninja qemu-system-ppc > ../b-wb.log 2>&1 && echo BUILD-OK || { grep -m20 -i 'error' ../b-wb.log; echo BUILD-FAIL; }
