#!/bin/bash
# a10x-gi.sh CMD (as ~/osx-vgpu/gi.sh on m6; gis.sh is the same without -n, for stdin) -- on m6: run a command in Tiger GL on the A10X iPad (its port 2222), host key checked against this disk's.
cd ~/osx-vgpu; exec perl -e "alarm ${T:-60}; exec @ARGV" ssh -n -o StrictHostKeyChecking=yes -o "HostKeyAlias=[127.0.0.1]:2290" -o UserKnownHostsFile=known_hosts -o HostKeyAlgorithms=+ssh-rsa -i $HOME/.ssh/id_rsa_tiger -o IdentitiesOnly=yes -o LogLevel=ERROR -o ConnectTimeout=15 -p 2222 timcook@Michaels-BIG-iPad.local "$@"
