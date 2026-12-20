# ppcdis.py BINARY SYMBOL [N] -- print N instructions of a 32-bit PowerPC Mach-O (thin or fat) at SYMBOL.
# Decodes only the handful of opcodes needed to read small leaf functions (li/lis/ori/stw/lwz/b/bc/blr/mr/mfspr);
# anything else prints as .long. Written because the Mac's otool/llvm-objdump have no PowerPC backend.
import sys, struct
def load(path):
    d=open(path,'rb').read()
    m=struct.unpack('>I',d[:4])[0]
    if m==0xcafebabe:
        n=struct.unpack('>I',d[4:8])[0]
        for i in range(n):
            ct,cs,off,sz,al=struct.unpack('>5I',d[8+20*i:28+20*i])
            if ct==18: return d[off:off+sz]
        raise SystemExit('no ppc slice')
    return d
def parse(d):
    assert struct.unpack('>I',d[:4])[0]==0xfeedface
    ncmds=struct.unpack('>I',d[16:20])[0]; p=28; secs=[]; sym=None
    for _ in range(ncmds):
        cmd,sz=struct.unpack('>II',d[p:p+8])
        if cmd==1:
            nsec=struct.unpack('>I',d[p+48:p+52])[0]
            for s in range(nsec):
                q=p+56+68*s; name=d[q:q+16].rstrip(b'\0'); addr,size,off=struct.unpack('>III',d[q+32:q+44])
                secs.append((name,addr,size,off))
        if cmd==2: sym=struct.unpack('>IIII',d[p+8:p+24])
        p+=sz
    syms={}
    so,ns,stro,strs=sym
    for i in range(ns):
        sx,ty,sc,de,val=struct.unpack('>IBBhI',d[so+12*i:so+12*i+12])
        nm=d[stro+sx:d.index(b'\0',stro+sx)].decode('latin1')
        if ty&0x0e==0x0e: syms[nm]=val
    return secs,syms
def s16(x): return x-0x10000 if x&0x8000 else x
def dis(w,pc):
    op=w>>26; rd=(w>>21)&31; ra=(w>>16)&31; rb=(w>>11)&31; imm=w&0xffff
    if op==14: return f"li r{rd},{s16(imm)}" if ra==0 else f"addi r{rd},r{ra},{s16(imm)}"
    if op==15: return f"lis r{rd},0x{imm:x}" if ra==0 else f"addis r{rd},r{ra},0x{imm:x}"
    if op==24: return f"ori r{ra},r{rd},0x{imm:x}"
    if op==36: return f"stw r{rd},{s16(imm)}(r{ra})"
    if op==32: return f"lwz r{rd},{s16(imm)}(r{ra})"
    if op==37: return f"stwu r{rd},{s16(imm)}(r{ra})"
    if op==11: return f"cmpwi cr{rd>>2},r{ra},{s16(imm)}"
    if op==10: return f"cmplwi cr{rd>>2},r{ra},{imm}"
    if op==18:
        li=w&0x03fffffc; li=li-0x4000000 if li&0x2000000 else li
        return f"b{'l' if w&1 else ''} 0x{(pc+li)&0xffffffff:x}"
    if op==16: return f"bc {rd},{ra},0x{(pc+s16(w&0xfffc))&0xffffffff:x}"
    if op==19 and ((w>>1)&1023)==16: return "blr" if rd==20 else f"bclr {rd},{ra}"
    if op==31:
        xo=(w>>1)&1023
        if xo==444: return f"mr r{ra},r{rd}" if rd==rb else f"or r{ra},r{rd},r{rb}"
        if xo==339: return f"mfspr r{rd},{ra|(rb<<5)}"
        if xo==467: return f"mtspr {ra|(rb<<5)},r{rd}"
    if op==21: return f"rlwinm r{ra},r{rd},{rb},{(w>>6)&31},{(w>>1)&31}"
    return f".long 0x{w:08x}"
path,name=sys.argv[1],sys.argv[2]; n=int(sys.argv[3]) if len(sys.argv)>3 else 24
d=load(path); secs,syms=parse(d); a=syms[name]
for nm,addr,size,off in secs:
    if addr<=a<addr+size: fo=off+(a-addr)
for i in range(n):
    w=struct.unpack('>I',d[fo+4*i:fo+4*i+4])[0]; print(f"{a+4*i:08x} {w:08x}  {dis(w,a+4*i)}")
