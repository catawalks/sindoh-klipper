"""Send commands to a stock 88PA6270 core program (FM or IO) in an emulator
and log what each one does to the hardware. PC only: nothing here touches a
printer.

The motion program hands the FM core a command as a 700-byte block written
to the shared DTCM (offset 0xac80 by default; the first word is the command
number) followed by an interrupt (upc_start_new: ioctl 0xc0047524 with the
offset, a write of 700 bytes, ioctl 0xc0087530). This tool does the same
under Unicorn: it runs the start-up to the idle loop, then for each command
writes the block and enters the interrupt vector, and prints the GPIO lines
switched, the stepper blocks written, the PWM writes and the registers the
code keeps reading (the sensors it waits for).

The IO core gets its commands the same way (extruder_send_config: a
104-byte block at 0xa8a0) and does its regular work, the heater control
among it, in a timer interrupt; --tick runs that interrupt after a command.

usage: x1_cmd_probe.py ENGINE.elf CMD[,OFF=VAL,...] [CMD...] [options]
       x1_cmd_probe.py ENGINE.elf --enable-table     FM cmd 36 with one mask bit at a time
       x1_cmd_probe.py ENGINE.elf --moves            the queued move (FM cmd 0), one motor bit at a
                                                     time, with the block the program's own
                                                     StepperRelativeMove<AXIS> routines build (run in
                                                     an emulator, intake/mpemu.py): one line per motor
                                                     bit and carriage field. An extruder move takes its
                                                     head from a global, so only head 1's line shows. A
                                                     bit no routine sends alone is run with every
                                                     sub-block filled
       x1_cmd_probe.py ENGINE.elf --axis-moves[=N]   one move of N pulses (800) per axis with the motion
                                                     program's own one-axis commands, read from its
                                                     StepperMove<AXIS>Accel routines with every field
                                                     they set (a carriage select too): axis to stepper
                                                     block, on any program
       x1_cmd_probe.py ENGINE.elf --heads CMD..      run each command once per head, after the enable
                                                     command with that head's motor mask: the mask the
                                                     program's own holding routines send for the load's
                                                     motors plus the head's extruder and feed motor.
                                                     Where the holding routine takes bits away again,
                                                     the command is also run with the mask as asked
                                                     for. --heads=MASK,.. gives the masks by hand.
                                                     The line "enable command" shows the lines the
                                                     mask pulls low, or that the core refused it.
                                                     Without a CMD it only prints the masks
       x1_cmd_probe.py ENGINE.elf --io --fans        IO cmd 5: each fan number at 100 %, then 0
       x1_cmd_probe.py ENGINE.elf --io --heaters     IO full-on and off commands per heater
       x1_cmd_probe.py ENGINE.elf --io --adc         which ADC result each heater's control reads
       x1_cmd_probe.py ENGINE.elf --survey[=N]       every command 0..N (default 64) with an empty block,
                                                     each from a clean state: what it switches (add --io)
       x1_cmd_probe.py ENGINE.elf --currents         FM cmd 59 (motor current offsets) one value at a
                                                     time, then cmd 2: which PWM channel takes it
       x1_cmd_probe.py ENGINE.elf --scan=0xREG CMD.. which bits of an input register a command reacts to
       x1_cmd_probe.py ENGINE.elf --status-map=CMD   which input bit sets which bit of the status the
                                                     program reports to the host (FM status command: 25)
  CMD and OFF and VAL are numbers (0x.. allowed); OFF is a byte offset in the
  block, VAL a 32-bit word. Example: 36,8=0x100   29   0,8=2,0x90=1,0x94=800
options:
  --soc=6170          the 88PA6170 (DP200 family): its console UART, command block (0x95c0),
                      checksum (0x91d0), preload layout and stepper block register offsets
                      (0x28 lower than the 88PA6270's). Its enable lines are bits of
                      the stepper blocks, so there is no --enable-table.
  --io                the IO core program (default: FM)
                      --heaters reads its full-on and full-off commands and the index field
                      from the routines named ...extruder...fullOn/fullOff and
                      ...build_plate...fullOn/fullOff, and says so
  --fan-cmd=C,N,P     for --fans: the fan command's number and the block offsets of the fan
                      number and the percent. Default: read from the motion program's fan
                      routine (a function with "fan" and "config" in its name that clears a
                      block, stores a constant in word 0 and sends it); the line "fan command:"
                      says what was read. Check it against ioblk.py if a table looks wrong
  --block=0xac80      DTCM offset of the command block. Default: read from the motion program
                      (the routine that sends the block: upc_start_new, or extruder_send_config
                      with --io)
  --tick=N            after each command run the timer interrupt N times
  --clock=HZ          stepper block clock for the pulses/s figure (default 198.01e6: the constant the
                      motion program divides by when it builds its ramp tables; see the docs)
  --adc-set=N=V,...   value ADC input N returns (overrides --adc-level for that input)
  --adc-level=V       value every ADC result register returns (default 0x3c0: a warm room in the tables seen so far)
  --sum=0xa728        DTCM offset of the preloaded tables' checksum
  --layout=FILE       preload layout: lines "OFFSET SYMBOL SIZE [SYMBOL_OFFSET]"
                      (default: layout A, as one known 6270 program builds it)
  --pre=FILE          tables to put into the preload before the start-up, inside the checksum:
                      the ramp tables the motion program computes itself (same line format
                      as --mem; tools/intake/runfn.py writes the file), and the blocks the driver
                      set-up copies from globals (machine_Constraints, the filtering block:
                      paramblk.py --global ... --word ...). Several files: FILE,FILE
  --mem=FILE          parameter blocks to put into the shared memory after the start-up, as the
                      motion program does before the first filament command (lines: OFFSET
                      HEXBYTES; tools/intake/paramblk.py writes the file)
  --poke=OFF=VAL,...  32-bit words to put into the shared memory after --mem (the loaded
                      material's row number, for one)
  --count=N           instruction limit per command (default 3000000)
  --sense=A=V,...     value a register read returns (default: what was written, else 0)
  --after=A=N=V,...   register A returns V from its N-th read in a command on (a sensor that
                      trips while the command runs: a filament sensor on a GPIO level register)
  --toggle=A=M=N,...  the bits M of register A flip every N reads, on top of --sense and
                      --after: an encoder line that pulses while the filament moves
  --countup=A=N,...   the word at address A (shared memory is at 0x04000000) goes up by one
                      every N reads: a counter another core keeps (the filament encoder);
                      a negative N counts down (the encoder while the filament is pulled back);
                      N:MAX stops after MAX counts (the filament has left the encoder)
  --memreads          with --seq: the shared-memory words (offsets) a command reads most: where
                      it looks for a counter another core keeps
  --watch=OFF:LEN,... report every read of these shared-memory ranges, in the start-up and in
                      each command: offset and number of reads (does this program use a block
                      the motion program puts there: machine_Constraints, the filtering block)
  --peek=A,...        print the words at these addresses after the start-up and each command
  --seq               list what a command does in order: console lines, moves (one line per
                      run of equal starts), lines switched, PWM writes
  --inputs=0xREG,...  input registers for --status-map (default: the UPC input register
                      0x080016e8 and the level registers of GPIO banks 0 to 7)
  --scan=0xREG        for each command: run it with REG reading 0, all ones, each single
                      bit set and each single bit clear, from a clean state every time,
                      and print the bits whose value changes what the command does
  --busy              stepper blocks never report "done" (shows where a command waits)
  --reads             list every register a command reads, not only the ones it polls
  -q                  for each command print only the console text and each line once
                      (the IO program repeats its control writes on every pass)
  -v                  print every register write

A core program normally idles in an endless "branch to itself" and does all its work in
interrupts. One that works from its main loop instead (it queues a command in the interrupt
and runs it from the loop) is noticed by itself: the line "main loop:" names the loop's head,
and the loop is run after each command until it has nothing more to do. "start-up not
finished" means the program was in a wait it leaves later: it may refuse commands (find what it
waits for in its console text, and give the value with --sense, --adc-set or --pre).
"""
import sys, os, re, struct, io, collections
if '--help' in sys.argv or '-h' in sys.argv:
    print(__doc__)                       # before the modules: the help needs none of them
    sys.exit(0)
