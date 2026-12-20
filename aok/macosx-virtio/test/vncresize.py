#!/usr/bin/env python3
# vncresize.py HOST:PORT W H -- ask a QEMU VNC server to resize its display (RFB SetDesktopSize),
# which QEMU passes to the device as a UI size change (for virtio-gpu: a display event).
import socket, struct, sys, time
host, port = sys.argv[1].split(':'); w, h = int(sys.argv[2]), int(sys.argv[3])
s = socket.create_connection((host, int(port)), 10)
def rx(n):
    b = b''
    while len(b) < n:
        c = s.recv(n - len(b))
        if not c: raise SystemExit('closed')
        b += c
    return b
ver = rx(12); s.sendall(b'RFB 003.008\n')
n = rx(1)[0]; types = rx(n)
if 1 not in types: raise SystemExit('no None security: %r' % types)
s.sendall(b'\x01'); assert struct.unpack('>I', rx(4))[0] == 0
s.sendall(b'\x01')
sw, sh = struct.unpack('>HH', rx(4)); rx(16); nl = struct.unpack('>I', rx(4))[0]; name = rx(nl)
print('server %dx%d %s' % (sw, sh, name.decode(errors='replace')))
s.sendall(struct.pack('>BBHii', 2, 0, 2, 0, -308))                       # SetEncodings: raw, ExtendedDesktopSize
s.sendall(struct.pack('>BBHHHH', 3, 0, 0, 0, sw, sh))                    # FramebufferUpdateRequest (full)
time.sleep(1)
s.sendall(struct.pack('>BBHHBB', 251, 0, w, h, 1, 0) + struct.pack('>IHHHHI', 0, 0, 0, w, h, 0))
time.sleep(2)
print('sent SetDesktopSize %dx%d' % (w, h))
s.close()
