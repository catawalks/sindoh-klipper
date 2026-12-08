"""Offline test of the print pages' time line (TODO 65): progress and time
left are computed as Mainsail computes its "Estimate", from Moonraker's
metadata of the file (get() is stubbed; nothing reaches a printer).
Runs anywhere with Pillow:  python3 test_dp200_job_times.py"""
import os, sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import dp200_screen as S

fails = []
def check(what, ok, got=None):
    print('%s  %s%s' % ('ok  ' if ok else 'FAIL', what, '' if ok else '   got %r' % (got,)))
    if not ok:
        fails.append(what)

def status(pos, size, el, used, m73=None):
    return {'print_stats': {'state': 'printing', 'filename': 'part.gcode', 'print_duration': el,
                            'filament_used': used},
            'virtual_sdcard': {'progress': pos / float(size), 'file_position': pos, 'file_size': size},
            'display_status': {'progress': m73}}

# The owner's 1X print of 2026-11-29, rebuilt: 29 minutes printed, a file
# whose first 100 kB are the header and thumbnails, 12.8 % of the body done.
MD = {'gcode_start_byte': 100000, 'gcode_end_byte': 1100000, 'filament_total': 10000.0,
      'estimated_time': 13600}
st = status(pos=228000, size=1110000, el=1740.0, used=1280.0, m73=0.14)
prog, el, left = S.job_times(st, MD)
check('progress is the position within the G-code body (12.8 %)', abs(prog - 0.128) < 1e-6, prog)
check('time left = time printed over progress (3h 17m)', S.fmt_time(left) == '3h 17m', S.fmt_time(left))
old = 1740 / 0.14 - 1740
check('the old estimate (M73 percent) was half an hour off', S.fmt_time(old) == '2h 58m', S.fmt_time(old))

# filament share differs from the file share: the mean of the two, as Mainsail
st = status(pos=228000, size=1110000, el=1740.0, used=1160.0)
left = S.job_times(st, MD)[2]
want = ((1740 / 0.128 - 1740) + (1740 / 0.116 - 1740)) / 2
check('two estimates: their mean', abs(left - want) < 1, left)

# no metadata: the M73 percent, then the plain file position
st = status(pos=228000, size=1110000, el=1740.0, used=0.0, m73=0.15)
check('no metadata: M73 percent', abs(S.job_times(st, {})[0] - 0.15) < 1e-9)
st = status(pos=222000, size=1110000, el=1740.0, used=0.0)
check('no metadata, no M73: file position', abs(S.job_times(st, {})[0] - 0.2) < 1e-9)

# only the slicer's time known (no positions, nothing extruded yet)
st = status(pos=0, size=1110000, el=600.0, used=0.0)
check("nothing to go by yet: the slicer's time", S.job_times(st, {'estimated_time': 13600})[2] == 13000)
check('nothing known: no time left shown', S.job_times(st, {})[2] == 0)
check('before the first second: zeros', S.job_times(status(0, 1, 0.0, 0.0), MD) == (0.0, 0.0, 0))

# the line itself
asked = []
def get(path):
    asked.append(path)
    if 'broken' in path:
        raise OSError('no answer')
    return MD
S.get = get
S._META.clear()
st = status(pos=228000, size=1110000, el=1740.0, used=1280.0, m73=0.14)
line = S.job_line(st)
check('the line names both times', line == '12%  29m printed  3h 17m left', line)
S.job_line(st)
check('one metadata request per file', len(asked) == 1 and 'filename=part.gcode' in asked[0], asked)
st['print_stats']['filename'] = 'sub dir/broken.gcode'
S.job_line(st); S.job_line(st)
check('a failed request is not repeated at once', len(asked) == 2, asked)
check('the file name is quoted', asked[1].endswith('filename=sub%20dir/broken.gcode'), asked[1])
check('without metadata the line still draws', S.job_line(st).startswith('14%  29m printed  '), S.job_line(st))
S._META['sub dir/broken.gcode'] = (None, 0)          # 30 s later
S.job_line(st)
check('and is retried later', len(asked) == 3, asked)

print('\n%s' % ('ALL PASS' if not fails else '%d FAILED: %s' % (len(fails), fails)))
sys.exit(1 if fails else 0)
