import json, socket, sys, time, collections, re
L = sys.argv[1]
def hmp(c):
    s = socket.socket(socket.AF_UNIX); s.connect(L + ".qmp"); f = s.makefile("rw")
    f.readline(); f.write(json.dumps({"execute": "qmp_capabilities"}) + "\n"); f.flush(); f.readline()
    f.write(json.dumps({"execute": "human-monitor-command", "arguments": {"command-line": c}}) + "\n"); f.flush()
    while True:
        r = json.loads(f.readline())
        if "return" in r or "error" in r: s.close(); return r.get("return", "")
c = collections.Counter()
for i in range(300):
    for cpu in (0, 1):
        hmp("cpu %d" % cpu); r = hmp("info registers")
        nip = re.search(r"NIP ([0-9a-f]+)", r).group(1); msr = re.search(r"MSR ([0-9a-f]+)", r).group(1)
        hid0 = re.search(r"HID0 ([0-9a-f]+)", r).group(1)
        c[(nip, msr, hid0)] += 1
for k, v in c.most_common(14): print(v, k)
print(hmp("info cpus"))
print(hmp("info qtree").count("cpu"), hmp("info version"))
