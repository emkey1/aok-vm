#!/usr/bin/env python3
# unacheck.py WANT.json LABEL < the monitor's output with "xp /Nwx 0x8000" in it -- unagen.py's results against
# what big-endian memory must give. Prints LABEL, PASS or the first failures; and the words, for comparing engines,
# to LABEL.words when LABEL has no spaces in it (unacheck.py writes them to $UNA_WORDS if set).
import json, os, re, sys
want = json.load(open(sys.argv[1]))
label = sys.argv[2] if len(sys.argv) > 2 else '?'
words = []
for line in sys.stdin.read().replace('\r', '').split('\n'):
    g = re.match(r'^0*([0-9a-f]+): ((?:0x[0-9a-f]{8} ?)+)', line.strip())
    if g and int(g.group(1), 16) >= 0x8000:
        words += [int(w, 16) for w in g.group(1 + 1).split()]
if os.environ.get('UNA_WORDS'):
    open(os.environ['UNA_WORDS'], 'w').write('\n'.join('%08x' % w for w in words) + '\n')
n = len(want)
if len(words) < n + 4:
    print(f'{label}: NO RESULTS ({len(words)} words of {n + 4})'); sys.exit(1)
if words[n] == 0x4641494c:
    print(f'{label}: FAIL: exception {words[n + 3]:x}00 at {words[n + 1]:08x}, DAR {words[n + 2]:08x}'); sys.exit(1)
if words[n - 1] != 0x444f4e45:
    print(f'{label}: NOT FINISHED (no DONE word yet: give it longer, WAIT)'); sys.exit(1)
bad = [f'{w}: {g:08x}, not {e:08x}' for (w, e), g in zip(want, words) if e is not None and g != e]
checked = sum(e is not None for _, e in want)
print(f'{label}: ' + (f'PASS ({checked} words checked, {n - checked} compared only)' if not bad else
                      f'FAIL: {len(bad)} of {checked}: ' + '; '.join(bad[:6])))
