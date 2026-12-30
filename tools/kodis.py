"""Disassemble named functions of an ARM kernel module with relocation targets annotated.
usage: kodis.py module.ko func [func...] [--strings]
       kodis.py module.ko --strings       list the strings of the module's .rodata sections

--strings with functions also prints the text a relocation points at, on the line that
loads its address: a register dump routine then reads as name and offset together."""
import sys
if len(sys.argv) < 2 or '--help' in sys.argv or '-h' in sys.argv:
    print(__doc__)
    sys.exit(0 if len(sys.argv) > 1 else 1)
from elftools.elf.elffile import ELFFile
from elftools.elf.relocation import RelocationSection
from capstone import Cs, CS_ARCH_ARM, CS_MODE_ARM
STRINGS = '--strings' in sys.argv
args = [a for a in sys.argv[1:] if a != '--strings']
if len(args) < 2 and not STRINGS:
    sys.exit(__doc__)
e = ELFFile(open(args[0], 'rb'))
st = e.get_section_by_name('.symtab')
syms = list(st.iter_symbols())
md = Cs(CS_ARCH_ARM, CS_MODE_ARM)


def text_at(sec, off):
    """The C string at an offset of a section, quoted, or '' when there is none."""
    d = sec.data()
    end = d.find(b'\0', off)                         # byte 1 is printk's level mark
    s = d[off:end] if 0 <= off < end else b''
    if not s or any(not (32 <= c < 127 or c in (1, 9, 10, 13, 27)) for c in s):
        return ''
    if '.str' not in sec.name and len(s) < 3:        # .rodata holds tables too
        return ''
    return '"%s"' % s.decode('ascii').encode('unicode_escape').decode('ascii')


def target_text(r, where):
    """The string a relocation points at. The offset inside the section is in the patched
    word: a movw's immediate or a literal; a movt repeats its movw and gets nothing."""
    t = syms[r['r_info_sym']]
    if not isinstance(t['st_shndx'], int) or t['st_info']['type'] == 'STT_FUNC':
        return ''
    sec = e.get_section(t['st_shndx'])
    if not sec.name.startswith(('.rodata', '.data')):
        return ''
    w = int.from_bytes(where.data()[r['r_offset']:r['r_offset'] + 4], 'little')
    if r['r_info_type'] == 43:                       # R_ARM_MOVW_ABS_NC
        add = ((w >> 4) & 0xf000) | (w & 0xfff)
    elif r['r_info_type'] == 2:                      # R_ARM_ABS32
        add = w
    else:
        return ''
    return text_at(sec, t['st_value'] + add)


if len(args) < 2:
    for sec in e.iter_sections():
        if sec.name.startswith('.rodata') and sec['sh_size']:
            print(f'==== {sec.name} ({sec["sh_size"]} bytes)')
            d, off = sec.data(), 0
            while off < len(d):
                s = text_at(sec, off)
                if s:
                    print(f'{off:05x}: {s}')
                    off = d.find(b'\0', off) + 1
                else:
                    off += 1
missing = False
for want in args[1:]:
    s = next((x for x in syms if x.name == want), None)
    if s is None:
        print(f'not a function of this module, left out: {want}')
        missing = True
        continue
    sec = e.get_section(s['st_shndx'])
    rel, txt = {}, {}
    for rs in e.iter_sections():
        if isinstance(rs, RelocationSection) and rs['sh_info'] == s['st_shndx']:
            for r in rs.iter_relocations():
                t = syms[r['r_info_sym']]
                rel[r['r_offset']] = t.name or e.get_section(t['st_shndx']).name
                if STRINGS:
                    txt[r['r_offset']] = target_text(r, sec)
    data = sec.data()[s['st_value']:s['st_value'] + s['st_size']]
    print(f'==== {want} ({sec.name}+{s["st_value"]:#x}, {s["st_size"]} bytes)')
    for i in md.disasm(data, s['st_value']):
        w = int.from_bytes(data[i.address - s['st_value']:i.address - s['st_value'] + 4], 'little')
        note = rel.get(i.address, "")
        at = i.address
        if STRINGS and i.mnemonic == 'ldr' and '[pc, #' in i.op_str:    # the literal has the relocation
            at = i.address + 8 + int(i.op_str.split('#')[1].rstrip(']'), 0)
            note = rel.get(at, "")
        if txt.get(at):
            note += '  ' + txt[at]
        print(f'{i.address:05x}: {w:08x}  {i.mnemonic:7s} {i.op_str:30s} {note}')
sys.exit(1 if missing else 0)