if len(sys.argv) < 2:
    sys.exit(__doc__)
from unicorn import Uc, UC_ARCH_ARM, UC_MODE_ARM, UcError, UC_HOOK_MEM_UNMAPPED, UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_PC, UC_ARM_REG_SP, UC_ARM_REG_LR, UC_ARM_REG_CPSR, UC_ARM_REG_SPSR
from elftools.elf.elffile import ELFFile

args = [a for a in sys.argv[1:] if not a.startswith('-')]
opts = dict((a.split('=', 1) + [''])[:2] for a in sys.argv[1:] if a.startswith('-'))
if not args:
    sys.exit(__doc__)
IO = '--io' in opts
OLD = opts.get('--soc') == '6170'
# stepper block register offsets: period, edges<<16|mode, divider, start, done, control
SR = dict(per=0x58, cmd=0x5c, div=0x50, start=0x60, done=0x88, ctl=0x44, busy=0x64, pos=0x78) if OLD else \
    dict(per=0x80, cmd=0x84, div=0x78, start=0x88, done=0xb0, ctl=0x6c, busy=0x8c, pos=0xa0)
UART = 0xf8060000 if OLD else 0xd4030000
# per core: block offset and size; the two local registers ANDed for "host command
# pending" and the bit; the same for the timer interrupt (IO only)
if IO:
    CORE = dict(block=0xa8a0, size=104, irq=(0x080018c0, 0x08001880, 0x20),
                fiq=(0x080018d0, 0x080018b0, 0x1000000), prog='io_ucode_data')
else:
    CORE = dict(block=0x95c0 if OLD else 0xac80, size=700, irq=(0x08001840, 0x08001800, 0x200),
                fiq=None, prog='fm_ucode_data')
BLOCK = None                             # set below, once the program is loaded
TICK = int(opts.get('--tick', '0'), 0)
CLOCK = float(opts.get('--clock', '198.01e6'))
ADC0 = int(opts.get('--adc-level', '0x3c0'), 0)
SUM = int(opts.get('--sum', '0x91d0' if opts.get('--soc') == '6170' else '0xa728'), 0)
COUNT = int(opts.get('--count', '3000000'), 0)
tog = {}                                 # register -> (mask, reads per half period)
for kv in filter(None, opts.get('--toggle', '').split(',')):
    k, m, n = kv.split('=')
    tog[int(k, 0)] = (int(m, 0), int(n, 0))
FANCMD = [int(x, 0) for x in opts['--fan-cmd'].split(',')] if '--fan-cmd' in opts else None   # None: read below
sense = {}
after = {}                               # register -> (read number, value from that read on)
for kv in filter(None, opts.get('--after', '').split(',')):
    k, n, v = kv.split('=')
    after[int(k, 0)] = (int(n, 0), int(v, 0))
for kv in filter(None, opts.get('--sense', '').split(',')):
    k, v = kv.split('=')
    sense[int(k, 0)] = int(v, 0)

# Layout A: the preload in the order one known 6270 program copies it (offset, symbol, size, offset in symbol)
LAYOUT = [(0x0000, 'adc_temp_mC_lookup_table', 7752, 0), (0x1e48, 'adc_bed_mC_lookup_table', 6668, 0),
          (0x3854, 'pwm_power_mW_lookup_table', 8008, 0), (0x579c, 'XYAccelPWM_M', 2588, 0),
          (0x61b8, 'EAccelPWM_M', 5464, 0), (0x7710, 'CAccelPWM_M', 5464, 0),
          (0x8c68, 'ZAccelPWM_M', 6680, 0), (0xa680, 'defaultAccelTbl_InMainCode', 168, 0),
          (0xa908, 'machine_Constraints', 144, 0), (0xabbc, 'sindoh_Constraints', 96, 0x98c)]
if opts.get('--soc') == '6170':            # the DP200's, as tools/fmseq.py builds it
    LAYOUT = [(0, 'adc_temp_mC_lookup_table', 0x1e48, 0), (0x1e48, 'adc_bed_mC_lookup_table', 0x1a0c, 0),
              (0x3854, 'pwm_power_mW_lookup_table', 0x1f48, 0), (0x579c, 'XYAccelPWM_M', 0xa1c, 0),
              (0x61b8, 'EAccelPWM_M', 0x1558, 0), (0x7710, 'ZAccelPWM_M', 0x1a18, 0),
              (0x9128, 'defaultAccelTbl_InMainCode', 0xa8, 0), (0x93a8, 'machine_Constraints', 0x48, 0)]
if '--layout' in opts:
    LAYOUT = []
    for line in open(opts['--layout']):
        f = line.split('#')[0].split()
        if f:
            LAYOUT.append((int(f[0], 0), f[1], int(f[2], 0), int(f[3], 0) if len(f) > 3 else 0))

elf = ELFFile(open(args[0], 'rb'))
syms = {s.name: (s['st_value'], s['st_size']) for s in elf.get_section_by_name('.dynsym').iter_symbols()}
segs = [(s['p_vaddr'], s.data()) for s in elf.iter_segments() if s['p_type'] == 'PT_LOAD']


def rdm(a, n):
    for va, d in segs:
        if va <= a < va + len(d):
            return d[a - va:a - va + n].ljust(n, b'\0')
    return bytes(n)                      # .bss: zero until the program fills it


def sym(prefix):
    name = [n for n in syms if n.startswith(prefix) and not n.endswith('_length')][0]
    return rdm(*syms[name])




def block_place(func):
    """The shared-memory offset a routine of the motion program writes its block to: the
    r2 of its "set offset" ioctl 0xc0047524 (built with movw/movt or loaded as a literal)."""
    if func not in syms:
        return None
    a0, size = syms[func][0] & ~1, syms[func][1]
    code = rdm(a0, size)
    found = []
    for i in range(0, len(code) - 7, 4):
        w, w2 = struct.unpack_from('<II', code, i)
        hit = (w, w2) == (0xe3071524, 0xe34c1004)
        if not hit and (w & 0xff7ff000) == 0xe51f1000:      # ldr r1, [pc, #n] with the number as literal
            la = i + 8 + ((w & 0xfff) if w & 0x800000 else -(w & 0xfff))
            hit = 0 <= la <= len(code) - 4 and struct.unpack_from('<I', code, la)[0] == 0xc0047524
        if hit:
            off = size = None
            calls = 0
            for j in range(i - 16, min(i + 64, len(code) - 3), 4):
                if j < 0 or j == i:
                    continue
                v = struct.unpack_from('<I', code, j)[0]
                if j > i and (v & 0x0f000000) == 0x0b000000:
                    calls += 1
                    if calls == 2:
                        break
                imm = None
                if (v & 0xfff0f000) == 0xe3002000:           # movw r2, #imm16
                    imm = ((v >> 4) & 0xf000) | (v & 0xfff)
                elif (v & 0xfff0f000) == 0xe3402000:         # movt r2, #imm16 (an offset above 64 KB)
                    hi = ((v >> 4) & 0xf000) | (v & 0xfff)
                    if calls == 0 and off is not None:
                        off = (hi << 16) | (off & 0xffff)
                    elif calls > 0 and size is not None:
                        size = (hi << 16) | (size & 0xffff)
                    continue
                elif (v & 0xfffff000) == 0xe3a02000:         # mov r2, #imm (rotated 8 bits)
                    r = ((v >> 8) & 0xf) * 2
                    imm = ((v & 0xff) >> r | (v & 0xff) << (32 - r)) & 0xffffffff
                if imm is not None:
                    if calls == 0:
                        off = imm
                    elif size is None:
                        size = imm
            if off is not None:
                found.append((off, size))
    for off, size in found:                                  # the write of this core's block size
        if size == CORE['size']:
            return off, size
    for off, size in found:
        if size and abs(size - CORE['size']) <= 16:          # a program with a slightly larger block
            return off, size
    return (found[0][0], CORE['size']) if found else None


