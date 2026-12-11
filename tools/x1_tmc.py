"""Read the 3DWOX 1X's and 2X's TMC2224 motor drivers over their shared UART.

Runs on the printer's own Linux (any Python 3, no extra modules), as
root, AFTER Sindoh's motion program has been stopped (install/x1/x1_stop.sh):
that program owns /dev/ttyS2 while it runs.

    python3 x1_tmc.py scan            every select code 0..7, who answers
    python3 x1_tmc.py read N          the interesting registers of motor N
    python3 x1_tmc.py write N REG VALUE   (needs --yes)
    python3 x1_tmc.py check           read-only: are the drivers set up as stock leaves them?
    python3 x1_tmc.py setup --yes     write the stock set-up to the board's drivers (cold start)
    python3 x1_tmc.py table           print the board's driver table (no port, runs anywhere)

The driver table is picked by /sys/kernel/board_name (1X_r1: the 1X's;
TOC, Prime_r1, Prime_r2: the 2X's); --board=1x or --board=2x picks it
by hand for "table", "check" and "read". "setup" writes only on a board
it knows by name.

"setup" is for a start without Sindoh's program (which sets the drivers
up at every boot; they forget it when powered off). It writes what
engine_motor_config writes, in its order, then runs "check". Motor
current is not part of it: that is the reference PWM, set by Klipper
([output_pin motor_current_*] in x1_printer.cfg). NOT RUN ON A COLD
PRINTER until 2026-11-27: the select GPIOs and the UART work without
the stock program; the microstep pins do not (see "setup" below), so
the cold set-up also selects 16 microsteps by register.

The drivers share one single-wire UART (ttyS2, 115200) behind a 3-bit
select: GPIO 149/147/146 carry the select code (149 is this tool's high
bit), and GPIO 152 gates the selector: pulsed high while the code
changes, low while talking (found on the machine 2026-11-21: with it
high nobody answers).

N in this tool is the BOARD'S SELECT CODE, not the stock program's
motor number (X1 0, X2 1, Y 2, Z 3, E1 4, E2 5, C1 6, C2 7). Stock's
UART_motorSelect turns its number into the code, and differently per
model (read 2026-12-11 in both programs; its select_0 is GPIO 146):
  1X board: code 0 = X2 (the one carriage), 2 = Y, 3 = Z, 4 = E2,
            6 = C2 (stock motors 1, 2, 3, 5, 7); codes 1, 5, 7 would be
            X1, E1, C1 and are empty.
  2X board: code 0 = X1, 1 = E1, 2 = Y, 3 = C1, 4 = X2, 5 = E2, 6 = Z,
            7 = C2 (stock's number with its three bits reversed).
Each board has its own table below (the 2X's added 2026-12-11).

The 2X's set-up is another one (its engine_motor_config, read
2026-12-11): TPWMTHRS 58 and IHOLD_IRUN 0x1f00 (no hold current) on all
eight, GCONF 0x105 on E1 and E2, and nothing else: the other six keep
the GCONF they wake with (0x101) and all eight their PWMCONF
(0xc80d0e24), as read from the printer under stock 2026-11-28. THE 2X
"setup" HAS NOT RUN ON A PRINTER: no 2X has started cold yet. It was
read on the NAND board (TOC / Prime_r1); the eMMC board (Prime_r2) runs
the same program, but its select lines were never tried, so "setup"
refuses there.
"""
import os, sys, termios, time, select

TTY = '/dev/ttyS2'
SEL = (149, 147, 146)       # most significant bit first
GATE = 152
REGS = [(0x00, 'GCONF'), (0x01, 'GSTAT'), (0x02, 'IFCNT'), (0x06, 'IOIN'),
        (0x10, 'IHOLD_IRUN'), (0x13, 'TPWMTHRS'), (0x6a, 'MSCNT'),
        (0x6c, 'CHOPCONF'),
        (0x6f, 'DRV_STATUS'), (0x70, 'PWMCONF')]


