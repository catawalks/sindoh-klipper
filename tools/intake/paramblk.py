# paramblk.py ENGINE.elf DATABASE [--loader=engine_loadDBValue] [--out=FILE] [-v]
# The parameter blocks the motion program writes into the shared memory for the FM core
# (the filament load, unload and pipe cleaning values among them), built on the PC:
#   1. every routine that writes a block: the place in the shared memory and the size
#      (the ioctl 0xc0047524 with the offset, then a write of N bytes);
#   2. who calls it and with which pointer (a global plus an offset);
#   3. which database column the loader stores at which offset of that global
#      (dbcalls.py on the loader), one value or one per row of a table;
#   4. the values, from DATABASE: a unit's SQLite file (read only) or the text
#      sqldefaults.py writes.
#   --global=SYMBOL[+SRC]@OFFSET:SIZE,...  also build a block the driver set-up copies from a
#      global (machine_Constraints: offset and size from the layout; SRC is the offset inside
#      the global the copy starts at), from the same stores
#   --word=OFFSET=VALUE,...  32-bit words to add to the --out file (a word the program sets
#      itself and not from the database: the model bits at the start of machine_Constraints)
#   A table with one row is read at that row whatever its NO is (the counters table).
# It prints each block with its fields and, with --out, writes a file the command probe
# loads with --mem=FILE (lines: OFFSET HEXBYTES). No vendor code runs.
import sys, struct, os, re, subprocess, sqlite3
sys.path[:0] = [p for p in os.environ.get('SINDOH_PYLIBS', r'D:\DP200\backup\tools_ext\pylibs').split(os.pathsep) if p]
from elftools.elf.elffile import ELFFile
from capstone import Cs, CS_ARCH_ARM, CS_MODE_ARM

args = [a for a in sys.argv[1:] if not a.startswith('-')]
opts = dict((a.split('=', 1) + [''])[:2] for a in sys.argv[1:] if a.startswith('-'))
if len(args) < 2:
    sys.exit(open(__file__).read().split('import')[0])
LOADER = opts.get('--loader', 'engine_loadDBValue')
f = ELFFile(open(args[0], 'rb'))
segs = [(s['p_vaddr'], s.data()) for s in f.iter_segments() if s['p_type'] == 'PT_LOAD']
dyn = f.get_section_by_name('.dynsym')
syms = {s.name: s for s in dyn.iter_symbols() if s.name and s['st_shndx'] != 'SHN_UNDEF'}
funcs = sorted((s['st_value'] & ~1, s['st_size'], n) for n, s in syms.items() if s['st_info']['type'] == 'STT_FUNC')
byaddr = {s['st_value'] & ~1: n for n, s in syms.items()}
got = f.get_section_by_name('.got')['sh_addr']
text = f.get_section_by_name('.text')
T0, TD = text['sh_addr'], text.data()
md = Cs(CS_ARCH_ARM, CS_MODE_ARM)
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from elfabs import Resolver
RES = Resolver(f)


def word(a):
    for va, d in segs:
        if va <= a < va + len(d) - 3:
            return struct.unpack_from('<I', d, a - va)[0]


def func_of(a):
    for va, size, n in funcs:
        if va <= a < va + size:
            return n
    return '%#x' % a


def dis(a, n):
    return list(md.disasm(TD[a - T0:a - T0 + 4 * n], a))


def imm(ins):
    return int(ins.op_str.split('#')[-1], 0)


# 1. the writers: the "set offset" ioctl 0xc0047524, built with movw/movt (position
#    independent programs) or loaded as a literal (absolute programs, 88PA6170)
sites = []
for i in range(0, len(TD) - 7, 4):
    if TD[i:i + 8] == bytes.fromhex('241507e304104ce3'):
        sites.append(T0 + i)
    else:
        w = struct.unpack_from('<I', TD, i)[0]
        if (w & 0xff7ff000) == 0xe51f1000:                    # ldr r1, [pc, #+-n]
            la = T0 + i + 8 + ((w & 0xfff) if w & 0x800000 else -(w & 0xfff))
            if T0 <= la < T0 + len(TD) - 3 and struct.unpack_from('<I', TD, la - T0)[0] == 0xc0047524:
                sites.append(T0 + i)