def io_routine(name):
    """What one routine of the motion program puts into the IO block it sends: the constant in
    word 0 (the command) and the block offsets it stores locals to (its arguments), or None.
    The block is the first stack buffer the routine clears with memset."""
    from capstone import Cs, CS_ARCH_ARM, CS_MODE_ARM
    md = Cs(CS_ARCH_ARM, CS_MODE_ARM)
    send = syms.get('extruder_send_config', (0, 0))[0] & ~1
    plt = elf.get_section_by_name('.plt')
    a0, size = syms[name][0] & ~1, syms[name][1]
    code = rdm(a0, size)
    base = pend = None
    con, cmd, loc, sent = {}, None, [], False
    for o in range(0, len(code) - 3, 4):
        i = next(md.disasm(code[o:o + 4], a0 + o), None)
        if i is None:
            continue
        m, ops = i.mnemonic, [x.strip() for x in i.op_str.split(',')]
        if m == 'sub' and len(ops) == 3 and ops[1] == 'fp' and ops[2].startswith('#'):
            pend = int(ops[2][1:], 0)
        elif m == 'bl':
            t = int(ops[0].lstrip('#'), 0)
            if t == send:
                sent = True
            elif base is None and pend and plt is not None and plt['sh_addr'] <= t < plt['sh_addr'] + plt['sh_size']:
                base = pend                                  # the first cleared stack buffer: the block
            con.clear()
        elif m in ('mov', 'movw') and len(ops) == 2 and ops[1].startswith('#'):
            con[ops[0]] = int(ops[1][1:], 0)
        elif m == 'ldr' and len(ops) == 3 and ops[1] == '[fp':
            con[ops[0]] = 'local'
        elif m == 'str' and len(ops) == 3 and ops[1] == '[fp' and base:
            d = base + int(ops[2].rstrip(']').lstrip('#'), 0)
            if 0 <= d < 104:
                v = con.get(ops[0])
                if d == 0 and isinstance(v, int):
                    cmd = v
                elif v == 'local' and d not in loc:
                    loc.append(d)
        elif m in ('add', 'sub') and len(ops) == 3 and con.get(ops[1]) == 'local' and ops[2].startswith('#'):
            con[ops[0]] = 'local'                            # the routine's number less one, sent on
        elif ops and ops[0] in con and m not in ('cmp', 'str', 'push'):
            con.pop(ops[0], None)
    return (cmd, sorted(loc)) if sent and cmd is not None else None


def io_named(*words):
    """The first routine whose name holds every word (case ignored) and that sends an IO block."""
    for name in sorted(n for n in syms if syms[n][1] and all(w in n.lower() for w in words)):
        r = io_routine(name)
        if r:
            return name, r
    return None


def fan_fields():
    """The fan command: word 0 and the two offsets the fan routine stores its arguments to
    (the fan number, then the percent). Returns (function, [cmd, N, P]) or None."""
    r = io_named('fan', 'config')
    return (r[0], [r[1][0]] + r[1][1][:2]) if r and len(r[1][1]) >= 2 else None


_found = block_place('extruder_send_config' if IO else 'upc_start_new')
BLOCK = int(opts['--block'], 0) if '--block' in opts else (_found[0] if _found else CORE['block'])
if _found and '--block' not in opts:
    CORE['size'] = _found[1]
if FANCMD is None:
    _fan = fan_fields() if '--fans' in opts else None
    FANCMD = _fan[1] if _fan else [5, 0x1c, 0x20]
    if '--fans' in opts:
        print('fan command: %d, fan number at +%#x, percent at +%#x (%s)'
              % (FANCMD[0], FANCMD[1], FANCMD[2], 'read from %s' % _fan[0] if _fan else 'the default: no fan routine found'))
fm = sym(CORE['prog'])
tb = bytearray(0x40000)                  # the whole shared memory (the 7X's preload is 0x16820 bytes)
for off, name, size, soff in LAYOUT:
    tb[off:off + size] = rdm(syms[name][0] + soff, size)
if '--pre' in opts:                      # tables the motion program computes at start-up (not in the file)
    for line in (l for fn in opts['--pre'].split(',') for l in open(fn, encoding='utf-8')):   # FILE[,FILE...]
        f = line.split('#')[0].split()
        if len(f) == 2:
            b = bytes.fromhex(f[1])
            tb[int(f[0], 0):int(f[0], 0) + len(b)] = b
cs = sum(tb[:SUM]) & 0xffffffff
struct.pack_into('<II', tb, SUM, cs, (~cs) & 0xffffffff)

uc = Uc(UC_ARCH_ARM, UC_MODE_ARM)
uc.mem_map(0, 0x10000)
uc.mem_write(0, fm)
uc.mem_map(0x04000000, 0x40000)
uc.mem_write(0x04000000, bytes(tb))
mem = {}
PEND = {}
adc = {}
for _kv in filter(None, opts.get('--adc-set', '').split(',')):
    adc[int(_kv.split('=')[0], 0)] = int(_kv.split('=')[1], 0)
SEL = [0]                                # low byte of the last ADC instruction written: the input
log = []
pos = collections.Counter()              # stepper block -> edges started (read back at the position register)
ulog = []                                # console bytes with their place in the log (for --seq)
reads = collections.Counter()
uart = []
STEP0, STEPN = 0xf8150000, 6


