# Two static x86-64 Linux programs that write code in their own block; exit code = min(errors, 255).
import struct, sys
def elf(code, path):
    base = 0x400000; off = 64 + 56
    eh = b'\x7fELF' + bytes([2, 1, 1, 0]) + b'\0' * 8
    eh += struct.pack('<HHIQQQIHHHHHH', 2, 0x3e, 1, base + off, 64, 0, 0, 64, 56, 1, 0, 0, 0)
    total = off + len(code)
    ph = struct.pack('<IIQQQQQQ', 1, 7, 0, base, base, total, total, 0x1000)
    open(path, 'wb').write(eh + ph + code)
exit_ = bytes.fromhex('4181f8ff000000' '7606' '41b8ff000000' '4489c7' 'b83c000000' '0f05')
# smc1: each pass writes ecx into the imm32 of the next insn (mov edx, imm32), then checks edx == ecx
t1 = bytes.fromhex('b9a0860100' '4531c0'      # mov ecx,100000; xor r8d,r8d
                   '890d01000000'              # loop: mov [rip+1], ecx  -> patch+1
                   'ba00000000'                # patch: mov edx, 0
                   '39ca' '7403' '41ffc0'      # cmp edx,ecx; je +3; inc r8d
                   'ffc9' '75ea')              # dec ecx; jnz loop
# smc2: each pass xors the imm32 of the next insn with 0x5a5a5a5a in memory (rmw) and r9d alike; checks edx == r9d
t2 = bytes.fromhex('b9a0860100' '4531c0' '41b900000000'   # mov ecx,100000; xor r8d,r8d; mov r9d,0
                   '813508000000' '5a5a5a5a'               # loop: xor dword [rip+8], 0x5a5a5a5a -> patch+1
                   '4181f15a5a5a5a'                        # xor r9d, 0x5a5a5a5a
                   'ba00000000'                            # patch: mov edx, imm32
                   '4439ca' '7403' '41ffc0'                # cmp edx,r9d; je +3; inc r8d
                   'ffc9' '75de')                          # dec ecx; jnz loop
assert len(t1) == 30 and t1[-1] == 0xea
# check smc2's offsets: loop at 14, next after xor at 24, patch at 31 -> disp 8 to patch+1=32; jnz back
p2 = t2.index(bytes.fromhex('8135')); patch = t2.index(bytes.fromhex('ba00000000'))
assert patch + 1 - (p2 + 10) == 8, (p2, patch)
assert len(t2) - p2 == 0x22, len(t2) - p2
elf(t1 + exit_, sys.argv[1] + '/smc1'); elf(t2 + exit_, sys.argv[1] + '/smc2')