writers = {}                              # function -> (offset, size)
for a in sites:
    off = size = None
    for ins in reversed(dis(a - 16, 4)):                      # the offset: r2 set just before ...
        if ins.mnemonic in ('movw', 'mov') and ins.op_str.startswith('r2, #'):
            off = imm(ins)
            break
    seen_call = False
    for ins in dis(a + 4, 14):
        if ins.mnemonic == 'bl':
            if seen_call:
                break
            seen_call = True
        elif ins.mnemonic in ('movw', 'mov') and ins.op_str.startswith('r2, #'):
            if not seen_call:
                off = imm(ins)                                # ... or between the literal and the call
            else:
                size = imm(ins)
                break
    if off is not None and size is not None:
        writers.setdefault(func_of(a), (off, size))

# 2. the callers and the pointer in r0
sources = {}                              # writer -> set of (global, offset, caller)
for i in range(0, len(TD) - 3, 4):
    w = struct.unpack_from('<I', TD, i)[0]
    if w >> 24 != 0xeb:
        continue
    rel = w & 0xffffff
    rel -= (rel & 0x800000) << 1
    t = byaddr.get(T0 + i + 8 + rel * 4)
    if t not in writers:
        continue
    lit, val = {}, {}
    for ins in dis(T0 + i - 48, 12):
        m, ops = ins.mnemonic, [x.strip(' []') for x in ins.op_str.split(',')]
        if m == 'ldr' and ops[1] == 'pc':
            lit[ops[0]] = word(ins.address + 8 + int(ops[2].lstrip('#'), 0))
            val.pop(ops[0], None)
            g = RES.glob(lit[ops[0]] or 0) if RES.absolute else None   # absolute programs: the literal is the global
            if g:
                val[ops[0]] = g
        elif m == 'ldr' and len(ops) == 3 and ops[2] in lit:
            g = byaddr.get(word((got + lit[ops[2]]) & 0xffffffff) or 0)
            val[ops[0]] = (g, 0) if g else None
        elif m == 'add' and len(ops) == 3 and val.get(ops[1]) and ops[2].startswith('#'):
            val[ops[0]] = (val[ops[1]][0], val[ops[1]][1] + int(ops[2][1:], 0))
        elif m == 'mov' and len(ops) == 2 and ops[1] in val:
            val[ops[0]] = val[ops[1]]
        elif m == 'bl':
            lit, val = {}, {}
        elif ops and ops[0] in val and m not in ('str', 'cmp'):
            val.pop(ops[0], None)
    src = val.get('r0')
    sources.setdefault(t, set()).add((src[0], src[1], func_of(T0 + i)) if src else (None, 0, func_of(T0 + i)))

# 3. the loader's stores into globals
here = os.path.dirname(os.path.abspath(__file__))
out = subprocess.run([sys.executable, '-I', os.path.join(here, 'dbcalls.py'), args[0], LOADER],
                     capture_output=True, text=True).stdout
fields = {}                               # global -> list of (offset, step per row, table, column, kind)
for line in out.splitlines():
    m = re.search(r'db_get_var_(\w+)\s+"(\w+)" \. "(\w+)".*-> &(\w+) (v?str)(?:#(-?\w+)|\[(\w+)\+(\d+)\*row\])$', line)
    if not m:
        continue
    kind, table, col, g, st, o1, o2, step = m.groups()
    fields.setdefault(g, []).append((int(o1 if o1 is not None else o2, 0), int(step or 0), table, col,
                                     'double' if 'double' in kind else 'int'))

