# decode GPIO register writes in an emulator log: bank, register (per register.sh --gpio-help), pads
import sys, re
names = {0x08: 'set high (PSR)', 0x0c: 'set low (PCR)', 0x1c: 'output (SDR)', 0x20: 'input (CDR)', 0x24: 'rise-detect on', 0x2c: 'fall-detect on', 0x28: 'rise-detect off', 0x30: 'fall-detect off', 0x18: 'edge status clear'}
for l in open(sys.argv[1]):
    m = re.search(r'(?:W pc=(\w+) )?0x(d4019[0-9a-f]{3}) <- 0x([0-9a-f]+)', l)
    if not m: 
        if '--all' in sys.argv: print(l.rstrip())
        continue
    a = int(m.group(2), 16); v = int(m.group(3), 16)
    bank = (a >> 8) & 0xf; r = a & 0xff
    pads = ['%s%d(gpio%d)' % ('ABCDEFGH'[bank], b, bank * 32 + b) for b in range(32) if v >> b & 1]
    print('%s %-18s %s' % (m.group(1) or '', names.get(r, 'reg 0x%x' % r), ' '.join(pads)))
