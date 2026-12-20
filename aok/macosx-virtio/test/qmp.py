#!/usr/bin/env python3
# qmp.py SOCK CMD [JSON-ARGS] -- one QMP command; prints the return value.
# qmp.py SOCK shot FILE.ppm [DEVICE] -- screendump (PPM) of a device's console.
# qmp.py SOCK hmp 'info pci'
import json, socket, sys
s = socket.socket(socket.AF_UNIX); s.connect(sys.argv[1]); f = s.makefile('rw')
def rd():
    while True:
        m = json.loads(f.readline())
        if 'return' in m or 'error' in m: return m
f.readline(); f.write(json.dumps({"execute": "qmp_capabilities"}) + "\n"); f.flush(); rd()
cmd = sys.argv[2]
if cmd == 'shot':
    a = {"filename": sys.argv[3]}
    if len(sys.argv) > 4: a["device"] = sys.argv[4]
    m = {"execute": "screendump", "arguments": a}
elif cmd == 'hmp':
    m = {"execute": "human-monitor-command", "arguments": {"command-line": sys.argv[3]}}
else:
    m = {"execute": cmd}
    if len(sys.argv) > 3: m["arguments"] = json.loads(sys.argv[3])
f.write(json.dumps(m) + "\n"); f.flush(); r = rd()
if 'error' in r: print("ERROR", r['error']); sys.exit(1)
v = r['return']; print(v if isinstance(v, str) else json.dumps(v, indent=1))