def rd(base):
    def f(u, off, size, ud):
        a = base + off
        reads[a] += 1
        if a in tog:                     # --toggle: a pick-up that pulses while the motor turns
            m, n = tog[a]
            v = after[a][1] if a in after and reads[a] >= after[a][0] else sense.get(a, 0)
            return v ^ (m if (reads[a] // n) & 1 else 0)
        if a in after and reads[a] >= after[a][0]:
            return after[a][1]
        if a in sense:
            return sense[a]
        if a == UART + 0x14:
            return 0x60                  # console UART: transmitter empty
        if a in PEND:
            return PEND[a]               # interrupt pending and enabled
        if 0xf930a180 <= a < 0xf930a1a8:
            return adc.get(SEL[0], ADC0)  # ADC result for the input selected last: --adc-level unless set
        if STEP0 <= a < STEP0 + STEPN * 0x1000 and (a & 0xfff) == SR['done'] and '--busy' not in opts:
            return 0x100                 # stepper block: move done (so a command runs to its end)
        if STEP0 <= a < STEP0 + STEPN * 0x1000 and (a & 0xfff) == SR['busy'] and '--busy' not in opts:
            return 0                     # stepper block: not busy (bit 8; the program writes the bit to clear it)
        if STEP0 <= a < STEP0 + STEPN * 0x1000 and (a & 0xfff) == SR['pos']:
            return pos[(a - STEP0) >> 12] & 0xffffffff   # edges sent so far (the program measures moves with it)
        if a in after and reads[a] >= after[a][0]:
            return after[a][1]           # --after: an input that changes while the command runs
        return mem.get(a, 0)
    return f


def wr(base):
    def f(u, off, size, val, ud):
        a = base + off
        if a == UART:
            uart.append(val & 0xff)
            ulog.append((len(log), val & 0xff))
            return
        mem[a] = val
        if STEP0 <= a < STEP0 + STEPN * 0x1000 and (a & 0xfff) == SR['start'] and val == 1:
            pos[(a - STEP0) >> 12] += mem.get((a & ~0xfff) + SR['cmd'], 0) >> 16
        if 0xf930a200 <= a < 0xf930a228:
            SEL[0] = val & 0xff
        log.append((u.reg_read(UC_ARM_REG_PC), a, val))
    return f


for b, s in [(0x08000000, 0x10000), (0xf9300000, 0x10000), (0xf8000000, 0x200000),
             (0xd4000000, 0x100000), (0xd0600000, 0x100000)]:
    uc.mmio_map(b, s, rd(b), None, wr(b), None)


def on_unmapped(u, access, addr, size, value, ud):
    base = addr & ~0xfff
    try:
        u.mmio_map(base, 0x1000, rd(base), None, wr(base), None)
    except UcError:
        return False
    return True


uc.hook_add(UC_HOOK_MEM_UNMAPPED, on_unmapped)
watched = collections.Counter()
for _r in filter(None, opts.get('--watch', '').split(',')):
    from unicorn import UC_HOOK_MEM_READ as _HW
    _o, _l = (int(x, 0) for x in _r.split(':'))
    uc.hook_add(_HW, lambda u, ac, addr, size, value, ud: watched.update([addr & ~3]),
                begin=0x04000000 + _o, end=0x04000000 + _o + _l - 1)
try:
    uc.emu_start(0, 0xffffffff, count=6000000)
except UcError as e:
    print('start-up stopped:', e)
idle = uc.reg_read(UC_ARM_REG_PC)
print('start-up (%s): idle at %#x, console %r'
      % ('IO' if IO else 'FM', idle, bytes(uart).decode('ascii', 'replace')[-60:]))


def loop_head(pc, steps=3000):
    """The first instruction of the main loop the program is in: followed one instruction at a
    time, the lowest address it jumps back to while no function of the loop is open."""
    trace = []
    for _ in range(steps):
        uc.emu_start(pc, 0xffffffff, count=1)
        pc = uc.reg_read(UC_ARM_REG_PC)
        trace.append((pc, uc.reg_read(UC_ARM_REG_SP)))
    top = max(sp for a, sp in trace)
    back = [b[0] for a, b in zip(trace, trace[1:]) if b[1] == top and b[0] <= a[0]]
    seen = collections.Counter(a for a, sp in trace)
    back = [a for a in back if seen[a] > 2]
    return min(back) if back else None


def left_later(head, count=60000000, steps=3000):
    """True when the program is out of the loop at head some time later: a wait inside the start-up,
    not its main loop. (One program seen leaves such a wait after 20 to 60 million instructions.)
    Everything is put back as it was."""
    keep = (uc.context_save(), bytes(uc.mem_read(0, 0x10000)), bytes(uc.mem_read(0x04000000, 0x40000)),
            dict(mem), dict(pos), collections.Counter(reads), SEL[0], len(log), len(ulog), len(uart))
    try:
        uc.emu_start(uc.reg_read(UC_ARM_REG_PC), 0xffffffff, count=count)
        gone = True
        for _ in range(steps):           # one at a time: a stop address is missed in code run before
            uc.emu_start(uc.reg_read(UC_ARM_REG_PC), 0xffffffff, count=1)
            if uc.reg_read(UC_ARM_REG_PC) == head:
                gone = False
                break
    except UcError:
        gone = True
    uc.context_restore(keep[0])
    uc.mem_write(0, keep[1])
    uc.mem_write(0x04000000, keep[2])
    for d, old in ((mem, keep[3]), (pos, keep[4]), (reads, keep[5])):
        d.clear()
        d.update(old)
    SEL[0] = keep[6]
    del log[keep[7]:], ulog[keep[8]:], uart[keep[9]:]
    return gone


PASS = [0]                               # times to go past the loop's head before stopping there


def at_head(u, addr, size, ud):
    if PASS[0]:
        PASS[0] -= 1
    else:
        u.emu_stop()


def run_to_idle(pc, count, past=0):
    """Run from pc until the program is back in its idle loop (at the head of its main loop)."""
    PASS[0] = past
    uc.emu_start(pc, 0xffffffff if LOOP else idle, count=count)


LOOP = False                             # the program runs commands from its main loop
if struct.unpack('<I', bytes(uc.mem_read(idle, 4)))[0] != 0xeafffffe:   # not "b ."
    _head = loop_head(idle)
    if _head is not None and left_later(_head):
        print('start-up not finished: it is in a wait at %#x that it leaves later (a sensor it checks reads wrong here?); '
              'commands may be refused' % _head)
        uc.ctl_flush_tb()                # or the stop address is missed: this code has run before
    elif _head is not None:
        idle, LOOP = _head, True
        # Stopped by a hook: a stop address given to emu_start is missed in the middle of code
        # that was translated in an earlier run.
        uc.hook_add(UC_HOOK_CODE, at_head, begin=idle, end=idle)
        uc.ctl_flush_tb()
        run_to_idle(uc.reg_read(UC_ARM_REG_PC), 1000000)
        print('main loop: head at %#x, run after each command' % idle)
if '--mem' in opts:
    for line in (l for fn in opts['--mem'].split(',') for l in open(fn, encoding='utf-8')):
        f = line.split('#')[0].split()
        if len(f) == 2:
            uc.mem_write(0x04000000 + int(f[0], 0), bytes.fromhex(f[1]))
for kv in filter(None, opts.get('--poke', '').split(',')):
    uc.mem_write(0x04000000 + int(kv.split('=')[0], 0), struct.pack('<I', int(kv.split('=')[1], 0) & 0xffffffff))
gpio_dir = {}
cup = {}
for kv in filter(None, opts.get('--countup', '').split(',')):
    _n = kv.split('=')[1].split(':')     # N or N:MAX (stop after MAX counts: the filament has left)
    cup[int(kv.split('=')[0], 0)] = [int(_n[0], 0), 0, int(_n[1], 0) if len(_n) > 1 else -1]


def on_count(u, access, addr, size, value, ud):
    c = cup.get(addr & ~3)
    if c:
        c[1] += 1
        if c[1] % abs(c[0]) == 0 and c[2] != 0:   # a negative N counts down (an encoder running backward)
            c[2] -= 1 if c[2] > 0 else 0
            u.mem_write(addr & ~3, struct.pack('<I', (struct.unpack('<I', bytes(u.mem_read(addr & ~3, 4)))[0]
                                                       + (1 if c[0] > 0 else -1)) & 0xffffffff))


if cup:
    from unicorn import UC_HOOK_MEM_READ
    for _a in cup:
        uc.hook_add(UC_HOOK_MEM_READ, on_count, begin=_a, end=_a + 3)


memreads = collections.Counter()
if '--memreads' in opts:                 # which shared-memory words a command keeps reading
    from unicorn import UC_HOOK_MEM_READ as _HR
    uc.hook_add(_HR, lambda u, ac, addr, size, value, ud: memreads.update([addr & ~3]),
                begin=0x04000000, end=0x0400ffff)


def peek():
    if '--watch' in opts:
        print('   watched reads: ' + (', '.join('%#x x%d' % (a - 0x04000000, n) for a, n in sorted(watched.items()))
                                      or 'none'))
        watched.clear()
    if memreads:
        top = [(a, n) for a, n in memreads.most_common(14) if n > 2]
        print('   shared memory reads: ' + ', '.join('%#x x%d' % (a - 0x04000000, n) for a, n in top))
        memreads.clear()
    for a in filter(None, opts.get('--peek', '').split(',')):
        a = int(a, 0)
        print('   peek %#010x = %#x' % (a, struct.unpack('<I', bytes(uc.mem_read(a, 4)))[0]))


peek()


def gpio_event(a, v):
    """GPIO block at 0xd4019000: a bank per 0x100; +8 set, +0xc clear, +0x1c output, +0x20 input."""
    if not 0xd4019000 <= a < 0xd4019800:
        return None
    bank, r = (a - 0xd4019000) >> 8, a & 0xff
    what = {0x08: 'high', 0x0c: 'low', 0x1c: 'output', 0x20: 'input'}.get(r)
    if what is None:
        return 'gpio bank %d reg +%#x = %#x' % (bank, r, v)
    return ['gpio%d %s' % (bank * 32 + i, what) for i in range(32) if v >> i & 1]


for pc, a, v in log:                     # remember start-up directions
    pass
log.clear()


def enter(vector, mode, pend):
    """Take an interrupt from the idle loop: vector 0x18 (mode 0x12) or 0x1c (0x11)."""
    PEND.clear()
    PEND.update({pend[0]: pend[2], pend[1]: pend[2]})
    was = uc.reg_read(UC_ARM_REG_CPSR)
    uc.reg_write(UC_ARM_REG_CPSR, (was & ~0x1f) | 0xc0 | mode)
    uc.reg_write(UC_ARM_REG_SPSR, was)   # or the return stays in this mode and a main loop goes on with the wrong stack
    if not 0x04000000 < uc.reg_read(UC_ARM_REG_SP) <= 0x04040000:
        uc.reg_write(UC_ARM_REG_SP, 0x0403c000 - 0x100)   # the program set no stack for this mode
    uc.reg_write(UC_ARM_REG_LR, idle + 4)
    try:
        run_to_idle(vector, COUNT)
    except UcError as e:
        return ' STOPPED: %s at %#x' % (e, uc.reg_read(UC_ARM_REG_PC))
    if uc.reg_read(UC_ARM_REG_PC) != idle:
        return ' (still running after %d instructions, pc %#x)' % (COUNT, uc.reg_read(UC_ARM_REG_PC))
    return ''


def loop_passes(limit=20):
    """Run the main loop until a pass leaves the hardware alone (at least twice: one pass may
    only take the command from the queue). Returns the text for a pass that does not end."""
    for n in range(limit):
        before = len(log)
        try:
            run_to_idle(idle, COUNT, past=1)
        except UcError as e:
            return ' STOPPED: %s at %#x' % (e, uc.reg_read(UC_ARM_REG_PC))
        if uc.reg_read(UC_ARM_REG_PC) != idle:
            return ' (still running after %d instructions, pc %#x)' % (COUNT, uc.reg_read(UC_ARM_REG_PC))
        if n and not any(not 0x08000000 <= a < 0x08010000 for pc, a, v in log[before:]):
            break
    return ''


def run(cmd, fields, ticks=None):
    stopped = ''
    log.clear()
    ulog.clear()
    reads.clear()
    uart.clear()
    if cmd is not None:
        blk = bytearray(CORE['size'])
        struct.pack_into('<I', blk, 0, cmd)
        for off, val in fields.items():
            struct.pack_into('<I', blk, off, val & 0xffffffff)
        uc.mem_write(0x04000000 + BLOCK, bytes(blk))
        stopped = enter(0x18, 0x12, CORE['irq'])
        if LOOP and not stopped:
            stopped = loop_passes()
    for i in range(TICK if ticks is None else ticks):
        if stopped or not CORE['fiq']:
            break
        stopped = enter(0x1c, 0x11, CORE['fiq'])
        if not stopped and IO:           # the IO program's second interrupt source (bit 0): its control pass
            stopped = enter(0x18, 0x12, (CORE['irq'][0], CORE['irq'][1], 1))
    out = []
    eng = collections.OrderedDict()
    for pc, a, v in log:
        g = gpio_event(a, v)
        if g is not None:
            out.extend(g if isinstance(g, list) else [g])
        elif STEP0 <= a < STEP0 + STEPN * 0x1000:
            eng.setdefault((a - STEP0) >> 12, []).append((a & 0xfff, v))
        elif 0xf9304000 <= a < 0xf9306100:           # channels 0 to 31
            n = ((a & ~0xff) - 0xf9304100) >> 8
            out.append(('pwm %d reg +%#x = %#x' % (n, a & 0xff, v)) if n >= 0
                       else 'pwm control +%#x = %#x' % (a & 0xff, v))
        elif not 0x08000000 <= a < 0x08010000 or '-v' in opts:
            out.append('write %#010x = %#x' % (a, v))
    for n, ws in eng.items():
        d = collections.OrderedDict()
        segs = []                        # (period, edges, mode, divider) at each start
        for r, v in ws:
            d[r] = v
            if r == SR['start'] and v == 1:  # start: period, edges<<16|mode, divider (offsets in SR)
                c = d.get(SR['cmd'], 0)
                segs.append((d.get(SR['per'], 0), c >> 16, c & 0xffff, d.get(SR['div'], 0)))
        if segs:
            # each start is one stretch at a constant rate: rate = clock / (2 * period * divider),
            # lasting pulses / rate. A ramp is a run of stretches with changing rates.
            st = [(CLOCK / (2.0 * p * max(dv, 1)), e / 2.0) for p, e, m, dv in segs if p]
            if not st:
                st = [(0.0, sum(e for p, e, m, dv in segs) / 2.0)]   # started with no period set
            rates = [r for r, n in st]
            pulses = sum(n for r, n in st)
            line = ('stepper block %d moves: %d starts, %d pulses in all, direction bit %d, pulses/s %.0f at '
                    'the start, %.0f fastest, %.0f at the end (clock %g MHz)'
                    % (n, len(st), pulses, (d.get(SR['ctl'], 0) >> 4) & 1, rates[0], max(rates), rates[-1], CLOCK / 1e6))
            if len(st) > 2 and max(rates) > rates[0]:
                top = rates.index(max(rates))
                last = len(rates) - 1 - rates[::-1].index(max(rates))
                t_up = sum(n / r for r, n in st[:top] if r)
                t_dn = sum(n / r for r, n in st[last + 1:] if r)
                n_up = sum(n for r, n in st[:top])
                n_dn = sum(n for r, n in st[last + 1:])
                line += ('; ramp up %.0f pulses in %.3f s = %.0f pulses/s2'
                         % (n_up, t_up, (max(rates) - rates[0]) / t_up if t_up else 0))
                if t_dn:
                    line += ('; ramp down %.0f pulses in %.3f s = %.0f pulses/s2'
                             % (n_dn, t_dn, (max(rates) - rates[-1]) / t_dn))
            out.append(line)
        out.append('stepper block %d: %d writes; last values %s'
                   % (n, len(ws), ' '.join('+%#x=%#x' % kv for kv in d.items())))
    polled = [(a, n) for a, n in reads.most_common(40 if '--reads' in opts else 6)
              if (n > 2 or '--reads' in opts) and a not in PEND and a != UART + 0x14]
    return out, polled, stopped, bytes(uart).decode('ascii', 'replace')


def seq():
    """The last command's log in order: console lines, moves, GPIO and PWM writes. A move
    is a run of starts on one stepper block with the rate going one way (up, level or
    down): one line with the pulses and the first and last rate."""
    out, d, text, ui = [], {}, bytearray(), 0
    runs = collections.OrderedDict()     # block -> [mode, direction, trend, starts, pulses, first rate, last rate]

    def flush(n=None):
        for k in ([n] if n is not None else list(runs)):
            r = runs.pop(k, None)
            if r:
                rate = ('%.0f pulses/s' % r[5]) if abs(r[5] - r[6]) < 0.5 else '%.0f -> %.0f pulses/s' % (r[5], r[6])
                out.append('block %d: %d pulses%s, %s, direction bit %d, mode %#x'
                           % (k, r[4], ' in %d starts' % r[3] if r[3] > 1 else '', rate, r[1], r[0]))

    def console(upto):
        nonlocal ui
        while ui < len(ulog) and ulog[ui][0] <= upto:
            c = ulog[ui][1]
            ui += 1
            if c == 10:
                flush()
                out.append('console: ' + text.decode('ascii', 'replace').strip())
                text.clear()
            else:
                text.append(c)
    for i, (pc, a, v) in enumerate(log):
        console(i)
        g = gpio_event(a, v)
        if g is not None:
            flush()
            out.extend(g if isinstance(g, list) else [g])
        elif STEP0 <= a < STEP0 + STEPN * 0x1000:
            n, r = (a - STEP0) >> 12, a & 0xfff
            d[(n, r)] = v
            if r == SR['start'] and v == 1:
                c = d.get((n, SR['cmd']), 0)
                per, dv = d.get((n, SR['per']), 0), d.get((n, SR['div']), 0)
                rate = CLOCK / (2.0 * per * max(dv, 1)) if per else 0
                mode, dr = c & 0xffff, (d.get((n, SR['ctl']), 0) >> 4) & 1
                cur = runs.get(n)
                if cur:
                    trend = (rate > cur[6] + 0.5) - (rate < cur[6] - 0.5)
                    if cur[0] != mode or cur[1] != dr or (cur[3] > 1 and trend != cur[2]):
                        flush(n)
                        cur = None
                    else:
                        cur[2] = trend
                if not cur:
                    cur = runs[n] = [mode, dr, 0, 0, 0, rate, rate]
                cur[3] += 1
                cur[4] += (c >> 16) // 2
                cur[6] = rate
        elif 0xf9304000 <= a < 0xf9306100:           # channels 0 to 31
            flush()
            n = ((a & ~0xff) - 0xf9304100) >> 8
            out.append(('pwm %d reg +%#x = %#x' % (n, a & 0xff, v)) if n >= 0 else 'pwm control +%#x = %#x' % (a & 0xff, v))
    console(len(log))
    flush()
    return out


def show(title, cmd, fields):
    out, polled, stopped, text = run(cmd, fields)
    print('==== %s%s' % (title, stopped))
    if '--seq' in opts:
        for line in seq():
            print('   ' + line)
        if polled:
            print('   reads: ' + ', '.join('%#010x x%d' % p for p in polled))
        peek()
        return out
    if text.strip():
        print('   console: %r' % text[:200])
    if '-q' in opts:
        out = list(collections.OrderedDict.fromkeys(x for x in out if not x.startswith('write ')))
    prev, rep = None, 0
    for line in out:
        if line == prev:
            rep += 1
            continue
        if rep:
            print('      (x%d more)' % rep)
            rep = 0
        print('   ' + line)
        prev = line
    if rep:
        print('      (x%d more)' % rep)
    if polled:
        print('   reads: ' + ', '.join('%#010x x%d' % p for p in polled))
    return out


def snapshot():
    return (uc.context_save(), bytes(uc.mem_read(0x04000000, 0x40000)), dict(mem), dict(pos),
            {a: list(c) for a, c in cup.items()}, dict(adc))


def restore(snap):
    uc.context_restore(snap[0])
    uc.mem_write(0x04000000, snap[1])
    mem.clear()
    mem.update(snap[2])
    pos.clear()                          # the step counts too: a program prints and compares them
    pos.update(snap[3])
    for a, c in snap[4].items():
        cup[a][:] = c
    adc.clear()
    adc.update(snap[5])                  # what --adc-set gave
    SEL[0] = 0


def motion_program():
    """The motion program in an emulator of its own, with what it sends caught (intake/mpemu.py)."""
    sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), 'intake'))
    from mpemu import Sends
    return Sends(args[0])


