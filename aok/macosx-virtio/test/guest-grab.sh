# grab.sh NAME -- the settled picture, from the GPU target or the framebuffer, to /tmp/NAME.raw
[ $1 = virgl ] && { touch /tmp/aokgld-grab; sleep 2; }
osascript -e 'tell app "Finder" to activate'; sleep 2; osascript -e 'tell app "Calculator" to activate'; sleep 3
if [ $1 = virgl ]; then rm /tmp/aokgld-grab; cp /tmp/aokgld-grab.raw /tmp/$1.raw && echo grabbed; else ~/glre/fbgrab /tmp/$1.raw; fi