# 4. the values
head = open(args[1], 'rb').read(16)
if head.startswith(b'SQLite format 3'):
    db = sqlite3.connect('file:%s?mode=ro' % args[1].replace('\\', '/'), uri=True)
    tables = {r[0].upper(): r[0] for r in db.execute("select name from sqlite_master where type='table'")}

    def value(table, col, no):
        t = tables.get(table.upper())
        if not t:
            return None
        cols = {r[1].upper(): r[1] for r in db.execute('pragma table_info("%s")' % t)}
        if col.upper() not in cols:
            return None
        r = db.execute('select "%s" from "%s" where NO=?' % (cols[col.upper()], t), (no,)).fetchone()
        if not r:
            allr = db.execute('select "%s" from "%s"' % (cols[col.upper()], t)).fetchall()
            r = allr[0] if len(allr) == 1 else None
        return r[0] if r else None

    def rows(table):
        t = tables.get(table.upper())
        return [r[0] for r in db.execute('select NO from "%s" order by NO' % t)] if t else []
else:                                     # sqldefaults.py text: TABLE . COLUMN [NO=n] = value
    txt = {}
    for line in open(args[1], encoding='utf-8'):
        m = re.match(r'(\w+) \. (\w+) \[NO=(-?\d+)\] = (.*)', line)
        if m:
            txt[(m.group(1).upper(), m.group(2).upper(), int(m.group(3)))] = m.group(4)

    def value(table, col, no):
        return txt.get((table.upper(), col.upper(), no))

    def rows(table):
        return sorted(set(k[2] for k in txt if k[0] == table.upper()))
NO = int(opts.get('--no', '4'))           # the row the plain lookups read (the SQL text in db_get_var says which)

for spec in filter(None, opts.get('--global', '').split(',')):
    g, rest = spec.split('@')
    g, src = (g.split('+') + ['0'])[:2]
    name = 'set-up copy of %s+%#x' % (g, int(src, 0))
    writers[name] = (int(rest.split(':')[0], 0), int(rest.split(':')[1], 0))
    sources[name] = {(g, int(src, 0), 'driver set-up')}
lines = []
for name in sorted(writers, key=lambda n: writers[n][0]):
    off, size = writers[name]
    srcs = sorted(sources.get(name, []), key=str)
    gl = sorted(set((g, k) for g, k, c in srcs if g))
    print('==== %s: shared memory offset %#x (%d), %d bytes' % (name, off, off, size))
    print('     called by: %s' % (', '.join(sorted(set(c for g, k, c in srcs))) or 'no one'))
    if not gl:
        print('     pointer: not a global plus offset (a local the caller fills, or no caller): not built')
        continue
    for g, k in gl:
        blk = bytearray(size)
        known = 0
        print('     from &%s+%#x' % (g, k))
        for fo, step, table, col, kind in sorted(fields.get(g, [])):
            nos = rows(table) if step else [NO]
            for n, no in enumerate(nos):
                o = fo + (step * no if step else 0) - k
                if not 0 <= o <= size - (8 if kind == 'double' else 4):
                    continue
                v = value(table, col, no)
                if v is None:
                    print('       +%#05x %s.%s%s: NOT IN THE DATABASE' % (o, table, col, ' row %d' % no if step else ''))
                    continue
                if kind == 'double':
                    struct.pack_into('<d', blk, o, float(v))
                else:
                    struct.pack_into('<i', blk, o, int(float(v)))
                known += 1
                if '-v' in opts or not step or n == 0:
                    print('       +%#05x %s.%s%s = %s' % (o, table, col, (' row %d (one per row, step %d)' % (no, step))
                                                           if step else '', v))
        print('     %d values placed; the rest of the block is zero unless another routine fills it' % known)
        if len(gl) == 1 and known:
            lines.append('%#x %s  # %s from %s+%#x' % (off, blk.hex(), name, g, k))
for kv in filter(None, opts.get('--word', '').split(',')):
    lines.append('%#x %s  # --word' % (int(kv.split('=')[0], 0), struct.pack('<I', int(kv.split('=')[1], 0) & 0xffffffff).hex()))
if '--out' in opts:
    open(opts['--out'], 'w', encoding='utf-8', newline='\n').write('\n'.join(lines) + '\n')
    print('written: %s (%d blocks)' % (opts['--out'], len(lines)))
