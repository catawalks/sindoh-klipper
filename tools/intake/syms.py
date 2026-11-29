import sys
import os, sys                                   # modules: see tools/intake/README.md
sys.path[:0] = [p for p in os.environ.get('SINDOH_PYLIBS', r'D:\DP200\backup\tools_ext\pylibs').split(os.pathsep) if p]
from elftools.elf.elffile import ELFFile
f = ELFFile(open(sys.argv[1], 'rb'))
for s in f.iter_sections():
    print('#SEC %-20s %08x %08x %s' % (s.name, s['sh_addr'], s['sh_size'], s['sh_type']))
for name in ('.dynsym', '.symtab'):
    t = f.get_section_by_name(name)
    if not t: continue
    for s in t.iter_symbols():
        if s.name and s['st_shndx'] != 'SHN_UNDEF':
            print('%08x %6d %s %s' % (s['st_value'], s['st_size'], s['st_info']['type'][4:8], s.name))
