# sites.py ENGINE.elf TARGET [-n=LINES] [--loader=engine_loadDBValue] [--only=CALLER,...]
# Every call of TARGET in the whole program, each with the lines of the caller's outline
# that lead up to it (calls.py -b: compares, branches, the calls and messages before),
# so the condition a call sits under and the message printed with it can be read in one
# place. Fields of globals the loader fills from the database are shown with the column
# (dbcalls.py on the loader). For questions like "when is each fan switched, and to what".
import sys, struct, os, re, subprocess
sys.path[:0] = [p for p in os.environ.get('SINDOH_PYLIBS', r'D:\DP200\backup\tools_ext\pylibs').split(os.pathsep) if p]
from elftools.elf.elffile import ELFFile

args = [a for a in sys.argv[1:] if not a.startswith('-')]
opts = dict((a.split('=', 1) + [''])[:2] for a in sys.argv[1:] if a.startswith('-'))
if len(args) < 2:
    sys.exit(open(__file__).read().split('import')[0])
N = int(opts.get('-n', '8'))
here = os.path.dirname(os.path.abspath(__file__))
f = ELFFile(open(args[0], 'rb'))
dyn = f.get_section_by_name('.dynsym')
syms = {s.name: s for s in dyn.iter_symbols() if s.name and s['st_shndx'] != 'SHN_UNDEF'}
funcs = sorted((s['st_value'] & ~1, s['st_size'], n) for n, s in syms.items() if s['st_info']['type'] == 'STT_FUNC')
text = f.get_section_by_name('.text')
T0, TD = text['sh_addr'], text.data()
target = syms[args[1]]['st_value'] & ~1


def run(tool, *a):
    return subprocess.run([sys.executable, '-I', os.path.join(here, tool), args[0]] + list(a),
                          capture_output=True, text=True).stdout


# database columns behind the fields of globals
cols = {}
for line in run('dbcalls.py', opts.get('--loader', 'engine_loadDBValue')).splitlines():
    m = re.search(r'"(\w+)" \. "(\w+)".*-> &(\w+) v?str#(\w+)$', line)
    if m:
        cols[(m.group(3), int(m.group(4), 0))] = '%s.%s' % (m.group(1), m.group(2))


def name_fields(s):
    def sub(m):
        c = cols.get((m.group(1), int(m.group(2), 0)))
        return '%s[%s]{%s}' % (m.group(1), m.group(2), c) if c else m.group(0)
    return re.sub(r'(\w+)\[(0x[0-9a-f]+|\d+)\]', sub, s)


# callers: every bl to the target, by function
callers = {}
for i in range(0, len(TD) - 3, 4):
    w = struct.unpack_from('<I', TD, i)[0]
    if w >> 24 == 0xeb:
        rel = w & 0xffffff
        rel -= (rel & 0x800000) << 1
        if T0 + i + 8 + rel * 4 == target:
            a = T0 + i
            fn = next((n for va, size, n in funcs if va <= a < va + size), None)
            if fn is None:                           # no symbol: the stretch up to the next named function
                prev = max((va + size for va, size, n in funcs if va + size <= a), default=T0)
                nxt = min((va for va, size, n in funcs if va > a), default=T0 + len(TD))
                fn = '%#x:%#x' % (prev, nxt - prev)
            callers.setdefault(fn, []).append(a)
only = set(filter(None, opts.get('--only', '').split(',')))
print('%s: %d calls in %d routines' % (args[1], sum(len(v) for v in callers.values()), len(callers)))
for fn in sorted(callers):
    if only and fn not in only:
        continue
    out = run('calls.py', '-b', fn).splitlines()
    idx = {}
    for k, line in enumerate(out):
        m = re.match(r'([0-9a-f]+):', line)
        if m:
            idx[int(m.group(1), 16)] = k
    label = fn
    if fn.startswith('0x'):                          # no symbol: say which named routine it follows
        a0 = int(fn.split(':')[0], 16)
        before = max(((va, n) for va, size, n in funcs if va <= a0), default=None)
        if before:
            label = '%s (no symbol; the code after %s)' % (fn, before[1])
    print('\n######## %s (%d calls)' % (label, len(callers[fn])))
    last = -1
    for a in callers[fn]:
        k = idx.get(a)
        if k is None:
            print('  %x: call not in the outline' % a)
            continue
        lo = max(last + 1, k - N, 1)
        if lo > last + 1:
            print('  ...')
        for line in out[lo:k + 1]:
            print(('>>' if line.startswith('%x:' % a) else '  ') + name_fields(line)[:230])
        last = k
