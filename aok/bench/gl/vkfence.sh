#!/bin/sh
# vkfence.sh -- a job for vkrun.sh (JOB=.../vkfence.sh vkrun.sh DEVICE LABEL 0): vkloop for 60 s with venus' fence
# feedback off, on, and off with semaphore feedback off too (Mesa's VN_PERF); the log is saved after each.
L=/run/aokjob/vk.log
exec > "$L" 2>&1
t() { echo "VK $(cut -d' ' -f1 /proc/uptime) $*"; }
save() { tar -cf /dev/vdc -C /run/aokjob vk.log; sync; }
cc -O2 -o /root/vkloop /run/aokjob/vkloop.c -lvulkan || t cc failed
for p in no_fence_feedback "" "no_fence_feedback,no_semaphore_feedback"; do
    t "VN_PERF=$p"
    VN_PERF=$p timeout -s KILL 100 /root/vkloop 60 > /run/aokjob/one.log 2>&1; t "rc=$?"
    grep -c "stuck" /run/aokjob/one.log | sed 's/^/VK stuck-lines /'
    awk '/VKLOOP/{n++; p+=$4; if ($5=="error") e++} END{printf "VK seconds %d passes %d (%.0f/s) error-seconds %d\n", n, p, p/(n?n:1), e}' /run/aokjob/one.log
    grep VKLOOP /run/aokjob/one.log | head -3; grep VKLOOP /run/aokjob/one.log | tail -2
    save
done
t done
save
