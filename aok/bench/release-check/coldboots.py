#!/usr/bin/env python3
# coldboots.py ENGINE PC-BIOS DISK N JOBS [QEMU arguments] -- N cold boots of a mac99 from DISK (a qcow2, not written to), JOBS at a
# time, each until OpenBIOS hands over to the system's loader or stops at its prompt. Counts them, and keeps the output of
# those that did not boot in ./coldboots-out. More jobs than CPUs is the point: what it looks for depends on a busy host.
import collections, os, select, subprocess, sys, threading, time

engine, bios, disk, n, jobs = sys.argv[1], sys.argv[2], sys.argv[3], int(sys.argv[4]), int(sys.argv[5])
results, lock, todo = collections.Counter(), threading.Lock(), list(range(n))


def boot(i):
    p = subprocess.Popen([engine, "-L", bios, "-M", "mac99,via=pmu", "-m", "512", "-snapshot", "-nographic", "-monitor", "none",
                          "-serial", "stdio", "-nic", "none", "-drive", f"file={disk},format=qcow2,if=ide,media=disk"]
                         + sys.argv[6:], stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    out, end, result = b"", time.time() + 90, "timeout"
    while time.time() < end and result == "timeout":
        if select.select([p.stdout], [], [], 1)[0]:
            data = os.read(p.stdout.fileno(), 65536)
            out += data
            if not data:
                result = "ended"
            elif b"switching to new context" in out:
                result = "boots"
            elif b"0 >" in out:
                result = "prompt"
    p.kill()
    p.wait()
    with lock:
        results[result] += 1
    if result != "boots":
        os.makedirs("coldboots-out", exist_ok=True)
        with open(f"coldboots-out/{i}-{result}.txt", "wb") as f:
            f.write(out)


def work():
    while True:
        with lock:
            if not todo:
                return
            i = todo.pop()
        boot(i)


threads = [threading.Thread(target=work) for _ in range(jobs)]
for t in threads:
    t.start()
for t in threads:
    t.join()
print(dict(results))
