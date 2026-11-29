# args.py ENGINE.elf TARGET [TARGET...] [--tst=0xMASK,...]
# For every call of TARGET in the program: the calling function and the constant in r0 and r1
# when it is set by a mov/movw(/movt)/mvn within the few instructions before the call (else '?').
# --tst: also list the functions that test or mask a register with one of these constants.
import sys, bisect, collections
import os, sys                                   # modules: see tools/intake/README.md
sys.path[:0] = [p for p in os.environ.get('SINDOH_PYLIBS', r'D:\DP200\backup\tools_ext\pylibs').split(os.pathsep) if p]
from elftools.elf.elffile import ELFFile
from capstone import Cs, CS_ARCH_ARM, CS_MODE_ARM

elf = ELFFile(open(sys.argv[1], 'rb'))
targets = [a for a in sys.argv[2:] if not a.startswith('--')]
masks = []
for a in sys.argv[2:]:
    if a.startswith('--tst='):
        masks = [int(x, 0) for x in a[6:].split(',')]
funcs = sorted((s['st_value'] & ~1, s.name, s['st_size']) for s in elf.get_section_by_name('.dynsym').iter_symbols()
               if s['st_info']['type'] == 'STT_FUNC' and s['st_value'])
starts = [f[0] for f in funcs]
byname = {f[1]: f[0] for f in funcs}


def owner(addr):
    i = bisect.bisect_right(starts, addr) - 1
    return funcs[i][1] if i >= 0 else '?'


text = elf.get_section_by_name('.text')
base, data = text['sh_addr'], text.data()
md = Cs(CS_ARCH_ARM, CS_MODE_ARM)
for t in [t for t in targets if t not in byname]:
    print('not a function of this program, left out: %s' % t)
targets = [t for t in targets if t in byname]
taddr = {byname[t]: t for t in targets}
window = collections.deque(maxlen=14)
res = collections.defaultdict(list)
tst = collections.defaultdict(collections.Counter)
off = 0
while off < len(data):
    n = 0
    for i in md.disasm(data[off:], base + off):
        n += 1
        off = i.address + 4 - base
        if masks and i.mnemonic in ('tst', 'and', 'ands', 'bic', 'orr') and '#' in i.op_str:
            try:
                v = int(i.op_str.split('#')[-1], 0) & 0xffffffff
                if v in masks:
                    tst[v][owner(i.address) + ' (' + i.mnemonic + ')'] += 1
            except ValueError:
                pass
        if i.mnemonic == 'bl':
            try:
                dest = int(i.op_str.lstrip('#'), 0)
            except ValueError:
                dest = None
            if dest in taddr:
                regs = {}
                for j in window:
                    ops = j.op_str.split(', ')
                    if j.mnemonic in ('mov', 'movw', 'mvn') and len(ops) == 2 and ops[1].startswith('#'):
                        v = int(ops[1][1:], 0)
                        regs[ops[0]] = (~v & 0xffffffff) if j.mnemonic == 'mvn' else v
                    elif j.mnemonic == 'movt' and ops[0] in regs and isinstance(regs[ops[0]], int):
                        regs[ops[0]] = (regs[ops[0]] & 0xffff) | (int(ops[1][1:], 0) << 16)
                    elif j.mnemonic == 'mov' and len(ops) == 2 and ops[1] in regs:
                        regs[ops[0]] = regs[ops[1]]
                    elif ops and ops[0] in ('r0', 'r1', 'r2', 'r3') and not j.mnemonic.startswith(('str', 'cmp', 'tst', 'b')):
                        regs[ops[0]] = '?'
                    if j.mnemonic.startswith('bl'):
                        regs = {}
                f = lambda r: ('%#x' % regs[r]) if isinstance(regs.get(r), int) else '?'
                res[taddr[dest]].append((owner(i.address), f('r0'), f('r1')))
        window.append(i)
    if n == 0:
        off += 4
for t in targets:
    print('==== calls of %s: %d' % (t, len(res[t])))
    c = collections.Counter(res[t])
    for (fn, r0, r1), k in sorted(c.items(), key=lambda x: (x[0][1], x[0][0])):
        print('   r0=%-10s r1=%-8s %s%s' % (r0, r1, fn, ' x%d' % k if k > 1 else ''))
for m in masks:
    print('==== constant %#x used by: %s' % (m, ', '.join('%s x%d' % kv for kv in tst[m].most_common(25)) or '-'))
