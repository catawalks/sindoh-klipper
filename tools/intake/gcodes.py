# gcodes.py ENGINE.elf [FILE.gcode...] [--max=N]
# The codes the motion program's print file parser knows, for step 15 of docs/model_intake.md.
# parsedDataC::parseGcode looks at the letter and the number of a line and calls one function
# per code (parseGcode_M104 and so on). Its compares and branches are followed here for every
# letter with every number from 0 to N (999), so a code that is taken and has no function of
# its own shows too. With example print files: the codes in them, how often, and whether
# the parser knows them.
# Not covered: codes handled before this parser sees the line (a line is read by gMunger first)
# and what a handler does with a code (calls.py on it).
import sys, os, re, struct, collections
sys.path[:0] = [p for p in os.environ.get('SINDOH_PYLIBS', r'D:\DP200\backup\tools_ext\pylibs').split(os.pathsep) if p]
from elftools.elf.elffile import ELFFile
from elftools.elf.relocation import RelocationSection
from capstone import Cs, CS_ARCH_ARM, CS_MODE_ARM

args = [a for a in sys.argv[1:] if not a.startswith('-')]
opts = dict((a.split('=', 1) + [''])[:2] for a in sys.argv[1:] if a.startswith('-'))
if not args or '--help' in opts:
    sys.exit(open(__file__, encoding='utf-8').read().split('import')[0])
elf = ELFFile(open(args[0], 'rb'))
dyn = elf.get_section_by_name('.dynsym')
funcs = {s.name: (s['st_value'] & ~1, s['st_size']) for s in dyn.iter_symbols()
         if s['st_info']['type'] == 'STT_FUNC' and s['st_value']}
names = {v[0]: k for k, v in funcs.items()}
rel, plt = elf.get_section_by_name('.rel.plt'), elf.get_section_by_name('.plt')
for i, r in enumerate(rel.iter_relocations() if isinstance(rel, RelocationSection) and plt else ()):
    names[plt['sh_addr'] + 20 + 12 * i] = dyn.get_symbol(r['r_info_sym']).name
parser = [n for n in funcs if re.search(r'parsedDataC?10parseGcodeE', n)]
if not parser:
    sys.exit('no parsedDataC::parseGcode in this program')
a0, size = funcs[parser[0]]
sec = next(s for s in elf.iter_sections() if s['sh_addr'] <= a0 < s['sh_addr'] + s['sh_size'])
code = sec.data()[a0 - sec['sh_addr']:a0 - sec['sh_addr'] + size]
md = Cs(CS_ARCH_ARM, CS_MODE_ARM)
ins = {}
for o in range(0, size - 3, 4):
    i = next(md.disasm(code[o:o + 4], a0 + o), None)
    if i is not None:
        ins[a0 + o] = (i.mnemonic, [x.strip() for x in i.op_str.split(',')])


def imm(s):
    return int(s.strip('[]!').lstrip('#'), 0)


# The two locals: the letter is the one compared with both 'G' and 'g', the number the one
# atoi's result is stored in just before.
slot, start, last, number, letter = {}, None, None, None, None
seen = collections.defaultdict(set)
for a, (m, o) in sorted(ins.items()):
    if m in ('ldr', 'ldrb', 'ldrsb') and len(o) == 3 and o[1] == '[fp':
        slot[o[0]] = imm(o[2])
    elif m == 'bl':
        last = names.get(imm(o[0]), '')
        slot.clear()
    elif m == 'str' and o[1] == '[fp' and last == 'atoi':
        number, last = imm(o[2]), None
    elif m == 'cmp' and o[0] in slot and o[1].startswith('#'):
        s = slot[o[0]]
        seen[s].add(imm(o[1]))
        if imm(o[1]) == ord('G') and number is not None and letter is None:
            letter, start = s, a - 4             # the load before the compare
if letter is None or not {ord('G'), ord('g')} <= seen[letter]:
    sys.exit('the parser\'s compare on the letter was not found: read it with calls.py -b %s' % parser[0])

COND = {'eq': lambda x, y: x == y, 'ne': lambda x, y: x != y, 'gt': lambda x, y: x > y, 'lt': lambda x, y: x < y,
        'ge': lambda x, y: x >= y, 'le': lambda x, y: x <= y, 'hi': lambda x, y: x > y, 'ls': lambda x, y: x <= y,
        'lo': lambda x, y: x < y, 'hs': lambda x, y: x >= y, '': lambda x, y: True}


