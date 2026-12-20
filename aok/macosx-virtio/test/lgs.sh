#!/bin/bash
# lgs.sh CMD -- run a command in the Leopard guest (lvm.sh, port 2291) as mke.
exec ssh -o ConnectTimeout=20 -o UserKnownHostsFile=$HOME/osx-vgpu/known_hosts_leo -o HostKeyAlgorithms=+ssh-rsa -o PubkeyAcceptedAlgorithms=+ssh-rsa -i $HOME/.ssh/id_rsa_tiger -o IdentitiesOnly=yes -o LogLevel=ERROR -p ${PORT:-2291} mke@127.0.0.1 "$@"
