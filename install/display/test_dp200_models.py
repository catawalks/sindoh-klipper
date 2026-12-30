"""Offline test of what dp200_screen.py takes each printer for, and of its
buttons against that model's Klipper config (klipper/config): a button
sends only commands the config has, or it is greyed out. Nothing is sent
to a printer (testkit.py).
    python3 test_dp200_models.py [--board DP200|DP201|1X_r1|TOC|H_r1]"""
import os, subprocess, sys
import testkit as K
from testkit import S, check

ui = K.new_ui()

# ---- which printer it is ----------------------------------------------------
#          IS_1X  IS_2X  IS_7X  landscape  two heads
WANT = {'DP200': (False, False, False, False, False), 'DP201': (False, False, False, False, False),
        '1X': (True, False, False, False, False), '2X': (True, True, False, False, True),
        '7X': (True, False, True, True, True)}
got = (S.IS_1X, S.IS_2X, S.IS_7X, S.LANDSCAPE, S.two_heads(ui.st))
check('board %s is taken for a %s' % (K.BOARD, K.MODEL), got == WANT[K.MODEL], got)
# (query() finds the DP201 out: Klipper answers {} for the bed it has not)
check('the header says so', S.MODEL == K.MODEL, S.MODEL)
check('a heated bed, except on the DP201', S.NO_BED == (K.MODEL == 'DP201'))
if not os.path.exists('/sys/kernel/board_name') and not os.path.exists('/dev/fb0'):
    # the override is for tests: without it the app reads the board itself
    env = {k: v for k, v in os.environ.items() if not k.startswith('DP200_SCREEN_')}
    out = subprocess.run([sys.executable, '-c', 'import dp200_screen as S; print(S.MODEL, S.BOARD_TEST, repr(S.BOARD))'],
                         cwd=K.HERE, env=env, stdout=subprocess.PIPE, universal_newlines=True).stdout.strip()
    check('without DP200_SCREEN_BOARD: from the hardware (none here)', out == "DP200 None ''", out)
else:
    K.skip('without DP200_SCREEN_BOARD', 'runs on a printer')

# ---- a config without a printer (sensors only) shows the waiting page ---------
ps = K.OBJECTS.pop('print_stats')
try:
    S.query()
    check('bring-up config: no pages', False)
except RuntimeError as e:
    check('bring-up config: no pages', 'bring-up' in str(e))
K.OBJECTS['print_stats'] = ps

# ---- every button against the config ----------------------------------------
def commands(action):
    """The extended G-code commands behind a button (through its questions)."""
    while action and action[0] == 'confirm':
        action = action[2]
    kind = action[0] if action else ''
    script = {'gcode': lambda: action[1],
              'cal_save': lambda: (action[1] + '\n' if len(action) > 1 else '') + 'SAVE_CONFIG',
              'cal_start': lambda: S.ZEND_MOVE + 'Z_ENDSTOP_CALIBRATE' if action[1] == 'zend' else 'LV_PROBE_CALIBRATE',
              'pid_run': lambda: 'PID_CALIBRATE',
              'bl_probe': lambda: 'BED_CLEAR\nBED_MESH_CALIBRATE',
              'lv_run': lambda: 'BED_CLEAR\nBED_LEVEL'}.get(kind, lambda: '')()
    words = [l.split()[0].upper() for l in script.split('\n') if l.split()]
    return [w for w in words if S.EXT_CMD_RE.match(w) and not (w[0] in 'GMT' and w[1:2].isdigit())]


# (these exist while a paper test runs, and with the sensor's config on)
EXTRA = set(S.MANUAL_PROBE_CMDS) | (set() if S.IS_1X else {'SHAPER_CALIBRATE'})
idle = dict(ui.st, toolhead=dict(ui.st['toolhead'], homed_axes='xyz', position=[100.0, 100.0, 50.0, 0.0]))
printing = dict(idle, print_stats=dict(idle['print_stats'], state='printing', filename='part.gcode'),
                exclude_object={'objects': [{'name': 'A'}, {'name': 'B'}], 'excluded_objects': []})
paused = dict(printing, print_stats=dict(printing['print_stats'], state='paused'))
bad, seen, grey = [], set(), set()


