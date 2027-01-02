#!/usr/bin/env python3
# Does the Z motor lose steps on the slicer's small lifts? (1X, 2X)
#
#   z_lift_test.py IP --bed-empty [LIFTS] [CORNER] [ACCEL] [FEED]
#       defaults: 24 lifts, the printer's corner speed and acceleration,
#       FEED 420 mm/min (7 mm/s)
#
# No heat, no filament, but it homes X, Y and Z: bed empty, owner at the
# printer. It homes, does LIFTS lifts of 0.2 mm the way a print does them
# (stop, bed down, 10 mm of X travel, bed up, stop) 10 mm away from the
# nozzle, homes Z again and compares the step count of the home sensor.
# A good axis is within a few steps (0.001 mm) of zero; a slip is 64 steps
# (one electrical cycle, 0.025 mm) per lift. The bed then sits too low and
# the part comes out too tall. Found on the 2X 2027-01-01.
import json
import re
import sys
import time
import urllib.request

if len(sys.argv) < 3 or sys.argv[2] != '--bed-empty':
    sys.exit('usage: z_lift_test.py IP --bed-empty [LIFTS] [CORNER] [ACCEL] [FEED]')
BASE = 'http://%s:7125' % sys.argv[1]
ARGS = [float(a) for a in sys.argv[3:]] + [0.] * 4
STEPS = 2560


def get(path):
    return json.load(urllib.request.urlopen(BASE + path, timeout=30))['result']


def run(script):
    req = urllib.request.Request(BASE + '/printer/gcode/script',
                                 json.dumps({'script': script}).encode(),
                                 {'Content-Type': 'application/json'})
    urllib.request.urlopen(req, timeout=300).read()


def origin():
    """Step count at Z 0, by what the printer believes now"""
    run('GET_POSITION')
    time.sleep(.5)
    msg = [m['message'] for m in get('/server/gcode_store?count=30')['gcode_store']
           if 'mcu: stepper' in m['message']][-1]
    steps = int(re.search(r'mcu:.*?stepper_z:(-?\d+)', msg)[1])
    z = float(re.search(r'// stepper:.*?stepper_z:(-?[\d.]+)', msg)[1])
    return steps - z * STEPS


st = get('/printer/objects/query?print_stats&toolhead')['status']
if st['print_stats']['state'] in ('printing', 'paused'):
    sys.exit('the printer is printing')
old = st['toolhead']
count = int(ARGS[0] or 24)
corner = ARGS[1] or old['square_corner_velocity']
accel = ARGS[2] or old['max_accel']
feed = ARGS[3] or 420
run('BED_CLEAR\nG28\nG90\nG0 Z10 F300\nG0 X114 Y100 F6000\nM400')
before = origin()
moves = []
for i in range(count):
    moves += ['G4 P100', 'G1 Z10.2 F%g' % feed,
              'G1 X%d F7800' % (114 if i % 2 else 124), 'G1 Z10 F%g' % feed]
try:
    run('SET_VELOCITY_LIMIT SQUARE_CORNER_VELOCITY=%g ACCEL=%g' % (corner, accel))
    run('\n'.join(moves + ['M400']))
finally:
    run('SET_VELOCITY_LIMIT SQUARE_CORNER_VELOCITY=%g ACCEL=%g'
        % (old['square_corner_velocity'], old['max_accel']))
run('BED_CLEAR\nG28 Z\nM400')
lost = before - origin()
run('G90\nG0 Z50 F600\nM400')
print('%d lifts, corner %g, accel %g, %g mm/s: bed %.3f mm too low (%.1f steps per lift)'
      % (count, corner, accel, feed / 60, lost / STEPS, lost / count))
