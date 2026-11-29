# ioblk.py FN_LISTING : for functions that memset a 104-byte block at fp-BASE, print the stores into it
import sys, re
cur = None; base = None; pend = None; lines = open(sys.argv[1]).read().split('\n')
consts = {}
for l in lines:
    m = re.match(r'==== (\S+)', l)
    if m: cur = m.group(1); base = None; print('====', cur); consts = {}; continue
    m = re.match(r'(\w+): (\w+)\s+(.*?)\s*(;.*)?$', l)
    if not m: continue
    a, op, args, cm = m.groups()
    mm = re.match(r'r(\d+), fp, #0x([0-9a-f]+)', args)
    if op == 'sub' and mm: pend = int(mm.group(2), 16)
    if op == 'bl' and cm and 'memset' in cm and pend: base = pend
    mm = re.match(r'(r\d+), #(0x[0-9a-f]+|\d+)$', args)
    if op in ('mov', 'movw') and mm: consts[mm.group(1)] = int(mm.group(2), 0)
    mm = re.match(r'(r\d+), \[fp, #-0x([0-9a-f]+)\]', args)
    if op == 'ldr' and mm: consts[mm.group(1)] = 'L-0x%s' % mm.group(2)
    if op.startswith('str') and mm and base and int(mm.group(2), 16) <= base and int(mm.group(2), 16) > base - 104:
        print('  %s: %s block[0x%x] = %s' % (a, op, base - int(mm.group(2), 16), consts.get(mm.group(1), mm.group(1))))
    if op == 'bl' and cm and 'extruder_send_config' in cm: print('  %s: send' % a)
