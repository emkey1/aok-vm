# one.sh TAG: fresh disk, boot, memory score x8, AppleScript loop x3, folder copy
. /private/tmp/claude-501/-Users-mke-git-ish-AOK/7b3fb99e-2b30-444a-9291-e34744be360f/scratchpad/whole/a10x-lib.sh; T=$1; N="AOK Bench Mac OS 9"
bash ~/git/aok-vm/aok/app/start-vm.sh $D --stop >/dev/null 2>&1; sleep 3
xcrun devicectl device copy to --device $D --domain-type appDataContainer --domain-identifier app.ish.aok.vm --source "vms/$N.utm/Data/os9-hd.qcow2" --destination "Documents/$N.utm/Data/os9-hd.qcow2" 2>&1 | grep -q Path: || { echo "$T COPY-FAILED"; exit 1; }
bash ~/git/aok-vm/aok/app/start-vm.sh $D "$N" >/dev/null 2>&1 || { echo "$T LAUNCH-FAILED"; exit 1; }; t0=$(date +%s); up=
for i in $(seq 300); do cap b.png; ocr b.png | grep -aq 'Macintosh HD' && ocr b.png | grep -aq 'Special' && { up=$(( $(date +%s)-t0 )); break; }; done
echo "$T boot ${up:-NEVER}"; [ $up ] || exit 1
sleep 12
q click 190 152 sleep 2; cmd o; sleep 4; q click 313 112 sleep 2; cmd o; sleep 10
for i in 1 2 3 4 5 6 7 8 9 10; do q click 478 326 sleep 6; cap m.png; echo "$T mem $(ocr m.png | grep -a 'MB/sec' | head -1)"; done; cp m.png mem-$T.png
cmd q; sleep 3; q click 400 400 sleep 1 click 594 66 sleep 2; cmd o; sleep 3; q type appli sleep 2; cmd o; sleep 3; q type 'apple e' sleep 2; cmd o; sleep 3; q type applescr sleep 2; cmd o; sleep 3; q type script sleep 2; cmd o; sleep 8
scr() { # NAME TEXT: run it, read the dialog's number
 q click 100 200 sleep 1; cmd a; q type "$2" sleep 1; cmd r; s=$(date +%s)
 for i in $(seq 300); do cap d.png; ocr d.png | grep -aqE '^OK|Syntax Error|Cancel' && break; done; e=$(( $(date +%s)-s )); cp d.png $1-$T.png
 ocr d.png | grep -aq Error && echo "$T $1 ERROR-BOX"; echo "$T $1 guest $(ocr d.png | grep -aE '^[0-9 ]+$' | head -1) host $e"; q key ret sleep 3; }
L='set x to 7
set b to current date
repeat 3000000 times
set x to x * 31
set x to x mod 1009
end repeat
set c to current date
set r to c - b
display dialog r
'
for k in 1 2 3; do scr loop$k "$L"; done
C='with timeout of 900 seconds
set b to current date
tell application "Finder"
duplicate folder "System Folder" of startup disk
end tell
set c to current date
set r to c - b
end timeout
display dialog r
'
for k in 1 2 3; do
 q keyup meta_l sleep 1; scr copy "$C"
 ocr copy-$T.png | grep -aq 'Error' || break; echo "$T copy try $k: error box"; cp copy-$T.png copybad$k-$T.png; q key ret sleep 2
done
bash ~/git/aok-vm/aok/app/start-vm.sh $D --stop >/dev/null 2>&1; echo "$T DONE"
