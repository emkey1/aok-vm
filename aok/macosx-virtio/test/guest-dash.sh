# guest-dash.sh -- in the guest: Dashboard with two widgets, added as a user would (open X.wdgt), then closed; pictures /tmp/x-d*.raw
cd ~/glre; W=$(ps axc | awk '/WindowServer/{print $1}')
cnt() { echo password | sudo -S -p "" cat /tmp/aokdw-$W.log | grep -E '^-- gpu' | tail -1; }
pic() { rm -f /tmp/aokgld-grab; sleep 1; cp /tmp/aokgld-grab.raw /tmp/x-$1.raw; }
cnt; touch /tmp/aokgld-grab
open "/Library/Widgets/World Clock.wdgt"; sleep 8; open /Library/Widgets/Calculator.wdgt; sleep 6; pic d1
touch /tmp/aokgld-grab; ./hotkey 111; sleep 2; pic d2
touch /tmp/aokgld-grab; ./hotkey 111; sleep 3; pic d3; ./hotkey 111; sleep 2
cnt; defaults read com.apple.dashboard layer-gadgets | grep -c path
cd /tmp; tar cf - x-d?.raw | gzip -1 > /tmp/x-d.tgz; echo DASH-END
