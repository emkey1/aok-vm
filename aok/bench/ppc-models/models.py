#!/usr/bin/env python3
"""Which insns trap on which PowerPC models: the gadgets against QEMU's own TCG.

    models.py QEMU-SYSTEM-PPC

A bare-metal guest runs each insn below once in supervisor and once in user mode and stores the
exception vector it took (0: none). Each model runs twice, with the gadgets and with QEMU_AOK=0,
and the two must say the same. Exits 1 if any differ. See README.md.
"""
import os, re, struct, subprocess, sys, tempfile, time
from concurrent.futures import ThreadPoolExecutor

CODE, RES, DATA = 0x4000, 0x8000, 0x9000


def x(d, a, b, xo, op=31, rc=0):
    return op << 26 | d << 21 | a << 16 | b << 11 | xo << 1 | rc


def a4(op, d, a, b, c, xo):
    return op << 26 | d << 21 | a << 16 | b << 11 | c << 6 | xo << 1


def sprf(n):
    return (n & 31) << 5 | n >> 5


def mfspr(d, n, xo=339):
    return 31 << 26 | d << 21 | sprf(n) << 11 | xo << 1


def mtspr(n, s):
    return 31 << 26 | s << 21 | sprf(n) << 11 | 467 << 1


# r10 points at DATA, f1..f4 are 0
INSNS = [
    ("add (control: runs)", x(5, 5, 5, 266)),
    ("0 (control: traps)", 0),
    ("fadd", a4(63, 1, 2, 3, 0, 21)),
    ("fsqrt", a4(63, 1, 0, 2, 0, 22)),
    ("fsqrts", a4(59, 1, 0, 2, 0, 22)),
    ("fres", a4(59, 1, 0, 2, 0, 24)),
    ("frsqrte", a4(63, 1, 0, 2, 0, 26)),
    ("fsel", a4(63, 1, 2, 3, 4, 23)),
    ("stfiwx", x(1, 0, 10, 983)),
    ("mftb", mfspr(5, 268, 371)),
    ("mftbu", mfspr(5, 269, 371)),
    ("mfspr TBL", mfspr(5, 268)),
    ("mfspr TBU", mfspr(5, 269)),
    ("lwarx", x(5, 0, 10, 20)),
    ("stwcx.", x(5, 0, 10, 150, rc=1)),
    ("dcbz", x(0, 0, 10, 1014)),
    ("dcba", x(0, 0, 10, 758)),
    ("dcbt", x(0, 0, 10, 278)),
    ("dcbtst", x(0, 0, 10, 246)),
    ("dcbf", x(0, 0, 10, 86)),
    ("dcbst", x(0, 0, 10, 54)),
    ("icbi", x(0, 0, 10, 982)),
    ("sync", x(0, 0, 0, 598)),
    ("eieio", x(0, 0, 0, 854)),
    ("tlbsync", x(0, 0, 0, 566)),
    ("dss", x(0, 0, 0, 822)),
    ("vaddubm", 4 << 26 | 1 << 21 | 2 << 16 | 3 << 11),
    ("lvx", x(1, 0, 10, 103)),
    ("lswi", x(5, 10, 4, 597)),
    ("mcrxr", x(0, 0, 0, 512)),
]

MODELS = [("g3beige", m) for m in ("603", "603e", "604", "604e", "750", "750cl", "750fx", "7400",
                                   "7410", "7447a", "7450", "7455", "7457", "g2", "e300c3")]
MODELS += [("ppce500", m) for m in ("e500v1", "e500v2", "e500mc")]


def li32(r, v):
    return [15 << 26 | r << 21 | (v >> 16) & 0xffff, 24 << 26 | r << 21 | r << 16 | v & 0xffff]


def image(booke):
    mem = bytearray(0xa000)

    def put(at, words):
        for w in words:
            struct.pack_into(">I", mem, at, w)
            at += 4
        return at

    # the vectors: r3 = the vector, on past the insn (in r28 what SRR0 was)
    for v in range(0x100, 0x1400, 0x100):
        put(v, [14 << 26 | 3 << 21 | v, mfspr(28, 26), 14 << 26 | 28 << 21 | 28 << 16 | 4,
                mtspr(26, 28), 19 << 26 | 50 << 1])
    c = []
    if booke:
        c += [14 << 26 | 4 << 21, mtspr(63, 4)]                 # IVPR 0
        for i in range(16):                                     # IVORn = 0x100 * (n + 1)
            c += [14 << 26 | 4 << 21 | 0x100 * (i + 1), mtspr(400 + i, 4)]
    c += li32(10, DATA) + li32(11, RES - 4)
    msr = 0x00002000 if booke else 0x02002000
    for user in (0, 1):
        # rfi, not mtmsr: every model takes it, and drops the bits it has not got
        here = CODE + 4 * (len(c) + 7)
        c += li32(4, msr | (0x4000 if user else 0)) + li32(5, here) + \
             [mtspr(27, 4), mtspr(26, 5), 19 << 26 | 50 << 1]
        for _, w in INSNS:
            c += [14 << 26 | 3 << 21, w, 37 << 26 | 3 << 21 | 11 << 16 | 4]     # li, insn, stwu
    c += li32(3, 0x600d600d) + [37 << 26 | 3 << 21 | 11 << 16 | 4, 18 << 26]    # done; b .
    end = put(CODE, c)
    assert end < RES
    if not booke:
        return bytes(mem)
    # the e500 board starts its firmware's ELF, with a TLB entry over it
    head = b"\x7fELF\1\2\1" + bytes(9)
    head += struct.pack(">HHIIIIIHHHHHH", 2, 20, 1, CODE, 52, 0, 0, 52, 32, 1, 0, 0, 0)
    head += struct.pack(">8I", 1, 0x1000, 0, 0, len(mem), len(mem), 7, 0x1000)
    return head.ljust(0x1000, b"\0") + bytes(mem)


