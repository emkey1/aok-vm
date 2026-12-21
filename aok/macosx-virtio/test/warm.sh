#!/bin/bash
# warm.sh TAG PORT BASE none|plain|gl [CPUS] [MEM] -- cold boot an overlay, then `reboot` in the guest up to R (2) times; does ssh return?
cd ~/osx-vgpu || exit 1
# (once run with all arguments in one word: the unquoted rm then deleted tiger-build.qcow2)
[ $# -ge 4 ] && [[ $1 =~ ^[a-z0-9]+$ ]] || { echo "usage: warm.sh TAG PORT BASE none|plain|gl"; exit 1; }
T=$1; export PORT=$2 CPUS=${5:-2} MEM=${6:-1536}; W=$HOME/osx-vgpu
S() { perl -e 'alarm 8; exec @ARGV' ssh -n -o ConnectTimeout=5 -o StrictHostKeyChecking=yes -o "HostKeyAlias=[127.0.0.1]:2290" -o UserKnownHostsFile=known_hosts -o HostKeyAlgorithms=+ssh-rsa -i ~/.ssh/id_rsa_tiger -o IdentitiesOnly=yes -o LogLevel=ERROR -p $PORT timcook@127.0.0.1 "$@" 2>/dev/null; }
rm -f "w-$T.ovl.qcow2"; ~/aok-vm-bench/build-tl/qemu-img create -q -f qcow2 -b "$W/$3" -F qcow2 "w-$T.ovl.qcow2"; export DISK="$W/w-$T.ovl.qcow2"
case $4 in none) export GPU=none;; gl) export GPU=virtio-gpu-gl-pci,id=vgpu ENGINE=$W/simqemu.sh SPICE=$W/w$T.spice VIRGL=$HOME/aok-vm-bench/virgl/out-be-ios_simulator-tci/lib; rm -f $SPICE;; esac
bash tvm.sh w$T >/dev/null; up() { t0=$(date +%s); for i in $(seq 1 60); do S true && { echo "$T $4: $1 ssh after $(( $(date +%s)-t0 ))s"; return 0; }; [ $(( $(date +%s)-t0 )) -gt ${LIM:-110} ] && break; sleep 2; done; echo "$T $4: $1 NO SSH"; return 1; }
up cold || exit; sleep 12
for r in $(seq 1 ${R:-2}); do S 'echo password | sudo -S -p "" reboot'; sleep 8; up "warm $r" || { for i in 1 2 3; do python3 -I qmp.py w$T.qmp hmp 'info registers -a' | grep -o "NIP [0-9a-f]*\|LR [0-9a-f]*\|MSR [0-9a-f]*\|DECR [0-9]*\|TB [0-9]* [0-9]*" | paste -s -d' ' -; sleep 1; done; exit; }; sleep 12; done
