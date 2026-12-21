import struct, sys
d = open('/System/Library/Frameworks/ApplicationServices.framework/Frameworks/CoreGraphics.framework/Versions/A/CoreGraphics', 'rb').read()
if struct.unpack('>I', d[:4])[0] == 0xcafebabe:
    n = struct.unpack('>I', d[4:8])[0]
    for i in range(n):
        ct, cs, o, sz, al = struct.unpack('>5I', d[8+20*i:28+20*i])
        if ct == 18: d = d[o:o+sz]
ncmds = struct.unpack('>I', d[16:20])[0]; p = 28; segs = []
for i in range(ncmds):
    cmd, sz = struct.unpack('>2I', d[p:p+8])
    if cmd == 1:
        va, vs, fo, fs = struct.unpack('>4I', d[p+24:p+40]); segs.append((va, vs, fo, fs))
    p += sz
for a in sys.argv[1:]:
    v = int(a, 16)
    for va, vs, fo, fs in segs:
        if va <= v < va + fs: print a, '->', hex(struct.unpack('>I', d[fo + v - va:fo + v - va + 4])[0])
