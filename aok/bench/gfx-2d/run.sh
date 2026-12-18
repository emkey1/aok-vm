# the job: a counter on the display console as fast as the guest can print it, for DUR seconds after WAIT
exec > /dev/console 2>&1
sleep 20
printf '\033[2J\033[H'
i=0; end=$(( $(cut -d. -f1 /proc/uptime) + 45 ))
while :; do
    i=$((i+1)); printf '\r%02d' $((i % 97))
    [ $((i % 200)) -eq 0 ] && [ "$(cut -d. -f1 /proc/uptime)" -ge $end ] && break
done
echo; echo "GFXJOB-END $i"
