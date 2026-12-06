#!/bin/bash
# on MBP5: build-wbc.sh -- the control: src-wbk with genblock.py's slow paths not loading the pool again, in b-wbc
export PATH=/opt/homebrew/bin:$PATH
cd ~/aok-hr
rsync -a src-wbk/ src-wbc/
cd src-wbc/target/ppc/tcg/aok
perl -pi -e 's/^(\s+)def reload\(self\):/$1def reload(self):\n$1    return []/' genblock.py
grep -c 'return \[\]' genblock.py
python3 -I genblock.py block-table.txt
cd ~/aok-hr
if [ ! -f b-wbc/build.ninja ]; then
  mkdir -p b-wbc && (cd b-wbc && ../src-wbc/configure --python=/opt/homebrew/bin/python3.12 --target-list=ppc-softmmu \
    --without-default-features --enable-fdt=internal --enable-tcg --disable-werror --disable-docs \
    --enable-tcg-threaded-interpreter --enable-aok-gadgets --enable-pixman > ../b-wbc-conf.log 2>&1) || { echo CONF-FAIL; exit 1; }
fi
(cd b-wbc && ninja qemu-system-ppc > ../b-wbc.log 2>&1) && echo BUILD-WBC-OK || { grep -m10 'error:' b-wbc.log; echo BUILD-WBC-FAIL; }