def segment(o, pulses):
    """One segment of a queued move in the sub-block at o: count, pulses, period, two more fields."""
    return {o: 1, o + 4: pulses, o + 0x24: int(opts.get('--speed', '5394'), 0), o + 0x44: 0, o + 0x64: 0}


def queued_moves():
    """Motor bit -> [(routine, command, fields)]: the blocks the StepperRelativeMove routines that
    turn one motor build. Each block is the routine's own but for the segment's speed, which is
    the same in all of them so that the runs compare. Two routines with the same motor bit and
    the same fields past the five sub-blocks (carriage, head) are one row."""
    mp = motion_program()
    rows, seen = {}, set()
    skip = re.compile('NOCHECK|Accel|_Jog|_injection|Flat|CHOI')      # variants of the plain routines
    for name in sorted(n for n in syms if n.startswith('StepperRelativeMove') and not skip.search(n)):
        # The arguments are the pulses and a speed; on some programs a head number comes first. The
        # same move backward goes first: a Z routine checks its upper limit, which is 0 here (it
        # comes from the database), and counts from where it stands.
        for head in ((), (1,)):
            mp.call(name, head + (-800, 5394), 2000000)
            mp.sent.clear()
            mp.call(name, head + (800, 5394), 2000000)
            hit = [(cmd, f, o) for core, cmd, f in mp.sent if core == 'FM'
                   for o in range(0xc, 0x2a0, 0x84) if f.get(o) == 1 and f.get(o + 4) == 800]
            if not hit:
                continue
            cmd, f, o = hit[0]
            mask = f.get(8, 0)
            tail = tuple(sorted(kv for kv in f.items() if kv[0] >= 0x2a0))
            if mask and not mask & (mask - 1) and (mask, tail) not in seen:   # one motor only
                seen.add((mask, tail))
                rows.setdefault(mask, []).append((name, cmd, {**f, **segment(o, 800)}))
            break
    return rows


