# blk.py ELF FUNC... : the fields a function stores into its command block (the stack buffer it
# aligns with "lsl rB, r3, #5"), with the value followed back to a constant, an argument or a global.
import sys, os, struct
sys.path[:0] = [p for p in os.environ.get('SINDOH_PYLIBS', r'D:\DP200\backup\tools_ext\pylibs').split(os.pathsep) if p]
from elftools.elf.elffile import ELFFile
from capstone import Cs, CS_ARCH_ARM, CS_MODE_ARM
from capstone.arm import *
elf = ELFFile(open(sys.argv[1], 'rb'))
dyn = elf.get_section_by_name('.dynsym')
fs = {s.name: (s['st_value'] & ~1, s['st_size']) for s in dyn.iter_symbols() if s['st_info']['type'] == 'STT_FUNC'}
byaddr = {v[0]: k for k, v in fs.items()}
objs = sorted((s['st_value'], s['st_size'], s.name) for s in dyn.iter_symbols() if s['st_info']['type'] == 'STT_OBJECT' and s['st_value'])
segs = [(s['p_vaddr'], s.data()) for s in elf.iter_segments() if s['p_type'] == 'PT_LOAD']
got = elf.get_section_by_name('.got')['sh_addr']
def rd(a, n=4):
    for va, d in segs:
        if va <= a < va + len(d): return d[a - va:a - va + n]
    return b'\0' * n
def u32(a): return struct.unpack('<I', rd(a))[0]
def objname(a):
    for v, sz, n in objs:
        if v <= a < v + max(sz, 1): return n + ('+0x%x' % (a - v) if a != v else '')
    return '0x%x' % a
