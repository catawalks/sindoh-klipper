# calls.py ENGINE.elf [-b] func|0xADDR:SIZE ...
# Routine outline with arguments: every call with the values in r0-r3 and d0-d3 where they can be
# followed (immediates, literals, strings, globals and their fields, locals set from those),
# and with -b also compares and branches. For Sindoh's -O0 PIC ARM code (hard-float).
import sys, struct
import os, sys                                   # modules: see tools/intake/README.md
sys.path[:0] = [p for p in os.environ.get('SINDOH_PYLIBS', r'D:\DP200\backup\tools_ext\pylibs').split(os.pathsep) if p]
from elftools.elf.elffile import ELFFile
from elftools.elf.relocation import RelocationSection
from capstone import Cs, CS_ARCH_ARM, CS_MODE_ARM

args = sys.argv[2:]
showb = '-b' in args
args = [a for a in args if a != '-b']
f = ELFFile(open(sys.argv[1], 'rb'))
segs = [(s['p_vaddr'], s.data()) for s in f.iter_segments() if s['p_type'] == 'PT_LOAD']
dyn = f.get_section_by_name('.dynsym')
syms = {s.name: s for s in dyn.iter_symbols() if s.name and s['st_shndx'] != 'SHN_UNDEF'}
byaddr = {}
for n, s in syms.items():
    byaddr.setdefault(s['st_value'] & ~1, n)
got = f.get_section_by_name('.got')['sh_addr']
ro = f.get_section_by_name('.rodata'); ro0, ro1 = ro['sh_addr'], ro['sh_addr'] + ro['sh_size']
plt = {}
for sec in f.iter_sections():
    if isinstance(sec, RelocationSection) and sec.name == '.rel.plt':
        pl = f.get_section_by_name('.plt')['sh_addr']
        for i, r in enumerate(sec.iter_relocations()):
            plt[pl + 20 + 12 * i] = dyn.get_symbol(r['r_info_sym']).name


def rd(a, n):
    for va, d in segs:
        if va <= a < va + len(d):
            return d[a - va:a - va + n]


def word(a):
    b = rd(a, 4)
    return struct.unpack('<I', b)[0] if b and len(b) == 4 else None


ABS = [False]                            # the routine being read is in the absolute style


def show(v):
    if isinstance(v, int) and ABS[0] and RES.describe(v & 0xffffffff):
        return RES.describe(v & 0xffffffff)   # an address built with movw/movt
    if isinstance(v, int):
        if v > 0x7fffffff:
            v -= 1 << 32
        return str(v) if -100000 < v < 100000 else '%#x' % (v & 0xffffffff)
    return str(v)


def imm(o):
    s = o.split('#')[1].rstrip(']!')
    return int(s, 0)


sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from elfabs import is_absolute, Resolver
RES = Resolver(f)
md = Cs(CS_ARCH_ARM, CS_MODE_ARM)
for fn in args:
    if fn.startswith('0x'):
        a0, size = int(fn.split(':')[0], 16), int(fn.split(':')[1], 0)
    else:
        a0, size = syms[fn]['st_value'] & ~1, syms[fn]['st_size']
    print('==== %s @ %#x (%d bytes)' % (fn, a0, size))
    code = rd(a0, size)
    absolute = is_absolute(code)         # 88PA6170 style: a literal is the address itself
    ABS[0] = absolute
    lit, cur, gotreg, loc = {}, {}, set(), {}
    lastcmp = None                       # (what was compared, the constant): the bound of a jump table
    table = set()                        # addresses that are jump table entries, not code to follow
    for off in range(0, len(code) - 3, 4):
        a = a0 + off
        if a in table:
            continue
        ins = next(md.disasm(code[off:off + 4], a), None)
        if ins is None:
            continue
        m, o = ins.mnemonic, ins.op_str
        ops = [x.strip() for x in o.split(',')]
        d = ops[0] if ops else ''
        if m == 'cmp' and len(ops) == 2 and ops[1].startswith('#'):
            lastcmp = (show(cur.get(ops[0], ops[0])), int(ops[1][1:], 0))
        if m in ('addls', 'ldrls') and d == 'pc' and 'lsl #2' in o and lastcmp:
            # a switch: "cmp x, #N; addls pc, pc, x, lsl #2; b default; b case0; b case1 ..." (branches)
            # or "ldrls pc, [pc, x, lsl #2]; b default; .word case0, case1 ..." (addresses)
            n = lastcmp[1] + 1
            dflt = next(md.disasm(code[off + 4:off + 8], a + 4), None)
            dt = int(dflt.op_str[1:], 16) if dflt is not None and dflt.mnemonic == 'b' else None
            by = {}
            for k in range(n):
                ea = a + 8 + 4 * k
                if m == 'ldrls':
                    t = word(ea)
                else:
                    e = next(md.disasm(code[ea - a0:ea - a0 + 4], ea), None)
                    t = int(e.op_str[1:], 16) if e is not None and e.mnemonic == 'b' and e.op_str.startswith('#') else None
                table.add(ea)
                by.setdefault(t, []).append(k)
            print('%x: switch on %s, %d cases: %s%s' % (a, lastcmp[0], n, '; '.join(
                '%s -> %s' % (','.join(map(str, ks)), '%x' % t if t is not None else '?')
                for t, ks in sorted(by.items(), key=lambda kv: kv[1][0])),
                '; else -> %x' % dt if dt is not None else ''))
            continue
        if m == 'ldr' and '[pc' in o:
            w = word(a + 8 + imm(o) if '#' in o else a + 8)
            lit[d] = w; cur[d] = w; gotreg.discard(d)
            if absolute and RES.describe(w):
                cur[d] = RES.describe(w)
        elif m == 'add' and len(ops) == 3 and ops[1] == 'pc' and ops[2] in lit:
            t = (lit[ops[2]] + a + 8) & 0xffffffff
            if t == got:
                gotreg.add(d); cur.pop(d, None)
            elif ro0 <= t < ro1:
                s = (rd(t, 80) or b'').split(b'\0')[0]
                cur[d] = '"%s"' % s.decode('latin1').replace('\n', '\\n') if s and all(c >= 9 for c in s) else 'ro:%#x' % t
            else:
                cur[d] = '&' + byaddr.get(t, '%#x' % t)
        elif m == 'ldr' and len(ops) == 3 and ops[1].lstrip('[') in gotreg and ops[2].rstrip(']') in lit:
            t = word((got + lit[ops[2].rstrip(']')]) & 0xffffffff)
            cur[d] = '&' + byaddr.get(t, '%#x' % (t or 0)); gotreg.discard(d)
        elif m in ('ldr', 'ldrb', 'ldrh', 'ldrsb', 'ldrsh') and len(ops) >= 2 and ops[1].startswith('[fp'):
            k = imm(o) if '#' in o else 0
            if k in loc: cur[d] = loc[k]
            else: cur[d] = 'L%d' % k
        elif m in ('str', 'strb', 'strh') and len(ops) >= 2 and ops[1].startswith('[fp'):
            k = imm(o) if '#' in o else 0
            if d in cur and not str(cur[d]).startswith('L'): loc[k] = cur[d]
            else: loc.pop(k, None)
        elif m in ('ldr', 'ldrb', 'ldrh') and len(ops) >= 2 and ops[1].lstrip('[').rstrip(']') in cur and str(cur[ops[1].lstrip('[').rstrip(']')]).startswith('&'):
            base = cur[ops[1].lstrip('[').rstrip(']')][1:]
            k = imm(o) if '#' in o else 0
            cur[d] = '%s[%#x]' % (base, k) if k else base
        elif m in ('mov', 'movw') and len(ops) == 2:
            if ops[1].startswith('#'): cur[d] = int(ops[1][1:], 0)
            elif ops[1] in cur: cur[d] = cur[ops[1]]
            else: cur.pop(d, None)
        elif m == 'movt' and isinstance(cur.get(d), int):
            cur[d] = (int(ops[1][1:], 0) << 16) | (cur[d] & 0xffff)
            if absolute and RES.describe(cur[d]):
                cur[d] = RES.describe(cur[d])
        elif m == 'mvn' and len(ops) == 2 and ops[1].startswith('#'):
            cur[d] = ~int(ops[1][1:], 0)
        elif m == 'vldr' and '[pc' in o:
            t = a + 8 + (imm(o) if '#' in o else 0)
            cur[d] = ('%g' % struct.unpack('<d', rd(t, 8))[0]) if d.startswith('d') else ('%gf' % struct.unpack('<f', rd(t, 4))[0])
        elif m == 'vldr' and ops[1].startswith('[fp'):
            k = imm(o); cur[d] = loc.get(('v', k), 'L%d' % k)
        elif m == 'vstr' and ops[1].startswith('[fp'):
            k = imm(o)
            if d in cur: loc[('v', k)] = cur[d]
            else: loc.pop(('v', k), None)
        elif m == 'vmov.f64' or (m == 'vmov' and len(ops) == 2):
            if ops[1] in cur: cur[d] = cur[ops[1]]
            elif ops[1].startswith('#'): cur[d] = ops[1][1:]
            else: cur.pop(d, None)
        elif m.startswith('vcvt') and len(ops) == 2 and ops[1] in cur:
            cur[d] = 'cvt(%s)' % show(cur[ops[1]])
        elif m in ('vmul.f64', 'vdiv.f64', 'vadd.f64', 'vsub.f64', 'mul', 'add', 'sub', 'rsb', 'lsl', 'asr', 'sdiv') and len(ops) == 3:
            x = cur.get(ops[1], ops[1]); y = cur.get(ops[2], ops[2].lstrip('#'))
            cur[d] = '(%s %s %s)' % (show(x), m.split('.')[0], show(y))
            if len(str(cur[d])) > 90: cur[d] = '(expr)'
        elif m in ('cmp', 'tst', 'vcmpe.f64', 'vcmp.f64') and showb:
            print('%x:   %s %s, %s' % (a, m, show(cur.get(ops[0], ops[0])), show(cur.get(ops[1], ops[1].lstrip('#')))))
        elif m in ('beq', 'bne', 'bgt', 'blt', 'bge', 'ble', 'bhi', 'bls', 'b', 'bmi', 'bpl', 'blo', 'bhs') and o.startswith('#'):
            t = int(o[1:], 16)
            if showb: print('%x:   %s -> %x' % (a, m, t))
            if m == 'b' and not (a0 <= t < a0 + size) and (byaddr.get(t) or plt.get(t)):
                print('%x: tail %s' % (a, byaddr.get(t) or plt.get(t)))
        elif m in ('bl', 'blx') and o.startswith('#'):
            t = int(o[1:], 16)
            n = byaddr.get(t) or (plt[t] + '@plt' if t in plt else 'sub_%x' % t)
            av = [show(cur[r]) for r in ('r0', 'r1', 'r2', 'r3') if r in cur]
            dv = ['%s=%s' % (r, cur[r]) for r in ('d0', 'd1', 'd2', 'd3') if r in cur]
            print('%x: %s(%s)%s' % (a, n, ', '.join(av), ('  ' + ' '.join(dv)) if dv else ''))
            for r in ('r0', 'r1', 'r2', 'r3', 'd0', 'd1', 'd2', 'd3', 's0', 'ip', 'lr'):
                cur.pop(r, None)
            cur['r0'] = 'ret'
            cur['d0'] = 'retd'
        elif m in ('bl', 'blx'):
            v = cur.get(o, '?')
            av = [show(cur[r]) for r in ('r0', 'r1', 'r2', 'r3') if r in cur and r != o]
            print('%x: call by address in %s = %s (%s)' % (a, o, show(v), ', '.join(av)))
            for r in ('r0', 'r1', 'r2', 'r3'): cur.pop(r, None)
        elif m in ('str', 'strb', 'strh', 'vstr') and len(ops) >= 2 and str(cur.get(ops[1].lstrip('[').rstrip(']'), '')).startswith('&'):
            base = cur[ops[1].lstrip('[').rstrip(']')][1:]
            k = imm(o) if '#' in o else 0
            print('%x:   %s%s = %s' % (a, base, '[%#x]' % k if k else '', show(cur.get(d, d))))
        elif d in cur and m not in ('cmp', 'push', 'tst', 'vcmpe.f64', 'vmrs', 'str', 'strb', 'strh', 'vstr'):
            cur.pop(d, None)
