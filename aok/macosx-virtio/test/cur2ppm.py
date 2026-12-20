# cur2ppm.py IN.bin OUT.ppm -- a 64x64 B,G,R,A cursor dump composited over grey, scaled x4.
import sys
d = open(sys.argv[1], 'rb').read()
S, K = 64, 4
out = bytearray()
for y in range(S * K):
    for x in range(S * K):
        i = ((y // K) * S + (x // K)) * 4
        b, g, r, a = d[i:i + 4]
        bg = 160
        out += bytes(((r * a + bg * (255 - a)) // 255, (g * a + bg * (255 - a)) // 255, (b * a + bg * (255 - a)) // 255))
open(sys.argv[2], 'wb').write(b'P6 %d %d 255\n' % (S * K, S * K) + out)
