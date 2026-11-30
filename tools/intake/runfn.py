# runfn.py ENGINE.elf FUNC [--dump=SYMBOL@OFFSET,...] [--out=FILE] [--count=N]
# Run ONE routine of the motion program in an emulator on the PC and save the tables it
# fills. For routines that only compute (the builder of the ramp tables the motion
# program makes at start-up and then copies into the shared memory): the tables are not
# in the file, so no reader finds them. Every call out of the program (printf and the
# like) returns 0 at once; nothing of the printer is touched and no file is written
# but --out.
#   --dump=SYMBOL@OFFSET   after the run, save the bytes of SYMBOL for shared memory
#                          offset OFFSET (take the offsets from the layout the driver
#                          set-up copies, calls.py on it). The command probe loads the
#                          file with --pre=FILE.
import sys, struct, os
sys.path[:0] = [p for p in os.environ.get('SINDOH_PYLIBS', r'D:\DP200\backup\tools_ext\pylibs').split(os.pathsep) if p]
from elftools.elf.elffile import ELFFile
from elftools.elf.relocation import RelocationSection
from unicorn import Uc, UC_ARCH_ARM, UC_MODE_ARM, UcError
from unicorn.arm_const import (UC_ARM_REG_PC, UC_ARM_REG_SP, UC_ARM_REG_LR, UC_ARM_REG_FPEXC,
                               UC_ARM_REG_C1_C0_2)

args = [a for a in sys.argv[1:] if not a.startswith('-')]
opts = dict((a.split('=', 1) + [''])[:2] for a in sys.argv[1:] if a.startswith('-'))
if len(args) < 2:
    sys.exit(open(__file__).read().split('import')[0])
f = ELFFile(open(args[0], 'rb'))
dyn = f.get_section_by_name('.dynsym')
syms = {s.name: (s['st_value'], s['st_size']) for s in dyn.iter_symbols() if s.name and s['st_shndx'] != 'SHN_UNDEF'}
top = max(s['p_vaddr'] + s['p_memsz'] for s in f.iter_segments() if s['p_type'] == 'PT_LOAD')
SIZE = (top + 0xfffff) & ~0xfffff
STUB, STACK = SIZE + 0x100000, SIZE + 0x400000
uc = Uc(UC_ARCH_ARM, UC_MODE_ARM)
uc.mem_map(0, SIZE)
for s in f.iter_segments():
    if s['p_type'] == 'PT_LOAD':
        uc.mem_write(s['p_vaddr'], s.data())
uc.mem_map(STUB, 0x1000)
uc.mem_write(STUB, struct.pack('<II', 0xe3a00000, 0xe12fff1e) + struct.pack('<I', 0xeafffffe))  # mov r0,#0; bx lr; stop: b .
uc.mem_map(STACK, 0x100000)
# symbols the program takes from libraries: their slots point at the "return 0" stub
n = 0
for sec in f.iter_sections():
    if isinstance(sec, RelocationSection):
        for r in sec.iter_relocations():
            t = r['r_info_type']
            if t in (21, 22, 2):                       # GLOB_DAT, JUMP_SLOT, ABS32
                sym = dyn.get_symbol(r['r_info_sym'])
                v = sym['st_value'] if sym['st_shndx'] != 'SHN_UNDEF' else STUB
                if t == 2:
                    v = (v + struct.unpack('<I', bytes(uc.mem_read(r['r_offset'], 4)))[0]) & 0xffffffff
                uc.mem_write(r['r_offset'], struct.pack('<I', v))
                n += 1
uc.reg_write(UC_ARM_REG_C1_C0_2, uc.reg_read(UC_ARM_REG_C1_C0_2) | (0xf << 20))   # floating point on
uc.reg_write(UC_ARM_REG_FPEXC, 0x40000000)
uc.reg_write(UC_ARM_REG_SP, STACK + 0xf0000)
uc.reg_write(UC_ARM_REG_LR, STUB + 8)
a = syms[args[1]][0] & ~1 if args[1] in syms else int(args[1], 0)
try:
    uc.emu_start(a, STUB + 8, count=int(opts.get('--count', '50000000'), 0))
    end = 'returned' if uc.reg_read(UC_ARM_REG_PC) == STUB + 8 else 'still running at %#x' % uc.reg_read(UC_ARM_REG_PC)
except UcError as e:
    end = 'STOPPED: %s at %#x' % (e, uc.reg_read(UC_ARM_REG_PC))
print('%s @ %#x: %s (%d slots set)' % (args[1], a, end, n))
lines = []
for d in filter(None, opts.get('--dump', '').split(',')):
    name, off = d.split('@')
    va, size = syms[name]
    b = bytes(uc.mem_read(va, size))
    w = struct.unpack('<%dI' % (size // 4), b[:size // 4 * 4])
    print('%s: %d bytes for offset %s; %d words not zero; first %s' % (name, size, off, sum(1 for x in w if x), list(w[:6])))
    lines.append('%s %s  # %s after %s' % (off, b.hex(), name, args[1]))
if '--out' in opts:
    open(opts['--out'], 'w', encoding='utf-8', newline='\n').write('\n'.join(lines) + '\n')
    print('written:', opts['--out'])
