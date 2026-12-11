"""Read the 3DWOX 1X's TMC2224 motor drivers over their shared UART.

Runs on the printer's own Linux (any Python 3, no extra modules), as
root, AFTER Sindoh's motion program has been stopped (install/x1/x1_stop.sh):
that program owns /dev/ttyS2 while it runs.

    python3 x1_tmc.py scan            every select code 0..7, who answers
    python3 x1_tmc.py read N          the interesting registers of motor N
    python3 x1_tmc.py write N REG VALUE   (needs --yes)
    python3 x1_tmc.py check           read-only: are the drivers set up as stock leaves them?
    python3 x1_tmc.py setup --yes     write the stock set-up to the five drivers (cold start)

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
            X1, E1, C1 and are empty. MOTORS below is right for it.
  2X board: code 0 = X1, 1 = E1, 2 = Y, 3 = C1, 4 = X2, 5 = E2, 6 = Z,
            7 = C2 (stock's number with its three bits reversed).
            MOTORS and the tables below are NOT for the 2X: "setup"
            must not be run there as it is.
"""
import os, sys, termios, time, select

TTY = '/dev/ttyS2'
SEL = (149, 147, 146)       # most significant bit first
GATE = 152
REGS = [(0x00, 'GCONF'), (0x01, 'GSTAT'), (0x02, 'IFCNT'), (0x06, 'IOIN'),
        (0x10, 'IHOLD_IRUN'), (0x13, 'TPWMTHRS'), (0x6a, 'MSCNT'),
        (0x6c, 'CHOPCONF'),
        (0x6f, 'DRV_STATUS'), (0x70, 'PWMCONF')]


# The stock set-up (engine_motor_config, disassembled 2026-11-21), in the
# order the stock program writes it. TPWMTHRS and IHOLD_IRUN cannot be
# read back from a TMC222x.
MOTORS = ((0, 'X'), (2, 'Y'), (3, 'Z'), (4, 'extruder'), (6, 'cartridge feed'))
TPWMTHRS = {0: 44, 2: 44, 3: 58, 4: 75, 6: 75}
IHOLD_IRUN = 0x1f1f             # run and hold scale 31: current is all VREF
PWMCONF = 0xc80c0e24
GCONF = {0: 0x141, 2: 0x141, 3: 0x141, 4: 0x145, 6: 0x141}   # extruder: spreadCycle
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
    args = [a for a in sys.argv[1:] if a != '--yes']
    if not args:
        raise SystemExit(__doc__)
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
            try:
                board = open('/sys/kernel/board_name').read().strip()
            except OSError:
                board = ''
            if board and board != '1X_r1':
                # the select codes mean other motors on other boards (see the header)
                raise SystemExit('setup: the motor table is the 1X board\'s; this board is %s. Nothing written.' % board)
            global EXPORT
            EXPORT = True
            for n, name in MOTORS:
                motor_select(n)
                c0, _ = read_reg(fd, 0x02)
                if c0 is None:
                    print('motor %d (%s): no answer, nothing written' % (n, name))
                    continue
                chop, _ = read_reg(fd, 0x6c)
                writes = [(0x13, TPWMTHRS[n]), (0x10, IHOLD_IRUN),
                          (0x70, PWMCONF), (0x00, GCONF[n])]
                # Microsteps: stock leaves them to the MS pins, which its
                # own microcode drives. Without it the pins are inputs
                # and float: they read 32 (4 on the cartridge feed; cold
                # start 2026-11-27), or 16 for a moment after a reboot
                # and 32 later (same day: set-up skipped the register,
                # the check then failed). So always take them from the
                # register: mstep_reg_select, and MRES for 16 in the
                # CHOPCONF the driver already has.
                if chop is not None:
                    writes[3] = (0x00, GCONF[n] | MSTEP_REG)
                    writes.append((0x6c, (chop & ~0x0f000000) | (MRES16 << 24)))
                for reg, val in writes:
                    write_reg(fd, reg, val)
                c1, _ = read_reg(fd, 0x02)
                took = None if c1 is None else (c1 - c0) & 0xff
                print('motor %d (%s): %d writes sent, the driver counted %s'
                      % (n, name, len(writes), took))
        bad = 0
        for n, name in MOTORS:
            motor_select(n)
            g, _ = read_reg(fd, 0x00)
            p, _ = read_reg(fd, 0x70)
            c, _ = read_reg(fd, 0x6c)
            if None in (g, p, c):
                print('motor %d (%s): NO ANSWER' % (n, name)); bad += 1; continue
            ms = 256 >> ((c >> 24) & 0xf)
            # bit 0 of GCONF... compare whole words: stock reads them back as written
            # (GCONF with mstep_reg_select is our own cold-start set-up)
            ok = (g & ~MSTEP_REG == GCONF[n] and p == PWMCONF and ms == MSTEPS)
            bad += not ok
            print('motor %d (%-14s) GCONF %03x (stock %03x)  PWMCONF %08x  microsteps %d  %s'
                  % (n, name, g, GCONF[n], p, ms, 'ok' if ok else 'DIFFERENT'))
        print('x1_tmc: %s' % ('all five drivers are set up as stock leaves them' if not bad
                              else '%d driver(s) not as stock' % bad))
        sys.exit(1 if bad else 0)
    else:
        raise SystemExit(__doc__)


main()
