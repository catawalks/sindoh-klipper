# mpemu.py: shared by runfn.py and sends.py. The motion program loaded in an emulator on
# the PC, so that one of its own routines can be run. Every call out of the program
# (printf, ioctl, usleep and the like) returns 0 at once, so nothing of a printer is
# touched; with real_mem the three memory routines do their work, for a caller that needs
# the block a routine builds.
import struct
from elftools.elf.elffile import ELFFile
from elftools.elf.relocation import RelocationSection
from unicorn import Uc, UC_ARCH_ARM, UC_MODE_ARM, UcError, UC_HOOK_CODE
from unicorn.arm_const import (UC_ARM_REG_PC, UC_ARM_REG_SP, UC_ARM_REG_LR, UC_ARM_REG_FPEXC,
                               UC_ARM_REG_C1_C0_2, UC_ARM_REG_R0, UC_ARM_REG_R1, UC_ARM_REG_R2, UC_ARM_REG_R3)

ARGS = (UC_ARM_REG_R0, UC_ARM_REG_R1, UC_ARM_REG_R2, UC_ARM_REG_R3)


class Motion:
    def __init__(self, path, real_mem=False):
        with open(path, 'rb') as fh:
            f = ELFFile(fh)
            dyn = f.get_section_by_name('.dynsym')
            self.syms = {s.name: (s['st_value'], s['st_size']) for s in dyn.iter_symbols()
                         if s.name and s['st_shndx'] != 'SHN_UNDEF'}
            load = [(s['p_vaddr'], s.data(), s['p_vaddr'] + s['p_memsz']) for s in f.iter_segments() if s['p_type'] == 'PT_LOAD']
            size = (max(e for v, d, e in load) + 0xfffff) & ~0xfffff
            self.stub, stack = size + 0x100000, size + 0x400000
            self.sp = stack + 0xf0000
            uc = self.uc = Uc(UC_ARCH_ARM, UC_MODE_ARM)
            uc.mem_map(0, size)
            for v, d, e in load:
                uc.mem_write(v, d)
            uc.mem_map(self.stub, 0x1000)
            # mov r0,#0; bx lr; stop: b .; then one "bx lr" per memory routine
            uc.mem_write(self.stub, struct.pack('<6I', 0xe3a00000, 0xe12fff1e, 0xeafffffe, *[0xe12fff1e] * 3))
            uc.mem_map(stack, 0x100000)
            own = {'memset': self.stub + 12, 'memcpy': self.stub + 16, 'memmove': self.stub + 20} if real_mem else {}
            # symbols the program takes from libraries: their slots point at the "return 0" stub
            self.slots = 0
            for sec in f.iter_sections():
                if isinstance(sec, RelocationSection):
                    for r in sec.iter_relocations():
                        t = r['r_info_type']
                        if t in (21, 22, 2):           # GLOB_DAT, JUMP_SLOT, ABS32
                            sym = dyn.get_symbol(r['r_info_sym'])
                            v = sym['st_value'] if sym['st_shndx'] != 'SHN_UNDEF' else own.get(sym.name, self.stub)
                            if t == 2:
                                v = (v + self.word(r['r_offset'])) & 0xffffffff
                            uc.mem_write(r['r_offset'], struct.pack('<I', v))
                            self.slots += 1
        self.cleared = {}                              # buffer -> bytes this run cleared there
        if real_mem:
            uc.hook_add(UC_HOOK_CODE, self._memory, begin=self.stub + 12, end=self.stub + 23)
        uc.reg_write(UC_ARM_REG_C1_C0_2, uc.reg_read(UC_ARM_REG_C1_C0_2) | (0xf << 20))   # floating point on
        uc.reg_write(UC_ARM_REG_FPEXC, 0x40000000)

    def word(self, a):
        return struct.unpack('<I', bytes(self.uc.mem_read(a, 4)))[0]

    def reg(self, n):
        return self.uc.reg_read(ARGS[n])

    def _memory(self, u, addr, size, ud):
        d, s, n = self.reg(0), self.reg(1), self.reg(2)
        if addr == self.stub + 12:
            self.cleared[d] = n
        if n:
            u.mem_write(d, bytes([s & 0xff]) * n if addr == self.stub + 12 else bytes(u.mem_read(s, n)))

    def on_entry(self, name, fn, skip=True):
        """Call fn() whenever routine name is entered; with skip the routine itself does not
        run and returns 0."""
        a = self.syms[name][0] & ~1

        def hook(u, addr, size, ud):
            fn()
            if skip:
                u.reg_write(UC_ARM_REG_R0, 0)
                u.reg_write(UC_ARM_REG_PC, u.reg_read(UC_ARM_REG_LR))
        self.uc.hook_add(UC_HOOK_CODE, hook, begin=a, end=a)

    def call(self, func, args=(), count=50000000):
        """Run one routine (a name or an address) and say how it ended."""
        a = self.syms[func][0] & ~1 if func in self.syms else int(func, 0)
        uc = self.uc
        self.cleared.clear()
        for r, v in zip(ARGS, list(args[:4]) + [0] * 4):   # an argument not given is 0
            uc.reg_write(r, v & 0xffffffff)
        uc.reg_write(UC_ARM_REG_SP, self.sp)
        for i, v in enumerate(args[4:]):               # the fifth argument on goes on the stack
            uc.mem_write(self.sp + 4 * i, struct.pack('<I', v & 0xffffffff))
        uc.reg_write(UC_ARM_REG_LR, self.stub + 8)
        try:
            uc.emu_start(a, self.stub + 8, count=count)
        except UcError as e:
            return 'STOPPED: %s at %#x' % (e, uc.reg_read(UC_ARM_REG_PC))
        pc = uc.reg_read(UC_ARM_REG_PC)
        return 'returned' if pc == self.stub + 8 else 'still running at %#x' % pc


class Sends(Motion):
    """The motion program with its three senders caught: self.sent collects what each run
    sends, as (core, command number, {offset: word}) with the words that are not zero."""

    def __init__(self, path):
        Motion.__init__(self, path, real_mem=True)
        self.sent = []
        for name in ('upc_start', 'upc_start_new'):
            if name in self.syms:
                self.on_entry(name, lambda: self._take('FM', self.reg(0), self.reg(1), 700))
        if 'extruder_send_config' in self.syms:
            self.on_entry('extruder_send_config', lambda: self._take('IO', None, self.reg(0), 104))
        # Nobody answers here: a pin through a handle opened at start-up, a driver register over
        # the serial port. Without this a routine that touches one on its way ends there.
        for name in self.syms:
            if name.startswith(('gpio_', 'tmc2224_')) and self.syms[name][1]:
                self.on_entry(name, lambda: None)
        self.asserted = False
        if '_assert' in self.syms:
            self.on_entry('_assert', self._assertion, skip=False)

    def _assertion(self):
        self.asserted = True
        self.uc.emu_stop()

    def call(self, func, args=(), count=50000000):
        self.asserted = False
        end = Motion.call(self, func, args, count)
        return 'stopped by an assertion of its own' if self.asserted else end

    def _take(self, core, cmd, at, size):
        size = self.cleared.get(at, 0) and min(size, self.cleared[at])   # not cleared, or past its end: stack, not fields
        w = struct.unpack('<%dI' % (size // 4), bytes(self.uc.mem_read(at, size // 4 * 4))) if size else ()
        # the FM command number is written over the block's first word when it is sent
        self.sent.append((core, cmd if cmd is not None else self.word(at), {4 * i: v for i, v in enumerate(w) if v and i}))