# The stock set-up per board (engine_motor_config of each program; 1X
# disassembled 2026-11-21, 2X 2026-12-11), in the order the stock
# program writes it. TPWMTHRS and IHOLD_IRUN cannot be read back from a
# TMC222x.
#   motors      (select code, name), in stock's own motor order
#   tpwmthrs    per select code
#   ihold_irun  1X: run and hold scale 31, current is all VREF; 2X: run
#               31, hold 0
#   pwmconf     the value "check" expects
#   pwm_write   whether stock writes PWMCONF (the 2X leaves the
#               driver's own)
#   gconf       per select code, the value "check" expects
#   gconf_write the select codes stock writes GCONF to
#   setup_on    board names "setup" may write on
BOARDS = {
    '1x': dict(
        names=('1X_r1',), setup_on=('1X_r1',),
        motors=((0, 'X'), (2, 'Y'), (3, 'Z'), (4, 'extruder'), (6, 'cartridge feed')),
        tpwmthrs={0: 44, 2: 44, 3: 58, 4: 75, 6: 75},
        ihold_irun=0x1f1f,
        pwmconf=0xc80c0e24, pwm_write=True,
        gconf={0: 0x141, 2: 0x141, 3: 0x141, 4: 0x145, 6: 0x141},   # extruder: spreadCycle
        gconf_write=(0, 2, 3, 4, 6)),
    '2x': dict(
        names=('TOC', 'Prime_r1', 'Prime_r2'), setup_on=('TOC', 'Prime_r1'),
        motors=((0, 'X1'), (4, 'X2'), (2, 'Y'), (6, 'Z'), (1, 'extruder 1'),
                (5, 'extruder 2'), (3, 'cartridge feed 1'), (7, 'cartridge feed 2')),
        tpwmthrs=dict((n, 58) for n in range(8)),
        ihold_irun=0x1f00,
        pwmconf=0xc80d0e24, pwm_write=False,
        gconf={0: 0x101, 4: 0x101, 2: 0x101, 6: 0x101, 1: 0x105, 5: 0x105,
               3: 0x101, 7: 0x101},                                 # extruders: spreadCycle
        gconf_write=(1, 5)),
}
MSTEPS = 16                     # stock: by the MS pins; CHOPCONF is never written
MSTEP_REG = 0x80                # GCONF mstep_reg_select: microsteps from CHOPCONF
MRES16 = 4                      # CHOPCONF MRES for 16 microsteps
EXPORT = False                  # "setup" may export the select GPIOs itself


def gpio_set(n, v):
    d = '/sys/class/gpio/gpio%d' % n
    if not os.path.isdir(d) and EXPORT:
        with open('/sys/class/gpio/export', 'w') as f:
            f.write('%d' % n)
        with open(d + '/direction', 'w') as f:
            f.write('low')
    if not os.path.isdir(d):
        raise SystemExit('GPIO %d is not exported (the stock firmware exports it at boot)' % n)
    with open(d + '/value', 'w') as f:
        f.write('1' if v else '0')


def motor_select(n):
    gpio_set(GATE, 1)
    time.sleep(0.01)
    gpio_set(GATE, 0)
    for i, g in enumerate(SEL):
        gpio_set(g, (n >> (2 - i)) & 1)
    gpio_set(GATE, 0)
    time.sleep(0.005)


def crc8(data):
    crc = 0
    for b in data:
        for _ in range(8):
            if (crc >> 7) ^ (b & 1):
                crc = ((crc << 1) ^ 0x07) & 0xff
            else:
                crc = (crc << 1) & 0xff
            b >>= 1
    return crc


def tty_open():
    fd = os.open(TTY, os.O_RDWR | os.O_NOCTTY | os.O_NONBLOCK)
    a = termios.tcgetattr(fd)
    a[0] = 0; a[1] = 0; a[3] = 0
    a[2] = termios.CS8 | termios.CREAD | termios.CLOCAL
    a[4] = a[5] = termios.B115200
    a[6][termios.VMIN] = 0; a[6][termios.VTIME] = 0
    termios.tcsetattr(fd, termios.TCSANOW, a)
    return fd


