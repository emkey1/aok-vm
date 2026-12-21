#!/bin/bash
# sleep.sh TAG PORT plain|gl STEPS -- sleep/wake test of a throwaway guest. STEPS: main, accel (then WindowServer restart, Float), virgl
[ $# -ge 4 ] && [[ $1 =~ ^[a-z0-9]+$ ]] || { echo usage; exit 1; }
cd ~/osx-vgpu || exit 1; W=$PWD; TAG=$1; T=sl$1; export PORT=$2; STEPS=$4
case $3 in gl) export GPU=virtio-gpu-gl-pci,id=vgpu ENGINE=$W/simqemu.sh SPICE=$W/$T.spice VIRGL=$HOME/aok-vm-bench/virgl/out-be-ios_simulator-tci/lib; rm -f "$SPICE";; none) export GPU=none ENGINE=$W/build-tb/qemu-system-ppc;; *) export GPU=virtio-gpu-pci,id=vgpu ENGINE=$W/build-tb/qemu-system-ppc;; esac
SO=(-o ConnectTimeout=5 -o StrictHostKeyChecking=yes -o "HostKeyAlias=[127.0.0.1]:2290" -o UserKnownHostsFile=known_hosts -o HostKeyAlgorithms=+ssh-rsa -i $HOME/.ssh/id_rsa_tiger -o IdentitiesOnly=yes -o LogLevel=ERROR -p $PORT timcook@127.0.0.1)
S() { perl -e 'alarm shift; exec @ARGV' $1 ssh -n "${SO[@]}" "$2" 2>/dev/null; }
rm -f "$T.ovl.qcow2"; ~/aok-vm-bench/build-tl/qemu-img create -q -f qcow2 -b "$W/${BASE:-tiger-build.qcow2}" -F qcow2 "$T.ovl.qcow2"; DISK="$W/$T.ovl.qcow2" bash tvm.sh $T >/dev/null
for i in $(seq 1 40); do S 6 true && break; sleep 2; done; sleep 6
ssh "${SO[@]}" 'cat > glre/dispctl.c' < dispctl.c; S 20 'cd glre; cc -std=gnu99 -o dispctl dispctl.c -framework IOKit -framework ApplicationServices -framework CoreFoundation'
case $STEPS in *main*) S 10 'cd glre; ./dispctl main $(./dispctl list | awk "/vendor 0x4914/{print \$2}")' >/dev/null;; esac
case $STEPS in *accel*) S 80 'cd glre; ./vgset VirtioGPUAccelerator 1 >/dev/null; bash mode.sh float >/dev/null 2>&1';; *virgl*) S 80 'cd glre; ./vgset VirtioGPUAccelerator 1 > /dev/null; bash mode.sh virgl >/dev/null 2>&1';; esac
case $STEPS in *modes*) ssh "${SO[@]}" 'cat > glre/modes2.sh' < modes2.sh; S 40 'bash glre/modes2.sh' | tail -2 | cut -c1-80;; esac
b=$(S 10 'glre/dispctl list | grep -c id'); S 10 'osascript -e "tell app \"System Events\" to sleep"'; sleep 7; S 6 true && a=awake || a=asleep
python3 -I qmp.py $T.qmp send-key '{"keys":[{"type":"qcode","data":"shift"}]}' >/dev/null; sleep 5
l=$(S 15 'glre/dispctl list' | cut -c1-60 | grep -E "^display|modes" | sed 's/, 32 bpp.*//' | tr '\n' '|'); r=$(S 10 'osascript -e "tell app \"Finder\" to activate" && echo ok')
echo "$TAG [$3 $4]: $a; after key: modes: ${l:-STUCK}; WindowServer ${r:-STUCK}"
[ -n "$KEEP" ] || python3 -I qmp.py $T.qmp quit >/dev/null
