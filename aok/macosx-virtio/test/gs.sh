#!/bin/bash
# gs.sh CMD... -- run a command in the Tiger build guest over ssh (port 2290), as timcook.
exec ssh -o ConnectTimeout=20 -o UserKnownHostsFile=$HOME/osx-vgpu/known_hosts -o HostKeyAlgorithms=+ssh-rsa -i $HOME/.ssh/id_rsa_tiger -o IdentitiesOnly=yes -o LogLevel=ERROR -p ${PORT:-2290} timcook@127.0.0.1 "$@"
