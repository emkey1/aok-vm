#!/bin/bash
# relay.sh LOCALPORT HOST PORT -- one connection at a time from 127.0.0.1:LOCALPORT to HOST:PORT, through nc
# (python may not reach link-local addresses on the cable; nc may)
f=$(mktemp -u); mkfifo $f; trap 'rm -f $f' EXIT
while true; do nc -l 127.0.0.1 $1 < $f | nc $2 $3 > $f; done
