#!/usr/bin/env python3
"""refresh-stats.py DEBUG_LOG [FROM_S] [SPAN_S] -- from QEMU's qemu_spice_display_refresh trace in a VM's
debug.log: refreshes a second, pictures sent a second (notify > 0) and the gaps between them, over SPAN_S
seconds starting FROM_S seconds after the first refresh."""
import re, sys
t = []; sent = []
for line in open(sys.argv[1], errors="replace"):
        # with -msg timestamp=on QEMU stamps each trace line: 2026-12-18T19:49:32.353080Z qemu_spice_...
    m = re.search(r"T(\d+):(\d+):(\d+)\.(\d+)Z qemu_spice_display_refresh \d+ notify (\d+)", line)
    if m:
        s = int(m.group(1)) * 3600 + int(m.group(2)) * 60 + int(m.group(3)) + int(m.group(4)) / 1e6
        t.append(s)
        if int(m.group(5)) > 0: sent.append(s)
if not t: sys.exit("no trace lines")
a = t[0] + float(sys.argv[2] if len(sys.argv) > 2 else 40); b = a + float(sys.argv[3] if len(sys.argv) > 3 else 15)
r = [x for x in t if a <= x < b]; s = [x for x in sent if a <= x < b]
g = sorted((y - x) * 1000 for x, y in zip(s, s[1:]))
q = lambda p: "%.1f" % g[min(len(g) - 1, int(len(g) * p))] if g else "-"
print("REFRESH %d refreshes in %.0f s: %.1f/s; pictures sent %.1f/s; gap ms p10 %s p50 %s p90 %s (trace spans %.0f s)"
      % (len(r), b - a, len(r) / (b - a), len(s) / (b - a), q(.1), q(.5), q(.9), t[-1] - t[0]))
