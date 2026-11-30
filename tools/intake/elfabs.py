# elfabs.py: shared by the readers. Sindoh's motion programs come in two code styles:
#   - position independent (88PA6270 models): a literal is an offset, made into an
#     address by "add rX, pc, rX" or looked up through the table of globals (GOT);
#   - absolute (88PA6170 models): a literal IS the address of a string or a global.
# The style is the whole program's: in a position independent one about every 20th
# instruction is an "add rX, pc, rY", in an absolute one next to none (count_pc_adds).
import struct


def count_pc_adds(code):
    n = 0
    for i in range(0, len(code) - 3, 4):
        w = struct.unpack_from('<I', code, i)[0]
        if (w & 0x0fef0ff0) == 0x008f0000:      # add(s) rd, pc, rm (any condition)
            n += 1
    return n


STYLE = {}


def is_absolute(code):
    """True when the program is in the absolute style (set by the first Resolver made)."""
    return STYLE.get('absolute', False)


class Resolver:
    """What an absolute literal points at: a string, a global (with offset), a function."""

    def __init__(self, elf):
        self.segs = [(s['p_vaddr'], s.data(), s['p_vaddr'] + s['p_memsz']) for s in elf.iter_segments()
                     if s['p_type'] == 'PT_LOAD']
        ro = elf.get_section_by_name('.rodata')
        self.ro = (ro['sh_addr'], ro['sh_addr'] + ro['sh_size'])
        tx = elf.get_section_by_name('.text')
        self.tx = (tx['sh_addr'], tx['sh_addr'] + tx['sh_size'])
        dyn = elf.get_section_by_name('.dynsym')
        objs = []
        self.funcs = {}
        for s in dyn.iter_symbols():
            if not s.name or s['st_shndx'] == 'SHN_UNDEF':
                continue
            if s['st_info']['type'] == 'STT_OBJECT':
                objs.append((s['st_value'], max(s['st_size'], 1), s.name))
            elif s['st_info']['type'] == 'STT_FUNC':
                self.funcs[s['st_value'] & ~1] = s.name
        self.objs = sorted(objs)
        td = tx.data()
        self.absolute = count_pc_adds(td) * 400 < len(td) // 4   # fewer than one in 400 instructions
        STYLE['absolute'] = self.absolute
        self.lo = min((va for va, d, e in self.segs), default=0)
        self.hi = max((e for va, d, e in self.segs), default=0)

    def rd(self, a, n):
        for va, d, e in self.segs:
            if va <= a < va + len(d):
                return d[a - va:a - va + n]
        return b''

    def string(self, a):
        if not self.ro[0] <= a < self.ro[1]:
            return None
        s = self.rd(a, 120).split(b'\0')[0]
        if s and all(c >= 9 for c in s):
            return s.decode('latin1')
        return None

    def glob(self, a):
        """(symbol, offset) of the data symbol that holds address a, else None."""
        import bisect
        i = bisect.bisect_right(self.objs, (a, 1 << 40, '')) - 1
        if i >= 0:
            va, size, name = self.objs[i]
            if va <= a < va + size:
                return name, a - va
        return None

    def describe(self, a):
        """Text for a literal in an absolute routine, or None when it is a plain number."""
        if not isinstance(a, int) or not self.lo <= a < self.hi:
            return None
        s = self.string(a)
        if s is not None:
            return '"%s"' % s.replace('\n', '\\n')
        g = self.glob(a)
        if g:
            return '&%s' % g[0] if not g[1] else '&%s+%#x' % g
        if a in self.funcs:
            return '&' + self.funcs[a]
        return None
