cd ~/aok-hr
W=~/aok-hr/w SMP=1 bash lws/lws.sh hrab 5 x86_64 base=$HOME/aok-hr/q-base off=$HOME/aok-hr/q-hr on=$HOME/aok-hr/q-hr:QEMU_AOK_HR=1 basenp=$HOME/aok-hr/q-base:QEMU_AOK_NO_PAIRS=1 onnp=$HOME/aok-hr/q-hr:QEMU_AOK_HR=1,QEMU_AOK_NO_PAIRS=1 > ab.log 2>&1
echo AB-DONE >> ab.log