def head_masks():
    """((enable command, mask's field), [(title, core, mask)]) for --heads."""
    mp = motion_program()
    hold, add = 'StepperMotorHolding', 'StepperMotorAddHoldingEandC'
    if hold not in syms:
        sys.exit('--heads: the program has no %s, so there is no enable command to read' % hold)
    asked = []                           # the argument of every call of the holding routine
    mp.on_entry(hold, lambda: asked.append(mp.reg(0)), skip=False)

    def sent(*calls):
        mp.sent.clear()
        asked.clear()
        for name, a in calls:
            mp.call(name, (a,), 2000000)
        hit = [(core, cmd, o, v) for core, cmd, f in mp.sent[-1:] for o, v in f.items()]
        return hit[0] if hit else None
    one = sent((hold, 2))                # motor bit 1 (Y): no program seen changes that bit
    if not one:
        sys.exit('--heads: %s sends no command with a mask' % hold)
    core, cmd, field, _ = one
    print('enable command: %s cmd %d, mask at +%#x (%s)' % (core, cmd, field, hold))
    if opts['--heads']:
        masks = [('head %d (by hand)' % (i + 1), core, int(m, 0)) for i, m in enumerate(opts['--heads'].split(','))]
    elif add not in syms:
        sys.exit('--heads: the program has no %s (one head, or the mask is built elsewhere): '
                 'give the masks with --heads=MASK,..' % add)
    else:
        base = load_motors(hold)
        print('motors the load holds first: %#x (engine_filaLoad)' % base if base is not None else
              'motors the load holds first: not read, 0x107 taken (X, Y, Z)')
        base = 0x107 if base is None else base
        masks = []
        for head, bit in ((1, 8), (2, 0x10)):   # the extruder bits the load routine picks from
            got = sent((hold, base), (add, bit))
            print('head %d: extruder bit %#x -> mask asked for %#x, sent %#x' % (head, bit, asked[-1], got[3]))
            masks.append(('head %d' % head, core, got[3]))
            if asked[-1] != got[3]:
                masks.append(('head %d, as asked for' % head, core, asked[-1]))
    if core != ('IO' if IO else 'FM'):
        print('the enable command goes to the %s program, not to this one, so nothing is run per head here. Run the '
              '%s program with --heads%s, and a command of this one by number, with the shared words the other writes '
              '(--poke)' % (core, core, ' --io' if core == 'IO' else ''))
    return (cmd, field), masks


