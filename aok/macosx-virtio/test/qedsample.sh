# qedsample.sh ARGS -- in the guest: QEDemo for 25 s with ARGS while sample(1) profiles WindowServer for 10 s
Q=$HOME/qed/demo/QEDemo.app/Contents/MacOS/QEDemo
$Q -seconds 25 -windows 8 $@ > /tmp/qed.out 2>&1 &
sleep 6; P=$(ps axc | awk '$5=="WindowServer"{print $1}')
echo password | sudo -S -p "" sample $P 10 -file /tmp/ws.sample > /dev/null 2>&1
wait; grep -E "^windows" /tmp/qed.out; wc -l /tmp/ws.sample
