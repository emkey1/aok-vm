#!/usr/bin/env python3
"""event-stats.py DEBUG_LOG FROM_S SPAN_S EVENT... -- each traced EVENT's count a second in a VM's debug.log
(QEMU run with -msg timestamp=on), over SPAN_S seconds from FROM_S after its first timestamped trace line."""
import re, sys
log, a, span, evs = sys.argv[1], float(sys.argv[2]), float(sys.argv[3]), sys.argv[4:]
pat = re.compile(r"T(\d+):(\d+):(\d+)\.(\d+)Z (\w+)")
t0 = None; n = {e: 0 for e in evs}
for line in open(log, errors="replace"):
    m = pat.search(line)
    if not m: continue
    t = int(m.group(1)) * 3600 + int(m.group(2)) * 60 + int(m.group(3)) + int(m.group(4)) / 1e6
    t0 = t if t0 is None else t0
    if a <= t - t0 < a + span and m.group(5) in n: n[m.group(5)] += 1
print("; ".join("%s %.1f/s" % (e, n[e] / span) for e in evs))