def follow(ch, n):
    """The place the parser gets to with this letter and number: (address, first function called)."""
    a, reg, flag, steps, first = start, {}, (0, 0), 0, []
    while steps < 400 and a in ins:
        steps += 1
        m, o = ins[a]
        if m == 'bl':                            # a helper may come before the code's own function
            f = names.get(imm(o[0]), '%#x' % imm(o[0]))
            first.append((a, f))
            if 'parseGcode_' in f:
                return a, f
            if len(first) == 3:
                break
            for r in ('r0', 'r1', 'r2', 'r3'):
                reg.pop(r, None)
        elif m in ('ldr', 'ldrb', 'ldrsb') and len(o) == 3 and o[1] == '[fp':
            v = {letter: ord(ch), number: n}.get(imm(o[2]))
            reg.pop(o[0], None)
            if v is not None:
                reg[o[0]] = v
        elif m == 'ldrb' and len(o) == 2:        # a character of the line: the one after the letter
            reg[o[0]] = ord(str(n)[0])
        elif m in ('mov', 'movw') and len(o) == 2:
            v = imm(o[1]) if o[1].startswith('#') else reg.get(o[1])
            reg.pop(o[0], None)
            if v is not None:
                reg[o[0]] = v
        elif m in ('sub', 'add') and len(o) == 3 and o[1] in reg and o[2].startswith('#'):
            reg[o[0]] = reg[o[1]] + (imm(o[2]) if m == 'add' else -imm(o[2]))
        elif m == 'cmp':
            y = imm(o[1]) if o[1].startswith('#') else reg.get(o[1])
            if o[0] not in reg or y is None:
                break                            # depends on something else than the letter and number
            flag = (reg[o[0]], y)
        elif m in ('addls', 'ldrls') and o[0] == 'pc':
            if flag[0] <= flag[1] and flag[0] >= 0:
                k = a + 8 + 4 * flag[0]
                a = k if m == 'addls' else struct.unpack_from('<I', code, k - a0)[0]
                continue
        elif m[0] == 'b' and m[1:] in COND and o[0].startswith('#'):
            if COND[m[1:]](*flag):
                a = imm(o[0])
                continue
        elif o and o[0] in reg:
            reg.pop(o[0])
        a += 4
    return first[0] if first else (a, '')


top = int(opts.get('--max', '') or '999', 0)
known, taken = {}, {}
for ch in 'ABCDEFGHIJKLMNOPQRSTUVWXYZ':
    ends = {n: follow(ch, n) for n in range(top + 1)}
    where, many = collections.Counter(e[0] for e in ends.values()).most_common(1)[0]
    common = 'parseGcode_' in ends[next(n for n in ends if ends[n][0] == where)][1]
    if common:                                   # one function for the letter with any number (T)
        known[ch] = ends[0][1]
        continue
    for n, (a, f) in ends.items():
        if a != where:
            (known if 'parseGcode_' in f else taken)['%s%d' % (ch, n)] = f


def short(f):
    m = re.search(r'\d+(parseGcode_\w+?)E(P|i|v)', f)
    return m.group(1) if m else re.sub(r'^_ZN\d+', '', f)[:50] or 'nothing called'


print('==== codes the parser hands to a function of their own (%s @ %#x): %d' % (parser[0], a0, len(known)))
for c, f in known.items():
    print('  %-5s %s' % (c if c[1:] else c + 'n', short(f)))
print('==== codes it takes without one: %s' % (', '.join('%s (%s)' % (c, short(f)) for c, f in taken.items()) or 'none'))
called = {names.get(imm(o[0]), '') for m, o in ins.values() if m == 'bl'}
extra = sorted({short(n) for n in funcs if 'parsedDataC' in n and '_calcPulse' not in n and re.search(r'\d+parseGcode_[A-Z]', n)}
               - {short(f) for f in known.values()})
if extra:                                        # TX: a text after the letter, not a number
    print('==== parser functions not reached by a letter and a number: '
          + ', '.join(n + ('' if any(short(f) == n for f in called if f) else ' (not called from here)') for n in extra))
for path in args[1:]:
    c = collections.Counter()
    with open(path, encoding='latin-1') as fh:
        for line in fh:
            m = re.match(r'\s*(?:N\d+\s*)?([A-Za-z])(\d+)', line)
            if m:
                c['%s%d' % (m.group(1).upper(), int(m.group(2)))] += 1
    print('==== %s' % os.path.basename(path))
    for k, n in sorted(c.items(), key=lambda kv: (kv[0][0], int(kv[0][1:]))):
        print('  %-5s x%-7d %s' % (k, n, 'known' if k in known or k[0] in known else
                                   'taken, no function' if k in taken else 'NOT known to the parser'))
