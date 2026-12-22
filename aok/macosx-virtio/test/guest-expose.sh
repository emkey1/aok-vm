# guest-expose.sh -- in the guest: Expose (F9, F10, F11) and Dashboard (F12) on the GPU path; pictures /tmp/x-*.raw, plugin counters and WindowServer CPU
cd ~/glre; W=$(ps axc | awk '/WindowServer/{print $1}')
cnt() { echo password | sudo -S -p "" cat /tmp/aokdw-$W.log | grep -E '^-- gpu|^-- float' | tail -2 | cut -c1-110; }
pic() { rm -f /tmp/aokgld-grab; sleep 1; cp /tmp/aokgld-grab.raw /tmp/x-$1.raw; }
on() { touch /tmp/aokgld-grab; }
echo "WindowServer $W, cpu $(ps -o time -p $W | tail -1)"; cnt
on; sleep 2; pic before
for k in "f9 101" "f10 109" "f11 103" "f12 111"; do set -- $k
  ./hotkey $2; on; sleep 4; pic $1
  ./hotkey $2; sleep 2; echo "$1 done, WindowServer $(ps axc | awk '/WindowServer/{print $1}')"
done
on; sleep 2; pic after; cnt; ls -la /tmp/x-*.raw; echo "cpu $(ps -o time -p $W | tail -1)"
echo password | sudo -S -p "" dmesg | grep -iE 'virtiogpu.*(err|fail|full|time)' | tail -3
