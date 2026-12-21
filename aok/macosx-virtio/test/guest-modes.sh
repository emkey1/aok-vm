# modes2.sh -- on the main (virtio) display: 1024x768 for 6 s, then back, while the GPU draws
cd ~/glre; f() { osascript -e 'tell app "Finder" to activate'; sleep 1; osascript -e 'tell app "Calculator" to activate'; }
N=$(./dispctl list | awk '/vendor 0x4914/{print $2}'); ./dispctl mode $N 1024 768; f; sleep 6; ./dispctl mode $N 1280 800; f; sleep 2
echo password | sudo -S -p "" cat /tmp/aokdw-*.log | grep -E "^gpu|gpu draws" | tail -5; ./dispctl list | grep -E "main|cursor" | cut -c1-90
