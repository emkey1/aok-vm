cd ~/aok-hr
W=~/aok-hr/w SMP=1 bash lws/lws.sh stab 5 x86_64 base=$HOME/aok-hr/q-base off=$HOME/aok-hr/q-st pass=$HOME/aok-hr/q-st:QEMU_AOK_STITCH=9 all=$HOME/aok-hr/q-st:QEMU_AOK_STITCH=1 half=$HOME/aok-hr/q-st:QEMU_AOK_STITCH=2 > stab.log 2>&1
echo STAB-DONE >> stab.log
