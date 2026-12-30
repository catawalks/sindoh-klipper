# sends.py ENGINE.elf FUNC[,ARG...] [FUNC[,ARG...]...] [--count=N]
# Run routines of the motion program in an emulator on the PC, one after the other in the
# same memory, and print every command each one would send to a core program: which core,
# the command number and the block fields that are not zero, as the command probe takes them.
# blk.py reads the fields from the code; this shows the block one call really builds, after
# every mask, clamp and table look-up in between.
#   sends.py ENGINE.elf StepperMotorHolding,0x107 StepperMotorAddHoldingEandC,8
# The globals are as in the file (all settings from the database are 0), every library call
# returns 0 and pins and driver registers are skipped. So a routine that checks a limit or a
# state first may send nothing or take its error path, and one that waits for a status may not
# return (--count is the instruction limit, 2000000). Compare with the code (calls.py -b)
# before trusting a list that looks odd. No printer.
import sys, os
sys.path[:0] = [p for p in os.environ.get('SINDOH_PYLIBS', r'D:\DP200\backup\tools_ext\pylibs').split(os.pathsep) if p]
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

args = [a for a in sys.argv[1:] if not a.startswith('-')]
opts = dict((a.split('=', 1) + [''])[:2] for a in sys.argv[1:] if a.startswith('-'))
if len(args) < 2 or '--help' in opts:
    sys.exit(open(__file__, encoding='utf-8').read().split('import')[0])
from mpemu import Sends
m = Sends(args[0])
for spec in args[1:]:
    name, *vals = spec.split(',')
    if name not in m.syms and not name.startswith('0x'):
        print('not a function of this program, left out: %s' % name)
        continue
    m.sent.clear()
    end = m.call(name, [int(v, 0) for v in vals], int(opts.get('--count', '2000000'), 0))
    print('==== %s(%s): %s, %d command%s' % (name, ', '.join(vals), end, len(m.sent), '' if len(m.sent) == 1 else 's'))
    for core, cmd, words in m.sent:
        print('  %s command %d%s' % (core, cmd, ''.join(',%#x=%#x' % kv for kv in words.items())))
