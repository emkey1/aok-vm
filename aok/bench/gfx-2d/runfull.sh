# the job: whole-screen frames written to /dev/fb0, for 45 s after 20 (every frame differs everywhere: the 2D
# path's worst case); then the guest's own rate on screen. RATE=0 (the default): as fast as the guest can, two
# pictures in turn -- but a 16 ms refresh then finds the picture it last sent about half the time, so it is no
# test of the refresh rate. RATE=N: N frames a second, in 8 colours that differ by 255 in some channel, so
# that with N >= 120 each refresh finds a different picture from the last.
exec > /dev/console 2>&1
echo 0 > /sys/class/graphics/fbcon/cursor_blink 2>/dev/null
sleep 20
RATE=${RATE:-0} python3 - <<'PY'
import os, time
g = "/sys/class/graphics/fb0/"
w, h = map(int, open(g + "virtual_size").read().strip().split(","))
stride = int(open(g + "stride").read())
n = stride * h
rate = int(os.environ["RATE"])
cols = [[0x20, 0x80, 0xE0], [0xE0, 0x40, 0x20]] if rate == 0 else \
    [[0, 0, 0], [255, 255, 255], [0, 0, 255], [0, 255, 0], [255, 0, 0], [0, 255, 255], [255, 255, 0], [255, 0, 255]]
pics = [bytes(c + [0]) * (n // 4) for c in cols]
fd = os.open("/dev/fb0", os.O_WRONLY)
t0 = time.time(); k = 0
short = 0
while time.time() - t0 < 45:
    if rate:
        d = t0 + k / rate - time.time()
        if d > 0: time.sleep(d)
    f = memoryview(pics[k % len(pics)]); o = 0
    while o < n:                        # fb_write may take less than asked
        m = os.pwrite(fd, f[o:], o)
        if m <= 0: break
        o += m; short += m < n
    k += 1
s = time.time() - t0
print("\033[2J\033[H\nGFXFULL %dx%d %d frames in %.1f s: %.1f a second (%d short writes)" % (w, h, k, s, k / s, short), flush=True)
PY
