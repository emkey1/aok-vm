# drag.sh -- move the Finder's window 200 times; WindowServer CPU seconds, elapsed
W=$(ps axc | awk '/WindowServer/{print $1}'); c() { ps -o time -p $W | tail -1; }
osascript -e 'tell app "Finder" to activate' ; sleep 2
a=$(c); t0=$(perl -MTime::HiRes=time -e 'print time')
osascript -e 'tell app "Finder"
repeat with i from 1 to 200
set position of window 1 to {10 + (i mod 50) * 6, 60 + (i mod 40) * 5}
end repeat
set position of window 1 to {8, 60}
end tell'
t1=$(perl -MTime::HiRes=time -e 'print time'); b=$(c)
perl -e '($a,$b,$t0,$t1)=@ARGV; sub sec{my($m,$s)=split/:/,$_[0];$m*60+$s} printf "WindowServer %.2f s CPU, %.2f s elapsed\n", sec($b)-sec($a), $t1-$t0' $a $b $t0 $t1
