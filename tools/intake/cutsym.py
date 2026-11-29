# cutsym.py ENGINE.elf symbol out.bin [length]  : write the bytes of a data symbol
import sys
import os, sys                                   # modules: see tools/intake/README.md
sys.path[:0] = [p for p in os.environ.get('SINDOH_PYLIBS', r'D:\DP200\backup\tools_ext\pylibs').split(os.pathsep) if p]
from elftools.elf.elffile import ELFFile
f = ELFFile(open(sys.argv[1], 'rb'))
s = [x for x in f.get_section_by_name('.dynsym').iter_symbols() if x.name == sys.argv[2]][0]
n = int(sys.argv[4], 0) if len(sys.argv) > 4 else s['st_size']
for seg in f.iter_segments():
    if seg['p_type'] == 'PT_LOAD' and seg['p_vaddr'] <= s['st_value'] < seg['p_vaddr'] + seg['p_filesz']:
        d = seg.data()[s['st_value'] - seg['p_vaddr']:][:n]
        open(sys.argv[3], 'wb').write(d); print(sys.argv[2], hex(s['st_value']), len(d))
