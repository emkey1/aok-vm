#!/bin/bash
# on MBP5: build-wbk.sh -- the check engine: src-wb with a block table picked from the kit's own profile, in b-wbk
export PATH=/opt/homebrew/bin:$PATH
cd ~/aok-hr; K=${1:-6000}
rsync -a src-wb/ src-wbk/
python3 -I spp/pick-whole.py smac/nm.txt spp/genblock.py $K src-wbk/target/ppc/tcg/aok/block-table.txt smac/kit.txt | tail -2
(cd src-wbk/target/ppc/tcg/aok && python3 -I genblock.py block-table.txt)
if [ ! -f b-wbk/build.ninja ]; then
  mkdir -p b-wbk && (cd b-wbk && ../src-wbk/configure --python=/opt/homebrew/bin/python3.12 --target-list=ppc-softmmu \
    --without-default-features --enable-fdt=internal --enable-tcg --disable-werror --disable-docs \
    --enable-tcg-threaded-interpreter --enable-aok-gadgets --enable-pixman > ../b-wbk-conf.log 2>&1) || { echo CONF-FAIL; exit 1; }
fi
(cd b-wbk && ninja qemu-system-ppc > ../b-wbk.log 2>&1) && echo BUILD-WBK-OK || { grep -m10 'error:' b-wbk.log; echo BUILD-WBK-FAIL; }