def xfer(fd, tx, want):
    termios.tcflush(fd, termios.TCIOFLUSH)
    os.write(fd, bytes(tx))
    buf = b''
    end = time.time() + 0.15
    while len(buf) < want and time.time() < end:
        if select.select([fd], [], [], 0.02)[0]:
            buf += os.read(fd, 64)
    return buf


def read_reg(fd, reg):
    tx = [0x05, 0x00, reg & 0x7f]
    tx.append(crc8(tx))
    rx = xfer(fd, tx, 12)
    # single wire: our 4 bytes come back first, then the 8-byte answer
    i = rx.find(bytes([0x05, 0xff, reg & 0x7f]))
    if i < 0 or len(rx) < i + 8:
        return None, rx
    ans = rx[i:i + 8]
    if crc8(ans[:7]) != ans[7]:
        return None, rx
    return int.from_bytes(ans[3:7], 'big'), rx


def write_reg(fd, reg, val):
    tx = [0x05, 0x00, reg | 0x80] + list(val.to_bytes(4, 'big'))
    tx.append(crc8(tx))
    xfer(fd, tx, 8)


def chop_info(v):
    mres = (v >> 24) & 0xf
    return 'microsteps %d, toff %d, intpol %d' % (256 >> mres, v & 0xf, (v >> 28) & 1)


