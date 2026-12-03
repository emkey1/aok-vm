cd $(dirname $0); : > ab.txt
for k in 1 2 3; do
  AOKVM_ENV='"QEMU_AOK_NO_PAIRS":"1"' bash run.sh off 1; sed "s/^1 /$k /" off.txt >> ab.txt
  AOKVM_ENV= bash run.sh on 1; sed "s/^1 /$k /" on.txt >> ab.txt
done
python3 -B ~/git/aok-vm/aok/bench/lws/lwssum.py ab.txt; echo AB-DONE