def run(qemu, machine, cpu, gadgets, img):
    env = dict(os.environ)
    if not gadgets:
        env["QEMU_AOK"] = "0"
    log = tempfile.TemporaryFile("w+", errors="replace")
    start = ["-bios", img] if machine == "ppce500" else \
            ["-device", f"loader,file={img},addr=0,force-raw=on", "-device", f"loader,addr={CODE:#x},cpu-num=0"]
    p = subprocess.Popen([qemu, "-M", machine, "-cpu", cpu, "-m", "128", "-display", "none", "-nic", "none",
                          "-serial", "none", "-monitor", "stdio"] + start,
                         stdin=subprocess.PIPE, stdout=log, stderr=subprocess.STDOUT, env=env, text=True)
    n = 2 * len(INSNS) + 1

    def ask(cmd):
        try:
            p.stdin.write(cmd + "\n")
            p.stdin.flush()
        except BrokenPipeError:
            pass
        time.sleep(0.25)
        log.seek(0)
        return log.read()

    # wait for the guest's last word, 30 s at most (a new binary's first start is slow)
    for _ in range(120):
        if p.poll() is not None or re.search(": 0x600d600d", ask(f"xp /1wx {RES + 4 * (n - 1):#x}")):
            break
    ask(f"xp /{n}wx {RES:#x}")
    ask("info registers")
    ask("quit")
    try:
        p.wait(10)
    except subprocess.TimeoutExpired:
        p.kill()
    log.seek(0)
    out = log.read()
    log.close()
    out = out[out.rfind(f"xp /{n}wx"):]
    words = [int(w, 16) for line in re.findall(r"^\s*(?:0x)?[0-9a-f]{8,16}: ((?:0x[0-9a-f]{8}\s*)+)$", out, re.M)
             for w in line.split()]
    if len(words) != n or words[-1] != 0x600d600d:
        return None, out
    return words[:-1], out


def main():
    qemu = sys.argv[1]
    show = "-v" in sys.argv
    bad = ran = 0
    tmp = os.environ.get("TMPDIR", "/tmp")
    imgs = {}
    for booke in (False, True):
        imgs[booke] = os.path.join(tmp, f"ppc-models-{os.getpid()}-{booke:d}.bin")
        with open(imgs[booke], "wb") as f:
            f.write(image(booke))
    with ThreadPoolExecutor(8) as pool:
        jobs = [[pool.submit(run, qemu, m, cpu, on, imgs[m == "ppce500"]) for on in (True, False)]
                for m, cpu in MODELS]
        results = [[j.result() for j in pair] for pair in jobs]
    for f in imgs.values():
        os.unlink(f)
    for (machine, cpu), ((g, out_g), (t, out_t)) in zip(MODELS, results):
        if g is None or t is None:
            print(f"{cpu:8} did not finish (gadgets {g is not None}, TCG {t is not None})")
            if show:
                print((out_g if g is None else out_t)[-1500:])
            bad += 1
            continue
        ran += 1
        names = [f"{n}{' in user mode' if u else ''}" for u in (0, 1) for n, _ in INSNS]
        k = len(INSNS)
        if t[0] or t[k] or not t[1] or not t[k + 1]:
            print(f"{cpu:8} the controls are wrong: {t[0]:#x} {t[1]:#x} {t[k]:#x} {t[k + 1]:#x}")
            bad += 1
        diff = [f"{n}: gadgets {a:#x}, TCG {b:#x}" for n, a, b in zip(names, g, t) if a != b]
        print(f"{cpu:8} {len(diff)} differ, {sum(map(bool, t))} of {len(t)} trap under TCG")
        for d in diff:
            print("    " + d)
        bad += bool(diff)
    print(f"{ran} of {len(MODELS)} models ran, {bad} bad")
    sys.exit(bad != 0)


main()
