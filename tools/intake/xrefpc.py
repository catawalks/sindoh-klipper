# xrefpc.py ENGINE.elf sym|0xADDR[:len] ... : functions with pc-relative (ldr lit; add pc) references into the range
import sys, struct, bisect, collections
import os, sys                                   # modules: see tools/intake/README.md
sys.path[:0] = [p for p in os.environ.get('SINDOH_PYLIBS', r'D:\DP200\backup\tools_ext\pylibs').split(os.pathsep) if p]
from elftools.elf.elffile import ELFFile
f = ELFFile(open(sys.argv[1], 'rb'))
dyn = f.get_section_by_name('.dynsym')
syms = {s.name: (s['st_value'], s['st_size']) for s in dyn.iter_symbols() if s.name}
funcs = sorted((s['st_value'] & ~1, s['st_size'], s.name) for s in dyn.iter_symbols()
               if s['st_info']['type'] == 'STT_FUNC' and s['st_shndx'] != 'SHN_UNDEF')
text = f.get_section_by_name('.text'); t0 = text['sh_addr']; td = text.data()
W = struct.unpack('<%dI' % (len(td) // 4), td[:len(td) // 4 * 4])
refs = []
for i, w in enumerate(W):
    # add rd, pc, rm with any rd (until 2026-12-11 only rd = pc matched, so
    # nearly every reference was missed: blind run 2X v1, 6 of 6 in one function)
    if (w & 0x0ff00000) == 0x00800000 and (w >> 28) == 0xe and ((w >> 16) & 0xf) == 0xf and not (w & 0x02000000):
        rm = w & 0xf
        for j in range(i - 1, max(i - 6, 0), -1):
            v = W[j]
            if (v & 0x0f7f0000) == 0x051f0000 and ((v >> 12) & 0xf) == rm:
                imm = v & 0xfff
                if not (v & 0x00800000): imm = -imm
                la = t0 + j * 4 + 8 + imm
                k = (la - t0) // 4
                if 0 <= k < len(W):
                    refs.append((t0 + i * 4, (W[k] + t0 + i * 4 + 8) & 0xffffffff))
                break
for a in sys.argv[2:]:
    if a.startswith('0x'):
        p = a.split(':'); lo = int(p[0], 16); n = int(p[1], 0) if len(p) > 1 else 4
    else:
        lo, n = syms[a]; n = max(n, 1)
    c = collections.defaultdict(list)
    for at, tg in refs:
        if lo <= tg < lo + n:
            k = bisect.bisect_right(funcs, (at, 1 << 30, '')) - 1
            c[funcs[k][2]].append('%x' % at)
    print('== %s: %s' % (a, ', '.join('%s(%s)' % (k, ' '.join(v[:6])) for k, v in sorted(c.items()))))
