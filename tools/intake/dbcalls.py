# dbcalls.py ENGINE.elf func|0xADDR:SIZE [func...]
# For every call of a db_get_var*/db_set_var* function inside the range: the table (r0), the column (r1),
# the third argument (r2: value for set, row/type for get), and for get calls the global (GOT symbol + offset)
# the result is stored to next. A store into a table indexed by a loop variable (the per-material
# rows) is printed as str[BASE+N*row]: the field of row 0 and the step per row. Works on Sindoh's -O0 PIC code.
import sys, struct
import os, sys                                   # modules: see tools/intake/README.md
sys.path[:0] = [p for p in os.environ.get('SINDOH_PYLIBS', r'D:\DP200\backup\tools_ext\pylibs').split(os.pathsep) if p]
from elftools.elf.elffile import ELFFile
from elftools.elf.relocation import RelocationSection
from capstone import Cs, CS_ARCH_ARM, CS_MODE_ARM

f = ELFFile(open(sys.argv[1], 'rb'))
segs = [(s['p_vaddr'], s.data()) for s in f.iter_segments() if s['p_type'] == 'PT_LOAD']
dyn = f.get_section_by_name('.dynsym')
syms = {s.name: s for s in dyn.iter_symbols() if s.name and s['st_shndx'] != 'SHN_UNDEF'}
byaddr = {s['st_value'] & ~1: n for n, s in syms.items()}
got = f.get_section_by_name('.got')['sh_addr']
ro = f.get_section_by_name('.rodata'); ro0, ro1 = ro['sh_addr'], ro['sh_addr'] + ro['sh_size']


def rd(a, n):
    for va, d in segs:
        if va <= a < va + len(d):
            return d[a - va:a - va + n]


def word(a):
    b = rd(a, 4)
    return struct.unpack('<I', b)[0] if b and len(b) == 4 else None


def cstr(a):
    b = (rd(a, 100) or b'').split(b'\0')[0]
    return b.decode('latin1')


sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from elfabs import is_absolute, Resolver
RES = Resolver(f)
md = Cs(CS_ARCH_ARM, CS_MODE_ARM)
for fn in sys.argv[2:]:
    if fn.startswith('0x'):
        a0, size = int(fn.split(':')[0], 16), int(fn.split(':')[1], 0)
    else:
        a0, size = syms[fn]['st_value'] & ~1, syms[fn]['st_size']
    code = rd(a0, size)
    absolute = is_absolute(code)         # 88PA6170 style: a literal is the address itself
    lit, cur, gotreg = {}, {}, set()
    ex = {}              # register -> (global or None, constant, step per row): an address or index being built
    pend = None          # pending get call waiting for its store
    lastgot = None
    for off in range(0, len(code) - 3, 4):
        a = a0 + off
        ins = next(md.disasm(code[off:off + 4], a), None)
        if ins is None:
            continue
        m, o = ins.mnemonic, ins.op_str
        ops = [x.strip() for x in o.split(',')]
        if m == 'ldr' and len(ops) >= 2 and ops[1].startswith('[fp'):
            ex[ops[0]] = (None, 0, 1)                                 # a local: taken as the row counter
        elif m == 'add' and len(ops) == 3 and ops[1] in ex and ops[2].startswith('#'):
            g, c, st = ex[ops[1]]
            ex[ops[0]] = (g, c + int(ops[2][1:], 0), st)
        elif m == 'lsl' and len(ops) == 3 and ops[1] in ex and ops[2].startswith('#') and not ex[ops[1]][0]:
            g, c, st = ex[ops[1]]
            ex[ops[0]] = (None, c << int(ops[2][1:], 0), st << int(ops[2][1:], 0))
        elif m == 'add' and len(ops) == 3 and ops[1] in ex and ops[2] in ex and bool(ex[ops[1]][0]) != bool(ex[ops[2]][0]):
            x, y = ex[ops[1]], ex[ops[2]]
            ex[ops[0]] = (x[0] or y[0], x[1] + y[1], x[2] + y[2])
        elif m == 'mul' and len(ops) == 3 and any(x in ex and not ex[x][0] for x in ops[1:]) \
                and any(isinstance(cur.get(x), int) for x in ops[1:]):
            row = [x for x in ops[1:] if x in ex and not ex[x][0]][0]     # row counter times a constant
            k = [cur[x] for x in ops[1:] if isinstance(cur.get(x), int)][0]
            ex[ops[0]] = (None, ex[row][1] * k, ex[row][2] * k)
        elif m == 'mov' and len(ops) == 2 and ops[1] in ex:
            ex[ops[0]] = ex[ops[1]]
        elif m == 'bl':
            ex.clear()
        elif m not in ('str', 'strb', 'strh', 'vstr', 'cmp', 'tst', 'push', 'b', 'bne', 'beq') and ops and ops[0] in ex                 and not (m == 'ldr' and len(ops) == 3 and ops[1].lstrip('[') in gotreg):
            ex.pop(ops[0], None)
        if m == 'ldr' and '[pc' in o:
            imm = int(o.split('#')[1].rstrip(']'), 16) if '#-' not in o else -int(o.split('#-')[1].rstrip(']'), 16)
            lit[ops[0]] = word(a + 8 + imm); cur.pop(ops[0], None); gotreg.discard(ops[0])
            if absolute and RES.describe(lit[ops[0]]):
                cur[ops[0]] = RES.describe(lit[ops[0]])
                g = RES.glob(lit[ops[0]])
                if g:
                    ex[ops[0]] = (g[0], g[1], 0)
        elif m == 'add' and len(ops) == 3 and ops[1] == 'pc' and ops[2] in lit:
            t = (lit[ops[2]] + a + 8) & 0xffffffff
            if t == got:
                gotreg.add(ops[0])
            else:
                cur[ops[0]] = ('"%s"' % cstr(t)) if ro0 <= t < ro1 else byaddr.get(t, '%#x' % t)
        elif m == 'ldr' and len(ops) == 3 and ops[1].lstrip('[') in gotreg and ops[2].rstrip(']') in lit:
            t = word((got + lit[ops[2].rstrip(']')]) & 0xffffffff)
            lastgot = byaddr.get(t, '%#x' % (t or 0))
            cur[ops[0]] = '&' + lastgot
            ex[ops[0]] = (lastgot, 0, 0)
        elif m in ('mov', 'movw') and len(ops) == 2:
            if ops[1].startswith('#'):
                cur[ops[0]] = int(ops[1][1:], 0)
            elif ops[1] in cur:
                cur[ops[0]] = cur[ops[1]]
            else:
                cur.pop(ops[0], None)
        elif m == 'movt' and isinstance(cur.get(ops[0]), int):
            cur[ops[0]] = (int(ops[1][1:], 0) << 16) | (cur[ops[0]] & 0xffff)
            if absolute and RES.describe(cur[ops[0]]):
                g = RES.glob(cur[ops[0]])
                cur[ops[0]] = RES.describe(cur[ops[0]])
                if g:
                    ex[ops[0]] = (g[0], g[1], 0)
        elif m == 'mvn' and len(ops) == 2 and ops[1].startswith('#'):
            cur[ops[0]] = ~int(ops[1][1:], 0)
        elif m in ('str', 'strb', 'strh', 'vstr') and pend and len(ops) >= 2 and ops[1].lstrip('[').rstrip(']') not in ('fp', 'sp'):
            base = ops[1].lstrip('[').rstrip(']')
            offs = ops[2].rstrip(']') if len(ops) > 2 else '#0'
            b = ex.get(base)
            idx = ex.get(offs) if len(ops) > 2 and not offs.startswith('#') else None
            sh = int(ops[3].rstrip(']').split('#')[1], 0) if len(ops) > 3 and 'lsl' in ops[3] else 0
            if b and b[0] and idx and not idx[0] and idx[2]:          # [global, index, lsl #n]
                print('%s  -> &%s %s[%#x+%d*row]' % (pend, b[0], m, b[1] + (idx[1] << sh), idx[2] << sh))
            elif b and b[0] and b[2] and offs.startswith('#'):        # [address built from the row, #d]
                print('%s  -> &%s %s[%#x+%d*row]' % (pend, b[0], m, b[1] + int(offs[1:], 0), b[2]))
            else:
                print('%s  -> %s %s%s' % (pend, cur.get(base, '?'), m, offs))
            pend = None
        elif m == 'bl' and o.startswith('#'):
            t = int(o[1:], 16)
            n = byaddr.get(t, '')
            if pend:
                print(pend + '  -> (no store before next call)')
                pend = None
            if n.startswith('db_get_var') or n.startswith('db_set_var'):
                a2 = cur.get('r2', '?')
                if isinstance(a2, int) and a2 & 0x80000000:
                    a2 = (a2 & 0xffffffff) - (1 << 32)       # constants are signed
                line = '%x %-18s %s . %s  arg2=%s' % (a, n, cur.get('r0', '?'), cur.get('r1', '?'), a2)
                if n.startswith('db_get'):
                    pend = line
                else:
                    print(line)
            for r in ('r0', 'r1', 'r2', 'r3'):
                cur.pop(r, None)
        elif ops and ops[0] in cur and m not in ('cmp', 'str', 'strb', 'strh', 'push', 'b', 'bne', 'beq', 'vstr', 'tst'):
            cur.pop(ops[0], None)
