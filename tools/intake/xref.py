# xref.py ENGINE.elf sym [sym...] : functions whose literal pool holds the GOT offset of each global
import sys, struct, bisect, collections
import os, sys                                   # modules: see tools/intake/README.md
sys.path[:0] = [p for p in os.environ.get('SINDOH_PYLIBS', r'D:\DP200\backup\tools_ext\pylibs').split(os.pathsep) if p]
from elftools.elf.elffile import ELFFile
f = ELFFile(open(sys.argv[1], 'rb'))
dyn = f.get_section_by_name('.dynsym')
syms = {s.name: s['st_value'] for s in dyn.iter_symbols() if s.name}
funcs = sorted((s['st_value'] & ~1, s['st_size'], s.name) for s in dyn.iter_symbols()
               if s['st_info']['type'] == 'STT_FUNC' and s['st_shndx'] != 'SHN_UNDEF')
got = f.get_section_by_name('.got'); g0 = got['sh_addr']; gd = got.data()
text = f.get_section_by_name('.text'); t0 = text['sh_addr']; td = text.data()
for name in sys.argv[2:]:
    a = syms[name]
    offs = {i for i in range(0, len(gd), 4) if struct.unpack_from('<I', gd, i)[0] == a}
    c = collections.Counter()
    for i in range(0, len(td) - 3, 4):
        if struct.unpack_from('<I', td, i)[0] in offs:
            k = bisect.bisect_right(funcs, (t0 + i, 1 << 30, '')) - 1
            c[funcs[k][2]] += 1
    print('== %s (got off %s): %s' % (name, sorted(hex(o) for o in offs), ', '.join('%s(%d)' % kv for kv in sorted(c.items()))))
