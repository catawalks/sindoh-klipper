# fieldtst.py ELF GLOBAL [FUNC...]: every read/write of GLOBAL[offset] in the functions (default: all that
# reference it), with the mask applied right after a read. Output: func, offset, access, mask list.
import sys, os, struct, collections, bisect
sys.path[:0] = [p for p in os.environ.get('SINDOH_PYLIBS', r'D:\DP200\backup\tools_ext\pylibs').split(os.pathsep) if p]
from elftools.elf.elffile import ELFFile
from capstone import Cs, CS_ARCH_ARM, CS_MODE_ARM
from capstone.arm import *
elf = ELFFile(open(sys.argv[1], 'rb'))
dyn = elf.get_section_by_name('.dynsym')
fs = sorted((s['st_value'] & ~1, s['st_size'], s.name) for s in dyn.iter_symbols() if s['st_info']['type'] == 'STT_FUNC' and s['st_value'])
gaddr = [s['st_value'] for s in dyn.iter_symbols() if s.name == sys.argv[2]][0]
segs = [(s['p_vaddr'], s.data()) for s in elf.iter_segments() if s['p_type'] == 'PT_LOAD']
gotsec = elf.get_section_by_name('.got'); got = gotsec['sh_addr']; gd = gotsec.data()
goff = [i * 4 for i in range(len(gd) // 4) if struct.unpack_from('<I', gd, i * 4)[0] == gaddr]
def rd(a, n=4):
    for va, d in segs:
        if va <= a < va + len(d): return d[a - va:a - va + n]
    return b'\0' * n
md = Cs(CS_ARCH_ARM, CS_MODE_ARM); md.detail = True
want = set(sys.argv[3:])
out = collections.OrderedDict()
for a, sz, name in fs:
    if want and name not in want: continue
    code = rd(a, sz)
    if not want and not any(struct.pack('<I', g) in code for g in goff): continue
    reg = {}; last = None
    for i in (j for o in range(0, len(code) - 3, 4) for j in md.disasm(code[o:o + 4], a + o)):   # word by word: a literal pool must not end the pass
        ops = i.operands; m = i.mnemonic
        try:
            if m.startswith('ldr') and ops[1].type == ARM_OP_MEM:
                b = i.reg_name(ops[1].mem.base); d = ops[1].mem.disp; r0 = i.reg_name(ops[0].reg)
                if b == 'pc':
                    v = struct.unpack('<I', rd(i.address + 8 + d))[0]
                    reg[r0] = ('lit', v)
                elif ops[1].mem.index and reg.get(i.reg_name(ops[1].mem.index), (0, 0))[0] == 'lit' and reg[i.reg_name(ops[1].mem.index)][1] in goff:
                    reg[r0] = ('G', 0)
                elif reg.get(b, (0,))[0] == 'G':
                    off = reg[b][1] + d
                    reg[r0] = ('F', off); last = (r0, off, i.address)
                    out.setdefault((name, off), []).append('r')
                else: reg.pop(r0, None)
            elif m.startswith('str') and ops[1].type == ARM_OP_MEM:
                b = i.reg_name(ops[1].mem.base)
                if reg.get(b, (0,))[0] == 'G':
                    out.setdefault((name, reg[b][1] + ops[1].mem.disp), []).append('W')
            elif m == 'add' and len(ops) == 3 and ops[2].type == ARM_OP_IMM and reg.get(i.reg_name(ops[1].reg), (0,))[0] == 'G':
                reg[i.reg_name(ops[0].reg)] = ('G', reg[i.reg_name(ops[1].reg)][1] + ops[2].imm)
            elif m in ('and', 'tst', 'bic', 'orr', 'cmp', 'lsr', 'ubfx') and reg.get(i.reg_name(ops[1 if len(ops) == 3 else 0].reg), (0,))[0] == 'F' and ops[-1].type == ARM_OP_IMM:
                src = i.reg_name(ops[1 if len(ops) == 3 else 0].reg)
                out.setdefault((name, reg[src][1]), []).append('%s 0x%x@%x' % (m, ops[-1].imm & 0xffffffff, i.address))
                if len(ops) == 3 and i.reg_name(ops[0].reg) != src: pass
                elif m != 'cmp' and m != 'tst': reg.pop(src, None)
            elif m == 'bl':
                for r in ('r0', 'r1', 'r2', 'r3', 'ip'): reg.pop(r, None)
            elif m == 'mov' and ops[1].type == ARM_OP_REG and i.reg_name(ops[1].reg) in reg:
                reg[i.reg_name(ops[0].reg)] = reg[i.reg_name(ops[1].reg)]
            elif ops and ops[0].type == ARM_OP_REG and not m.startswith(('cmp', 'tst', 'b', 'push', 'pop', 'str')):
                reg.pop(i.reg_name(ops[0].reg), None)
        except Exception: pass
for (name, off), acc in out.items():
    c = collections.Counter(acc)
    print('%-40s [0x%03x] %s' % (name, off, ', '.join('%s x%d' % kv if kv[1] > 1 else kv[0] for kv in c.items())))
