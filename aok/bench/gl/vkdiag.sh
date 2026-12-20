#!/bin/sh
# vkdiag.sh -- a job for vkrun.sh: vkloop with venus fence feedback on and VKDIAG=1, twice, to see where a stuck
# fence is (vkloop.c's diag()); the log is saved after each.
L=/run/aokjob/vk.log
exec > "$L" 2>&1
t() { echo "VK $(cut -d' ' -f1 /proc/uptime) $*"; }
save() { tar -cf /dev/vdc -C /run/aokjob vk.log; sync; }
cc -O2 -o /root/vkloop /run/aokjob/vkloop.c -lvulkan || t cc failed
for p in "" ""; do
    t "VN_PERF=$p"
    VKDIAG=1 VN_PERF=$p timeout -s KILL 130 /root/vkloop 90 > /run/aokjob/one.log 2>&1; t "rc=$?"
    grep -c "stuck" /run/aokjob/one.log | sed 's/^/VK stuck-lines /'
    awk '/VKLOOP/{n++; p+=$4; if ($5=="error") e++} END{printf "VK seconds %d passes %d (%.0f/s) error-seconds %d\n", n, p, p/(n?n:1), e}' /run/aokjob/one.log
    grep -E "VKDIAG|error" /run/aokjob/one.log | head -40
    save
done
t done
save
