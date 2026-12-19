import json, socket, sys
L = sys.argv[1]
def hmp(c):
    s = socket.socket(socket.AF_UNIX); s.connect(L + ".qmp"); f = s.makefile("rw")
    f.readline(); f.write(json.dumps({"execute": "qmp_capabilities"}) + "\n"); f.flush(); f.readline()
    f.write(json.dumps({"execute": "human-monitor-command", "arguments": {"command-line": c}}) + "\n"); f.flush()
    while True:
        r = json.loads(f.readline())
        if "return" in r or "error" in r: s.close(); return r.get("return", "")
print(hmp(sys.argv[2]))