md = Cs(CS_ARCH_ARM, CS_MODE_ARM); md.detail = True
for fn in sys.argv[2:]:
    if fn not in fs:
        print('not a function of this program, left out:', fn)
        continue
    a, sz = fs[fn]; code = rd(a, sz)
    print('==== %s' % fn)
    reg = {}; slot = {}; base = None; nargs = 0; stores = {}
    for i in (j for o in range(0, len(code) - 3, 4) for j in md.disasm(code[o:o + 4], a + o)):   # word by word: a literal pool must not end the pass
        ops = i.operands; m = i.mnemonic
        def rn(o): return i.reg_name(o.reg)
        cond = ''
        if i.cc not in (ARM_CC_AL, ARM_CC_INVALID) and m not in ('b', 'bl') and not m.startswith('b'):
            cond = m[-2:]; m = m[:-2]                                  # strne, movge: executed on a condition
        try:
            if cond and m in ('mov', 'movw', 'mvn', 'movt', 'add', 'sub', 'ldr', 'ldrb', 'ldrh', 'orr', 'and', 'bic'):
                old = reg.get(rn(ops[0]), rn(ops[0]))
                reg[rn(ops[0])] = 'if-%s(%s else %s)' % (cond, i.op_str.split(', ', 1)[1], ('0x%x' % old) if isinstance(old, int) else old)
                continue
            if m in ('mov', 'movw') and ops[1].type == ARM_OP_IMM: reg[rn(ops[0])] = ops[1].imm & 0xffffffff
            elif m == 'mvn' and ops[1].type == ARM_OP_IMM: reg[rn(ops[0])] = (~ops[1].imm) & 0xffffffff
            elif m == 'movt': reg[rn(ops[0])] = ((reg.get(rn(ops[0]), 0) if isinstance(reg.get(rn(ops[0])), int) else 0) & 0xffff) | (ops[1].imm << 16)
            elif m == 'mov' and ops[1].type == ARM_OP_REG: reg[rn(ops[0])] = reg.get(rn(ops[1]), rn(ops[1]) + '?')
            elif m == 'lsl' and i.op_str.endswith('#5'): base = rn(ops[0]); reg[base] = 'BLOCK'
            elif m in ('ldr', 'ldrb', 'ldrh', 'ldrsb', 'ldrsh') and ops[1].type == ARM_OP_MEM:
                b = i.reg_name(ops[1].mem.base); d = ops[1].mem.disp
                if b == 'pc': reg[rn(ops[0])] = ('lit', u32(i.address + 8 + d))
                elif b == 'fp': reg[rn(ops[0])] = slot.get(d, 'L%d' % d)
                elif ops[1].mem.index and isinstance(reg.get(i.reg_name(ops[1].mem.index)), tuple):
                    reg[rn(ops[0])] = '&' + objname(u32(got + reg[i.reg_name(ops[1].mem.index)][1]))
                else:
                    v = reg.get(b, b)
                    reg[rn(ops[0])] = '%s[0x%x]' % (v, d) if not isinstance(v, tuple) else '?'
            elif m == 'add' and len(ops) == 3 and ops[1].type == ARM_OP_REG and rn(ops[1]) == 'pc' and isinstance(reg.get(rn(ops[2])), tuple):
                t = (i.address + 8 + reg[rn(ops[2])][1]) & 0xffffffff
                reg[rn(ops[0])] = 'GOT' if rn(ops[0]) == 'r4' and t == got else ('&' + objname(t))
            elif m in ('str', 'strb', 'strh') and ops[1].type == ARM_OP_MEM:
                b = i.reg_name(ops[1].mem.base); d = ops[1].mem.disp; v = reg.get(rn(ops[0]), rn(ops[0]))
                if b == 'fp':
                    if rn(ops[0]) in ('r0', 'r1', 'r2', 'r3') and rn(ops[0]) not in reg and i.address < a + 0x30:
                        v = 'arg%s' % rn(ops[0])[1]
                    slot[d] = v
                elif reg.get(b) == 'BLOCK' or (isinstance(reg.get(b), str) and reg.get(b).startswith('BLOCK')):
                    vs = ('0x%x' % v) if isinstance(v, int) else v
                    print('  %x: %-4s block[0x%x] = %s%s%s' % (i.address, m, d, vs, ' (only if %s)' % cond if cond else '',
                                                              '   <- word 0: the command number' if d == 0 and base == b else ''))
                    stores.setdefault(d, []).append(vs) if base == b else None
            elif m == 'bl':
                t = ops[0].imm; n = byaddr.get(t, 'sub_%x' % t)
                if n.startswith('upc_start'):
                    print('  %x: %s(cmd=%s)' % (i.address, n, ('%d' % reg['r0']) if isinstance(reg.get('r0'), int) else reg.get('r0')))
                for r in ('r0', 'r1', 'r2', 'r3', 'ip', 'lr'): reg.pop(r, None)
                reg['r0'] = 'ret(%s)' % n
            elif m in ('add', 'sub', 'rsb', 'and', 'orr', 'bic', 'lsl', 'lsr', 'asr', 'mul', 'uxtb', 'sxtb', 'uxth', 'sxth', 'eor'):
                srcs = []
                for o in ops[1:]:
                    srcs.append(('0x%x' % (o.imm & 0xffffffff)) if o.type == ARM_OP_IMM else str(reg.get(rn(o), rn(o))) if o.type == ARM_OP_REG else '?')
                if m == 'add' and reg.get(rn(ops[1])) == 'BLOCK' and ops[2].type == ARM_OP_IMM:
                    reg[rn(ops[0])] = 'BLOCK'  # pointer into block: offsets then are relative; flag it
                    print('  %x: (pointer BLOCK+0x%x in %s)' % (i.address, ops[2].imm, rn(ops[0])))
                else:
                    reg[rn(ops[0])] = '%s(%s)' % (m, ','.join(srcs))
            elif m.startswith('v') or m.startswith('f'):
                pass
        except Exception as e:
            pass
    many = sorted(d for d, v in stores.items() if len(set(v)) > 1)
    if many:                                                          # one store per branch: the value depends on a test
        print('  stored more than once with different values (a branch picks one; read the compares with calls.py -b): '
              + ', '.join('block[0x%x] = %s' % (d, ' | '.join(dict.fromkeys(stores[d]))) for d in many))

