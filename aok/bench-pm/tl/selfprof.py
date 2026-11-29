#!/usr/bin/env python3
# selfprof.py SAMPLE.txt [N] -- from a macOS `sample` call tree, the self samples of each function in the thread
# named "CPU 0/TCG", busiest first, with the share of that thread's busy samples (waits left out).
import re, sys, collections
lines = open(sys.argv[1], errors='replace').read().split('\n')
n_top = int(sys.argv[2]) if len(sys.argv) > 2 else 40
rx = re.compile(r'^([\s+!:|]*)(\d+) (.*)$')
start = next(i for i, l in enumerate(lines) if re.search(r'Thread_\d+: CPU 0/TCG', l))
base = len(lines[start]) - len(lines[start].lstrip())
nodes = []   # (depth, count, name)
for l in lines[start + 1:]:
    if re.match(r'^ {4}\d+ Thread_', l) or not l.strip():
        break
    m = rx.match(l)
    if not m:
        continue
    depth = len(m.group(1)); name = m.group(3)
    name = re.sub(r'\s+\(in [^)]*\)', '', name); name = re.sub(r'\s*\+ [\d,.]+.*$', '', name); name = re.sub(r'\s+\[0x.*$', '', name)
    nodes.append((depth, int(m.group(2)), name.strip()))
self_ = collections.Counter()
for i, (d, c, name) in enumerate(nodes):
    kids = 0
    for d2, c2, _ in nodes[i + 1:]:
        if d2 <= d:
            break
        if d2 == min(x[0] for x in nodes[i + 1:i + 2]):
            pass
    # children: the next lines deeper than d, at the first deeper depth
    j = i + 1; child_depth = None
    while j < len(nodes) and nodes[j][0] > d:
        if child_depth is None:
            child_depth = nodes[j][0]
        if nodes[j][0] == child_depth:
            kids += nodes[j][1]
        j += 1
    self_[name] += c - kids
wait = sum(v for k, v in self_.items() if re.search(r'cvwait|__select|sigwait|mach_msg|semwait|ulock_wait', k))
busy = sum(self_.values()) - wait
print(f'busy samples {busy}, waiting {wait}')
for k, v in self_.most_common():
    if re.search(r'cvwait|__select|sigwait|mach_msg|semwait|ulock_wait', k):
        continue
    print(f'{v:7d} {100*v/busy:5.1f}%  {k}')
    n_top -= 1
    if not n_top:
        break
