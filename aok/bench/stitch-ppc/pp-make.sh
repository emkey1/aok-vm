export PATH=/opt/homebrew/bin:$PATH
cd ~/aok-hr && mkdir -p b-pp && cd b-pp
[ -f build.ninja ] || ../src-st/configure --python=/opt/homebrew/bin/python3.12 --target-list=ppc-softmmu --without-default-features --enable-fdt=internal --enable-tcg --disable-werror --disable-docs --enable-tcg-threaded-interpreter --enable-aok-gadgets --enable-pixman > configure.out 2>&1 || { tail -20 configure.out; echo CONF-FAIL; exit 1; }
ninja qemu-system-ppc > ninja.log 2>&1 || { grep -E "error|FAILED" ninja.log | head -30; echo BUILD-FAIL; exit 1; }
grep -E "warning:" ninja.log | grep -v "ld: warning" | grep -i aok | head -10; ls -la qemu-system-ppc-unsigned; echo BUILD-DONE