def main():
    args = [a for a in sys.argv[1:] if a != '--yes' and not a.startswith('--board=')]
    if not args:
        raise SystemExit(__doc__)
    try:
        name = open('/sys/kernel/board_name').read().strip()
    except OSError:
        name = ''
    key = ([a[8:] for a in sys.argv[1:] if a.startswith('--board=')] or
           [k for k, b in sorted(BOARDS.items()) if name in b['names']] or [None])[0]
    if key is not None and key not in BOARDS:
        raise SystemExit('--board: 1x or 2x')
    B = BOARDS.get(key)
    if args[0] in ('table', 'check', 'setup') and B is None:
        raise SystemExit('%s: no driver table for board "%s" (give --board=1x or 2x for table and check)'
                         % (args[0], name))
    if args[0] == 'table':
        print('board table %s (boards %s; set-up allowed on %s)'
              % (key, ', '.join(B['names']), ', '.join(B['setup_on'])))
        for n, mname in B['motors']:
            w = ['TPWMTHRS %d' % B['tpwmthrs'][n], 'IHOLD_IRUN %#x' % B['ihold_irun']]
            if B['pwm_write']:
                w.append('PWMCONF %#x' % B['pwmconf'])
            if n in B['gconf_write']:
                w.append('GCONF %#x' % B['gconf'][n])
            print('select %d %-16s stock writes: %-52s check expects GCONF %#x, PWMCONF %#x, %d microsteps'
                  % (n, mname, ', '.join(w), B['gconf'][n], B['pwmconf'], MSTEPS))
        return
    fd = tty_open()
    if args[0] == 'scan':
        for n in range(8):
            motor_select(n)
            v, raw = read_reg(fd, 0x06)
            print('select %d: %s' % (n, 'IOIN %08x (version %02x)' % (v, v >> 24)
                                     if v is not None else 'no answer (%s)' % raw.hex()))
    elif args[0] == 'read':
        n = int(args[1])
        motor_select(n)
        for reg, name in REGS:
            v, raw = read_reg(fd, reg)
            extra = ''
            if v is not None and name == 'CHOPCONF':
                extra = '  ' + chop_info(v)
            if v is not None and name == 'IOIN':
                # TMC2224 pin layout (SEL_A, bit 8, reads 0): bit 1 PDN_UART,
                # 2 SPREAD, 3 DIR, 4 ENN, 5 STEP, 6 MS1, 7 MS2. (Until
                # 2026-11-27 this printed the TMC2208 bit numbers; the
                # cold start showed MS1/MS2 did not fit CHOPCONF.)
                extra = '  version %02x, ENN %d MS1 %d MS2 %d DIR %d' % (
                    v >> 24, (v >> 4) & 1, (v >> 6) & 1, (v >> 7) & 1, (v >> 3) & 1)
            print('motor %d %-11s %s%s' % (n, name, '%08x' % v if v is not None
                                           else 'no answer (%s)' % raw.hex(), extra))
    elif args[0] == 'write' and '--yes' in sys.argv:
        n, reg, val = int(args[1]), int(args[2], 0), int(args[3], 0)
        motor_select(n)
        before, _ = read_reg(fd, reg)
        write_reg(fd, reg, val)
        after, _ = read_reg(fd, reg)
        print('motor %d reg %#x: %s -> %s' % (n, reg, before, after))
    elif args[0] == 'check' or (args[0] == 'setup' and '--yes' in sys.argv):
        if args[0] == 'setup':
            if name not in B['setup_on']:
                # the select codes mean other motors on other boards (see the header)
                raise SystemExit('setup: not written on board "%s" (the %s table is for %s). Nothing written.'
                                 % (name, key, ', '.join(B['setup_on'])))
            global EXPORT
            EXPORT = True
            for n, mname in B['motors']:
                motor_select(n)
                c0, _ = read_reg(fd, 0x02)
                if c0 is None:
                    print('motor %d (%s): no answer, nothing written' % (n, mname))
                    continue
                chop, _ = read_reg(fd, 0x6c)
                writes = [(0x13, B['tpwmthrs'][n]), (0x10, B['ihold_irun'])]
                if B['pwm_write']:
                    writes.append((0x70, B['pwmconf']))
                # Microsteps: stock leaves them to the MS pins, which its
                # own microcode drives. Without it the pins are inputs
                # and float: they read 32 (4 on the cartridge feed; 1X
                # cold start 2026-11-27), or 16 for a moment after a
                # reboot and 32 later (same day: set-up skipped the
                # register, the check then failed). So always take them
                # from the register: mstep_reg_select, and MRES for 16
                # in the CHOPCONF the driver already has. That means a
                # GCONF write to every driver, also where stock sends
                # none (the 2X's six: the value they wake with, plus
                # that bit).
                if chop is not None:
                    writes.append((0x00, B['gconf'][n] | MSTEP_REG))
                    writes.append((0x6c, (chop & ~0x0f000000) | (MRES16 << 24)))
                elif n in B['gconf_write']:
                    writes.append((0x00, B['gconf'][n]))
                for reg, val in writes:
                    write_reg(fd, reg, val)
                c1, _ = read_reg(fd, 0x02)
                took = None if c1 is None else (c1 - c0) & 0xff
                print('motor %d (%s): %d writes sent, the driver counted %s'
                      % (n, mname, len(writes), took))
        bad = 0
        for n, mname in B['motors']:
            motor_select(n)
            g, _ = read_reg(fd, 0x00)
            p, _ = read_reg(fd, 0x70)
            c, _ = read_reg(fd, 0x6c)
            if None in (g, p, c):
                print('motor %d (%s): NO ANSWER' % (n, mname)); bad += 1; continue
            ms = 256 >> ((c >> 24) & 0xf)
            # compare whole words: stock reads them back as written
            # (GCONF with mstep_reg_select is our own cold-start set-up)
            ok = (g & ~MSTEP_REG == B['gconf'][n] and p == B['pwmconf'] and ms == MSTEPS)
            bad += not ok
            print('motor %d (%-16s) GCONF %03x (stock %03x)  PWMCONF %08x  microsteps %d  %s'
                  % (n, mname, g, B['gconf'][n], p, ms, 'ok' if ok else 'DIFFERENT'))
        print('x1_tmc: %s' % ('all %d drivers are set up as stock leaves them' % len(B['motors'])
                              if not bad else '%d driver(s) not as stock' % bad))
        sys.exit(1 if bad else 0)
    else:
        raise SystemExit(__doc__)


main()
