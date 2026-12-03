. $(dirname $0)/ipad-lib.sh
NEW="$HOME/aok-vm-work/dd/Build/Products/Release-iphoneos/AOK VM.app"; OLD="$HOME/aok-vm-work/b14eng/AOK VM.app"
inst() { xcrun devicectl device install app --device $D "$1" 2>&1 | grep -E 'bundleID|ERROR'; }
k=0; for v in old new new old; do k=$((k+1)); [ $v = old ] && inst "$OLD" || inst "$NEW"; bash ipad-one.sh $v$k; done
inst "$NEW"; bash ~/git/aok-vm/aok/app/start-vm.sh $D --stop; echo AB-DONE
