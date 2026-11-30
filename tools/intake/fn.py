# Annotated disassembly of named functions of Sindoh's PIC ARM engine ELF.
# usage: python -I fn.py ENGINE.elf [-q] func [func...]     (-q: only annotated lines)
# Resolves: pc-relative strings and data, GOT globals, call names (PLT too),
# movw/movt pairs, vldr float/double literals.
import sys, struct
import os, sys                                   # modules: see tools/intake/README.md
sys.path[:0] = [p for p in os.environ.get('SINDOH_PYLIBS', r'D:\DP200\backup\tools_ext\pylibs').split(os.pathsep) if p]
from elftools.elf.elffile import ELFFile
from elftools.elf.relocation import RelocationSection
from capstone import Cs, CS_ARCH_ARM, CS_MODE_ARM

path = sys.argv[1]
args = sys.argv[2:]
quiet = '-q' in args
args = [a for a in args if a != '-q']
f = ELFFile(open(path, 'rb'))
segs = [(s['p_vaddr'], s.data()) for s in f.iter_segments() if s['p_type'] == 'PT_LOAD']
dyn = f.get_section_by_name('.dynsym')
syms = {}
byaddr = {}
objs = []
for s in dyn.iter_symbols():
    if s.name and s['st_shndx'] != 'SHN_UNDEF':
        syms[s.name] = s
        byaddr.setdefault(s['st_value'] & ~1, s.name)
        if s['st_info']['type'] == 'STT_OBJECT':
            objs.append((s['st_value'], s['st_size'], s.name))
objs.sort()
got = f.get_section_by_name('.got')['sh_addr']
plt = {}
for sec in f.iter_sections():
    if isinstance(sec, RelocationSection) and sec.name == '.rel.plt':
        pl = f.get_section_by_name('.plt')['sh_addr']
        for i, r in enumerate(sec.iter_relocations()):
            plt[pl + 20 + 12 * i] = dyn.get_symbol(r['r_info_sym']).name
ro = f.get_section_by_name('.rodata')
ro0, ro1 = ro['sh_addr'], ro['sh_addr'] + ro['sh_size']


def rd(a, n):
    for va, d in segs:
        if va <= a < va + len(d):
            return d[a - va:a - va + n]
    return None


def word(a):
    b = rd(a, 4)
    return struct.unpack('<I', b)[0] if b and len(b) == 4 else None


def name(a):
    if a in byaddr:
        return byaddr[a]
    if a in plt:
        return plt[a] + '@plt'
    import bisect
    i = bisect.bisect_right(objs, (a, 1 << 40, '')) - 1
    if i >= 0:
        va, sz, n = objs[i]
        if va <= a < va + max(sz, 1):
            return '%s+0x%x' % (n, a - va)
    return None


def describe(a):
    n = name(a)
    if n:
        return n
    if ro0 <= a < ro1:
        b = rd(a, 120) or b''
        s = b.split(b'\0')[0]
        if s and all(32 <= c < 127 or c in (9, 10, 13) for c in s):
            return '"%s"' % s.decode().replace('\n', '\\n')
        w = word(a)
        return 'rodata %#x (word %#x)' % (a, w if w is not None else 0)
    return '%#x' % a


sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from elfabs import is_absolute, Resolver
RES = Resolver(f)
md = Cs(CS_ARCH_ARM, CS_MODE_ARM)
for fn in args:
    if fn.startswith('0x'):
        a0 = int(fn.split(':')[0], 16); size = int(fn.split(':')[1], 0)
    else:
        s = syms[fn]
        a0, size = s['st_value'] & ~1, s['st_size']
    print('==== %s @ %#x (%d bytes)' % (fn, a0, size))
    code = rd(a0, size)
    absolute = is_absolute(code)         # 88PA6170 style: a literal is the address itself
    lit = {}
    val = {}
    gotreg = set()
    pending_mov = {}
    for off in range(0, len(code) - 3, 4):
        a = a0 + off
        ins = next(md.disasm(code[off:off + 4], a), None)
        if ins is None:
            w = struct.unpack('<I', code[off:off + 4])[0]
            if not quiet:
                print('%x: .word %#010x' % (a, w))
            continue
        m, o = ins.mnemonic, ins.op_str
        note = ''
        ops = [x.strip() for x in o.split(',')]
        if m == 'ldr' and '[pc' in o:
            imm = int(o.split('#')[1].rstrip(']'), 16) if '#' in o else 0
            if '#-' in o:
                imm = -int(o.split('#-')[1].rstrip(']'), 16)
            w = word(a + 8 + imm)
            lit[ops[0]] = w
            val.pop(ops[0], None)
            gotreg.discard(ops[0])
            note = '=%#x' % (w or 0)
            if absolute and RES.describe(w):
                note += ' ' + RES.describe(w)
                val[ops[0]] = w
        elif m == 'add' and len(ops) == 3 and ops[1] == 'pc' and ops[2] in lit:
            t = (lit[ops[2]] + a + 8) & 0xffffffff
            if t == got:
                gotreg.add(ops[0]); note = 'GOT'
            else:
                note = describe(t)
                val[ops[0]] = t
        elif m == 'ldr' and len(ops) == 3 and ops[1].lstrip('[') in gotreg and ops[2].rstrip(']') in lit:
            t = word((got + lit[ops[2].rstrip(']')]) & 0xffffffff)
            note = '&' + describe(t) if t is not None else '?'
        elif m in ('bl', 'blx', 'b') and o.startswith('#'):
            t = int(o[1:], 16)
            n = name(t)
            if m != 'b' or n:
                note = 'call ' + (n or '?') if m != 'b' else 'tail ' + n
        elif m in ('vldr',) and '[pc' in o:
            imm = int(o.split('#')[1].rstrip(']'), 16) if '#-' not in o else -int(o.split('#-')[1].rstrip(']'), 16)
            t = a + 8 + imm
            if ops[0].startswith('d'):
                note = 'double %r' % struct.unpack('<d', rd(t, 8))[0]
            else:
                note = 'float %r' % struct.unpack('<f', rd(t, 4))[0]
        elif m in ('mov', 'movw') and len(ops) == 2 and ops[1].startswith('#'):
            pending_mov[ops[0]] = int(ops[1][1:], 0)
            if int(ops[1][1:], 0) > 9:
                note = '%d' % int(ops[1][1:], 0)
        elif m == 'movt' and ops[0] in pending_mov:
            v = (int(ops[1][1:], 0) << 16) | (pending_mov[ops[0]] & 0xffff)
            note = '= %#x (%d) float %g' % (v, v, struct.unpack('<f', struct.pack('<I', v))[0])
        elif m == 'mvn' and len(ops) == 2 and ops[1].startswith('#'):
            note = '%d' % (~int(ops[1][1:], 0))
        if m not in ('mov', 'movw', 'movt') and ops and ops[0] in pending_mov and m not in ('str', 'cmp', 'push', 'bl', 'b'):
            pending_mov.pop(ops[0], None)
        if note or not quiet:
            print('%x: %-7s %-28s %s' % (a, m, o, ('; ' + note) if note else ''))