def load_motors(hold):
    """The constant engine_filaLoad calls the holding routine with first (movw/mov r0 before the bl)."""
    if 'engine_filaLoad' not in syms:
        return None
    from capstone import Cs, CS_ARCH_ARM, CS_MODE_ARM
    md = Cs(CS_ARCH_ARM, CS_MODE_ARM)
    a0, size = syms['engine_filaLoad'][0] & ~1, syms['engine_filaLoad'][1]
    code, r0 = rdm(a0, size), None
    for o in range(0, len(code) - 3, 4):
        i = next(md.disasm(code[o:o + 4], a0 + o), None)
        if i is None:
            continue
        if i.mnemonic in ('mov', 'movw') and i.op_str.startswith('r0, #'):
            r0 = int(i.op_str.split('#')[1], 0)
        elif i.mnemonic == 'bl':
            if int(i.op_str.lstrip('#'), 0) == syms[hold][0] & ~1 and r0 is not None:
                return r0
            r0 = None
    return None


def brief(out):
    """One line for a command: GPIO lines, PWM channels and stepper blocks it touched."""
    gp, pw, st, other = [], [], [], 0
    for x in out:
        if x.startswith('gpio') and ' reg ' not in x:
            if x not in gp:
                gp.append(x)
        elif x.startswith('pwm ') and x.split()[1].isdigit():
            n = int(x.split()[1])
            if n not in pw:
                pw.append(n)
        elif x.startswith('stepper block'):
            if x.split()[2].rstrip(':') not in st:
                st.append(x.split()[2].rstrip(':'))
        else:
            other += 1
    parts = []
    if gp:
        parts.append(', '.join(gp[:8]) + (' ...' if len(gp) > 8 else ''))
    if pw:
        parts.append('pwm ' + ','.join(map(str, sorted(pw))))
    if st:
        parts.append('stepper ' + ','.join(st))
    if other:
        parts.append('%d other writes' % other)
    return '; '.join(parts) or '-'


if '--survey' in opts:
    snap = snapshot()
    last = int(opts['--survey'] or '64', 0)
    nt = int(opts.get('--tick', '4' if IO else '0'), 0)
    for cmd in range(last + 1):
        restore(snap)
        watched.clear()
        out, polled, stopped, text = run(cmd, {}, ticks=nt)
        line = brief(out)
        if line != '-' or text.strip() or stopped or watched:
            print('cmd %2d: %s%s%s' % (cmd, line, (' | console %r' % text.strip()[:70]) if text.strip() else '',
                                      ' |' + stopped if stopped else ''))
        if watched:
            print('   watched reads: ' + ', '.join('%#x x%d' % (a - 0x04000000, n) for a, n in sorted(watched.items())))
elif '--currents' in opts:
    snap = snapshot()

    def duty(byte):
        restore(snap)
        f = {}
        if byte is not None:
            for b, v in ((byte - 1, 1), (byte, 40)):
                f[b & ~3] = f.get(b & ~3, 0) | (v << ((b & 3) * 8))
        run(59, f)
        out, _, _, _ = run(2, {})
        d = {}
        for x in out:
            if x.startswith('pwm ') and 'reg +0x8' in x:
                d[int(x.split()[1])] = x.split('= ')[1]
            elif x.startswith('write 0xf93060') and x.split()[1].endswith('08'):
                d[31] = x.split('= ')[1]         # the 32nd block, past the range the log names
        return d

    base = duty(None)
    print('cmd 59 then cmd 2, all offsets 0: high count per PWM channel %s' % base)
    for byte in range(5, 0x20, 2):
        got = duty(byte)
        ch = [k for k in got if got[k] != base.get(k)]
        if ch:
            print('  offset byte %#x = 40 -> PWM channel %s high count %s'
                  % (byte, ch, [got[k] for k in ch]))
elif '--status-map' in opts:
    cmd = int(opts['--status-map'], 0)
    regs = [int(x, 0) for x in opts['--inputs'].split(',')] if '--inputs' in opts else \
        [0x080016e8] + [0xd4019000 + b * 0x100 for b in range(8)]
    snap = snapshot()

    def dtcm_after(reg, value):
        restore(snap)
        sense.clear()
        if reg is not None:
            sense[reg] = value
        run(cmd, {})
        return bytes(uc.mem_read(0x04000000, 0x40000))

    base = dtcm_after(None, 0)
    print('status command %d; an input bit set alone -> the DTCM words that change' % cmd)
    for reg in regs:
        for bit in range(32):
            got = dtcm_after(reg, 1 << bit)
            diff = []
            for off in range(0, 0x40000, 4):
                if got[off:off + 4] != base[off:off + 4] and not BLOCK <= off < BLOCK + CORE['size']:
                    a, b = struct.unpack_from('<I', base, off)[0], struct.unpack_from('<I', got, off)[0]
                    diff.append('+%#x: bits %#x' % (off, a ^ b))
            if diff:
                name = 'input bit %d' % bit if reg == 0x080016e8 else \
                    'gpio%d' % (((reg - 0xd4019000) >> 8) * 32 + bit) if 0xd4019000 <= reg < 0xd4019800 else \
                    '%#x bit %d' % (reg, bit)
                print('  %-14s -> %s' % (name, '; '.join(diff[:4])))
    sense.clear()
elif '--scan' in opts:
    reg = int(opts['--scan'], 0)
    snap = snapshot()

    def sig(cmd, fields, value):
        restore(snap)
        sense[reg] = value
        out, polled, stopped, text = run(cmd, fields)
        n = reads[reg]
        return (tuple(x.split(';')[0] for x in out if x.startswith('stepper')),
                'runs on' if 'still running' in stopped else 'ends', text.strip()), n

    for spec in args[1:]:
        parts = spec.split(',')
        fields = {int(k, 0): int(v, 0) for k, v in (kv.split('=') for kv in parts[1:])}
        cmd = int(parts[0], 0)
        s0, n0 = sig(cmd, fields, 0)
        s1, n1 = sig(cmd, fields, 0xffffffff)
        print('==== cmd %s: register %#x read %d times at 0, %d times at all ones' % (spec, reg, n0, n1))
        print('   at 0:        %s, %s %s' % (s0[1], '; '.join(s0[0]) or 'no stepper writes', repr(s0[2]) if s0[2] else ''))
        print('   at all ones: %s, %s %s' % (s1[1], '; '.join(s1[0]) or 'no stepper writes', repr(s1[2]) if s1[2] else ''))
        if s0 == s1:
            print('   no reaction to this register')
            continue
        setb = [b for b in range(32) if sig(cmd, fields, 1 << b)[0] != s0]
        clrb = [b for b in range(32) if sig(cmd, fields, 0xffffffff ^ (1 << b))[0] != s1]
        print('   bits that matter when set alone: %s; when cleared alone: %s' % (setb or '-', clrb or '-'))
    sense.pop(reg, None)