def look(page, st, setup=None):
    K.labels.clear()
    ui.st, ui.screen, ui.confirm = st, page, None
    ui.last_pstate = st['print_stats']['state']
    if setup:
        setup()
    ui.render()
    for _, a in ui.buttons:
        for c in commands(a):
            seen.add(c)
            if c not in K.CMDS | EXTRA:
                bad.append((page, c))
    # (a paused print greys more: test_dp200_print_notes.py)
    if st is idle and page in ('home', 'filament', 'move', 'calibrate', 'system', 'power', 'network'):
        grey.update(l for l, (_, a) in K.labels.items() if a is None)


K.flag(S.POWER_OK); K.flag(S.NET_OK)      # the start scripts' side is there
pages = [p for p in S.UI.PARENT if p not in ('print', 'objects', 'bedlevel', 'shaper')]
for p in pages:
    look(p, idle)
if not ui.unavailable(('screen', 'bedlevel')):
    look('bedlevel', idle)
if not ui.unavailable(('screen', 'shaper')):
    K.flag(S.ADXL_ON)
    look('shaper', idle)
    K.flag(S.ADXL_ON, False)
look('home', idle)
look('papertest', dict(idle, manual_probe={'is_active': True, 'z_position': 1.0}))
look('calibrate', dict(idle, gcode_move=dict(idle['gcode_move'], homing_origin=[0, 0, 0.1, 0])))
look('fil_error', idle, lambda: setattr(ui, 'fil_fail', {'mode': 'load', 'msg': 'jam', 'kind': 'path', 'label': 'Load PLA',
                                                         'script': 'LOAD_FILAMENT TEMP=230'}))
if not S.NO_BED and K.has('FILAMENT_DRY'):
    look('dryer', dict(idle, **{'gcode_macro _DRY': {'active': 1, 'remaining': 9, 'total': 90, 'temp': 50}}))
for st in (printing, paused):
    look('print', st)
    look('objects', st)
for p in ('home', 'move', 'filament', 'clean'):
    look(p, paused)
for m in ('_LEVEL',) if K.has('BED_LEVEL') else ():
    check('macro %s, whose result the bed level page reads' % m, 'gcode_macro ' + m in K.OBJECTS)
check('the buttons send commands (%d different ones)' % len(seen), len(seen) > 15, sorted(seen))
check('all of them are in this model\'s config', not bad, sorted(set(bad)))
# both macros of the screen timeout, and the bed question's answers
check('SCREEN_TIMEOUT, SCREEN_WAKE, BED_CLEAR and PRINT_START in the config',
      K.has('SCREEN_TIMEOUT', 'SCREEN_WAKE', 'BED_CLEAR', 'PRINT_START'))

# ---- what this model cannot do yet: greyed out, and nothing else ---------------
NEED = {'PROBE OFFSET': 'LV_PROBE_CALIBRATE', 'DRYER': 'FILAMENT_DRY', 'UNLOCK': 'CARTRIDGE_RELEASE',
        'INPUT SHAPING': 'SHAPER_CALIBRATE'}
want = {l for l, c in NEED.items() if not K.has(c)}
if not S.IS_1X:
    want.discard('INPUT SHAPING')         # its page switches the sensor's config on
if S.NO_BED:
    want.add('DRYER')
if not K.has('BED_LEVEL') and not K.has('BED_MESH_CALIBRATE'):
    want.add('BED LEVEL')
check('greyed out: %s' % (', '.join(sorted(want)) or 'nothing'), grey == want, sorted(grey))

# ---- the network page's note ---------------------------------------------------
drawn = []
_text = S.ImageDraw.ImageDraw.text
S.ImageDraw.ImageDraw.text = lambda self, xy, text, *a, **k: drawn.append(str(text)) or _text(self, xy, text, *a, **k)
for on in (True, False):
    K.flag(S.NET_OK, on)
    del drawn[:]
    ui.screen = 'network'; ui.render()
    note = any("Sindoh's own screen" in t for t in drawn)
    check('NETWORK, %s: %s' % ('our network' if on else 'no flag', 'no note' if on or not S.IS_1X
                               else '"set up on Sindoh\'s own screen"'), note == (S.IS_1X and not on))
S.ImageDraw.ImageDraw.text = _text
K.finish()
