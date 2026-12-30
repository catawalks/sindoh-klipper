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
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

args = [a for a in sys.argv[1:] if not a.startswith('-')]
opts = dict((a.split('=', 1) + [''])[:2] for a in sys.argv[1:] if a.startswith('-'))
if len(args) < 2:
    sys.exit(open(__file__).read().split('import')[0])
from mpemu import Motion
m = Motion(args[0])
uc, syms = m.uc, m.syms
end = m.call(args[1], (), int(opts.get('--count', '50000000'), 0))
a = syms[args[1]][0] & ~1 if args[1] in syms else int(args[1], 0)
print('%s @ %#x: %s (%d slots set)' % (args[1], a, end, m.slots))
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
