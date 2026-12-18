#!/usr/bin/env python3
"""thread-busy.py SAMPLE_TXT -- per thread of a sample(1) call graph: the share of samples it was running,
i.e. whose innermost frame is not a kernel wait (poll, a condition or mutex wait, a mach message...)."""
import re, sys
WAIT = re.compile(r"__workq_kernreturn|poll|__psynch_cvwait|__psynch_mutexwait|__sigwait|semaphore_wait_trap|"
                  r"mach_msg2_trap|kevent|__select|__semwait_signal|read  \(in libsystem_kernel|__recvfrom|__ulock_wait")
line_re = re.compile(r"^(\s*[+!:| ]*)(\d+) (.*)$")
threads = []; cur = None; lines = []
for raw in open(sys.argv[1], errors="replace"):
    if raw.startswith("Total number in stack"): break
    m = line_re.match(raw.rstrip("\n"))
    if m: lines.append((len(m.group(1)), int(m.group(2)), m.group(3)))
for i, (d, n, w) in enumerate(lines):
    if "Thread_" in w and d <= 4:
        cur = [w.split("Thread_")[1][:60], n, 0]; threads.append(cur); continue
    if cur is None: continue
    kids = 0; j = i + 1
    while j < len(lines) and lines[j][0] > d:
        j += 1
    # children: lines in (i, j) at the first depth below d
    if j > i + 1:
        cd = min(x[0] for x in lines[i + 1:j])
        kids = sum(x[1] for x in lines[i + 1:j] if x[0] == cd)
    self_n = n - kids
    if self_n > 0 and not WAIT.search(w): cur[2] += self_n
for name, total, busy in threads:
    if total >= 100 and busy * 100 >= total: print("%5.1f%%  %s" % (100.0 * busy / total, name))
