# leo-idle.py LABEL PID [WAIT] -- after WAIT s, the QEMU's host CPU over 60 s, and how often each vCPU is halted
import json, socket, subprocess, sys, time
L, pid = sys.argv[1], sys.argv[2]; time.sleep(int(sys.argv[3]) if len(sys.argv) > 3 else 0)
def qmp(cmd, **a):
    s = socket.socket(socket.AF_UNIX); s.connect(L + ".qmp"); f = s.makefile("rw")
    f.readline(); f.write(json.dumps({"execute": "qmp_capabilities"}) + "\n"); f.flush(); f.readline()
    f.write(json.dumps({"execute": cmd, "arguments": a}) + "\n"); f.flush()
    while True:
        r = json.loads(f.readline())
        if "return" in r or "error" in r: s.close(); return r
def cpu():
    t = subprocess.check_output(["ps", "-o", "time=", "-p", pid]).decode().strip()
    m, s = t.split(":"); return int(m) * 60 + float(s)
a = cpu(); h = {}; n = 0; t0 = time.time()
while time.time() - t0 < 60:
    out = qmp("human-monitor-command", **{"command-line": "info cpus"})["return"]
    for line in out.splitlines():
        k = line.split("CPU #")[1].split(":")[0]; h[k] = h.get(k, 0) + ("halted" in line)
    n += 1; time.sleep(0.25)
b = cpu()
print("IDLE %s host CPU %.0f%% over 60 s; halted samples per vCPU %s of %d" % (L, (b - a) / (time.time() - t0) * 100, h, n))