elif '--enable-table' in opts:
    base, _, _, _ = run(36, {8: 0})
    print('cmd 36, mask 0: ' + ', '.join(base))
    print('bit: lines that change against mask 0')
    for bit in range(32):
        out, _, stopped, _ = run(36, {8: 1 << bit})
        diff = [x for x in out if x not in base]
        print('  bit %2d (%#010x): %s%s' % (bit, 1 << bit, ', '.join(diff) or '-', stopped))
        run(36, {8: 0})
elif '--fans' in opts:
    for fan in range(14):
        on, _, st, text = run(FANCMD[0], {FANCMD[1]: fan, FANCMD[2]: 100})
        off, _, _, _ = run(FANCMD[0], {FANCMD[1]: fan, FANCMD[2]: 0})
        print('fan %2d: 100 %% -> %s | 0 %% -> %s%s %s'
              % (fan, '; '.join(on) or '-', '; '.join(off) or '-', st, repr(text) if text.strip() else ''))
elif '--heaters' in opts:
    nt = int(opts.get('--tick', '30'), 0)
    table = []
    for name, word, d_on, d_off, d_f in (('extruder', 'extruder', 16, 3, 0xc), ('bed', 'build_plate', 18, 1, 0x10)):
        r_on = io_named('init_', word, 'fullon') or io_named(word, 'fullon')
        r_off = io_named('init_', word, 'fulloff') or io_named(word, 'fulloff')
        if r_on and r_off:                   # the program's own full-on and full-off routines
            f = r_on[1][1][0] if r_on[1][1] else None
            table.append((name, r_on[1][0], r_off[1][0], f))
            print('%s: full on %d, off %d, %s (read from %s, %s)'
                  % (name, r_on[1][0], r_off[1][0], 'index at +%#x' % f if f is not None else 'no index field',
                     r_on[0], r_off[0]))
        else:
            table.append((name, d_on, d_off, d_f))
            print('%s: full on %d, off %d, index at +%#x (the default: no such routines found)' % (name, d_on, d_off, d_f))
    for name, on, off, f in table:
        for idx in range(3 if f is not None else 1):
            fl = {} if f is None else {f: idx}   # no index field: the command is for one heater
            a, _, st, t1 = run(on, fl, ticks=nt)
            b, _, _, t2 = run(off, fl, ticks=nt)
            pa = sorted({x for x in a if x.startswith('pwm')})
            pb = sorted({x for x in b if x.startswith('pwm')})
            print('%s %d: full on (cmd %d) -> %s | off (cmd %d) -> %s%s'
                  % (name, idx, on, '; '.join(pa) or '-', off, '; '.join(pb) or '-', st))
elif '--adc' in opts:
    nt = int(opts.get('--tick', '40'), 0)
    snap = (uc.context_save(), bytes(uc.mem_read(0x04000000, 0x40000)), dict(mem))

    def trial(on, fields, sel, lvl):
        uc.context_restore(snap[0])
        uc.mem_write(0x04000000, snap[1])
        mem.clear()
        mem.update(snap[2])
        adc.clear()
        SEL[0] = 0
        if sel is not None:
            adc[sel] = lvl
        out, _, st, text = run(on, fields, ticks=nt)
        return sorted({x for x in out if x.startswith('pwm')}), text

    for name, on, f, tf, temp in (('extruder', 2, 0xc, 8, 200), ('bed', 0, 0x10, 4, 60)):
        for idx in range(2 if name == 'extruder' else 1):
            fields = {f: idx, tf: temp}
            base, _ = trial(on, fields, None, 0)
            hits = []
            for sel in range(0 if OLD else 1, 9):   # the 6170 programs seen sample inputs 0 and 1
                for lvl, what in ((0x40, 'too hot'), (0x800, 'open')):
                    got, text = trial(on, fields, sel, lvl)
                    if got != base:
                        hits.append('%d (%s)' % (sel, what))
            print('%s %d, target %d: heating writes %s' % (name, idx, temp, '; '.join(base) or '-'))
            print('     ADC inputs whose reading changes them: %s' % (', '.join(hits) or '-'))
elif '--axis-moves' in opts:
    # One-axis moves by the motion program's own routines: each StepperMove<AXIS>Accel sends one
    # command with the pulse count in one field, whatever the program.
    pulses = int(opts['--axis-moves'] or '800', 0)
    names = sorted(n for n in syms if re.match(r'StepperMove\w+Accel$', n) and 'No' not in n)
    mp = motion_program()
    snap = snapshot()
    for name in names:
        mp.sent.clear()
        mp.call(name, (pulses,), 2000000)
        hit = [(cmd, f, [o for o in f if f[o] == pulses & 0xffffffff]) for core, cmd, f in mp.sent if core == 'FM']
        hit = [h for h in hit if len(h[2]) == 1]
        if not hit:
            print('==== %s: sends no command with the pulse count in one field, left out' % name)
            continue
        cmd, f, (off,) = hit[-1]
        restore(snap)
        show('%s: cmd %d, +%#x = %d pulses%s' % (name, cmd, off, pulses, ''.join(
            ', +%#x = %#x' % kv for kv in sorted(f.items()) if kv[0] != off)), cmd, f)
elif '--moves' in opts:
    rows = queued_moves()
    snap = snapshot()
    for bit in range(8):
        for name, cmd, f in rows.get(1 << bit, []):
            restore(snap)
            show('cmd %d motor bit %d (%#x), 800 pulses (%s%s)' % (cmd, bit, 1 << bit, name, ''.join(
                ', +%#x = %#x' % kv for kv in sorted(f.items()) if kv[0] >= 0x2a0)), cmd, f)
        if 1 << bit not in rows:
            f = {8: 1 << bit}
            for i in range(5):           # the same one-segment move in each of the five sub-blocks
                f.update(segment(0xc + i * 0x84, 800))
            f[0x2a0] = 0x100
            restore(snap)
            show('cmd 0 motor bit %d (%#x), 800 pulses (no routine of its own, +0x2a0 = 0x100)' % (bit, 1 << bit), 0, f)
elif '--heads' in opts:
    enable, masks = head_masks()
    snap = snapshot()
    for title, core, mask in masks:
        if core != ('IO' if IO else 'FM'):
            break                        # the mask never reaches this core: see the note head_masks prints
        for spec in args[1:]:
            parts = spec.split(',')
            fields = {int(k, 0): int(v, 0) for k, v in (kv.split('=') for kv in parts[1:])}
            restore(snap)
            out, _, stopped, text = run(enable[0], {enable[1]: mask})
            on = sorted({x for x in out if x.startswith('gpio') and x.endswith(' low')}, key=lambda x: int(x[4:].split()[0]))
            print('%s, enable command %d: %s%s%s' % (title, enable[0], ', '.join(on) or 'no GPIO line low',
                                                     ' | console %r' % text.strip().split('\n')[-1].strip() if text.strip() else '', stopped))
            show('%s, mask %#x: cmd %s' % (title, mask, ' '.join(parts)), int(parts[0], 0), fields)
else:
    for spec in args[1:]:
        parts = spec.split(',')
        fields = {}
        for kv in parts[1:]:
            k, v = kv.split('=')
            fields[int(k, 0)] = int(v, 0)
        show('cmd %s %s' % (parts[0], ' '.join(parts[1:])), int(parts[0], 0), fields)
