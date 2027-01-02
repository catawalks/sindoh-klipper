"""Offline test of dp200_screen.py's pages on every model: synthetic touch
events through a pipe, Moonraker played by testkit.py (nothing is sent to a
printer), framebuffer writes go to a temp file. What a model's config does
not have is checked to be greyed out, and its checks are skipped by name.
    python3 test_dp200_screen.py [--board DP200|DP201|1X_r1|TOC|H_r1]"""
import io, os, sys, tempfile, time, urllib.error
from PIL import Image
import testkit as K
from testkit import S, check, labels, needs, sent, skip

ui = K.new_ui()
# results must not depend on whether the printer happens to be homed
ui.st['toolhead'] = dict(ui.st['toolhead'], homed_axes='xyz')
touch = K.FakeTouch()
TWO = S.two_heads(ui.st)              # 2X and 7X
HEAD = 'HEAD=1 ' if TWO else ''       # LOAD and UNLOAD name the head there
GCODE = '/printer/gcode/script'

def step():
    for ev in touch.poll():
        if ui.dimmed() and ev[0] == 'down':
            ui.last_touch, ui.press = time.time(), None
            continue
        ui.on_touch(ev)
    ui.check_hold()
    ui.render()

def tap(label):
    box = find(label)
    u, v = (box[0] + box[2]) // 2, (box[1] + box[3]) // 2
    ui.last_up = None                 # two taps within the panel's bounce time
    for _ in range(4):
        touch.frame(u, v)
    step()
    touch.lift()
    step()
    K.settle()                        # let a background "gcode" thread finish
    step()

def find(label):
    labels.clear()
    ui.render()
    if label == 'STOP':
        return next(b for b, a in ui.buttons if a == ('estop',))
    return labels[label][0]

def greyed(label):
    find(label)
    return labels[label][1] is None

check('home screen', ui.screen == 'home')
tap('SYSTEM');            check('SYSTEM -> system screen', ui.screen == 'system')
tap('FIRMWARE');          check('FIRMWARE asks to confirm', ui.confirm is not None)
tap('NO');                check('NO cancels, nothing sent', ui.confirm is None and not sent)
tap('INFO');              check('SYSTEM -> INFO page', ui.screen == 'info')
rows = dict(ui.info or [])
check('INFO lists versions and storage', all(k in rows for k in ('Build', 'Klipper', 'Kernel', 'Storage')))
check('INFO reads the kernel', rows.get('Kernel', '-') != '-')
tap('BACK');              check('INFO BACK -> system', ui.screen == 'system')
# UPDATE: versions from Moonraker; refresh and upgrade go through post()
tap('UPDATE')
check('SYSTEM -> UPDATE page', ui.screen == 'update')
check('UPDATE reads the Mainsail version', ui.upd.get('mainsail', '-') not in ('-', None))
n = len(sent); tap('CHECK NOW')
check('CHECK NOW asks Moonraker to refresh', ('/machine/update/refresh?name=mainsail', None) in sent[n:])
ui.upd['mainsail_new'] = 'v9.9.9'
tap('UPDATE');            check('a newer Mainsail asks to confirm', ui.confirm is not None and 'v9.9.9' in ui.confirm[0])
n = len(sent); tap('YES')
check('YES asks Moonraker to upgrade Mainsail', ('/machine/update/upgrade?name=mainsail', None) in sent[n:])
tap('BACK');              check('UPDATE BACK -> system', ui.screen == 'system')
tap('BACK');              check('BACK -> home', ui.screen == 'home')
tap('LAMP');              check('LAMP sends LAMP_TOGGLE', sent[-1:] == [(GCODE, 'LAMP_TOGGLE')])
tap('MOVE'); tap('HOME');  check('MOVE -> HOME -> homing screen', ui.screen == 'homing')
tap('HOME ALL')
check('HOME ALL asks to confirm', ui.confirm is not None and sent[-1][1] == 'LAMP_TOGGLE')
check('HOME ALL asks if the bed is empty', 'EMPTY' in ui.confirm[0])
tap('YES');               check('YES sends BED_CLEAR + G28', sent[-1] == (GCODE, 'BED_CLEAR\nG28'))
for axis in 'XY':
    n = len(sent); tap('HOME ' + axis)
    check('HOME %s asks to confirm' % axis, ui.confirm is not None and len(sent) == n)
    tap('YES');           check('YES sends G28 ' + axis, sent[-1] == (GCODE, 'G28 ' + axis))
n = len(sent); tap('HOME Z'); tap('NO')
check('NO on HOME Z sends nothing', len(sent) == n and ui.screen == 'homing')
tap('HOME Z');            check('HOME Z asks if the bed is empty', 'EMPTY' in ui.confirm[0])
tap('YES');               check('YES sends BED_CLEAR + G28 Z', sent[-1] == (GCODE, 'BED_CLEAR\nG28 Z'))
# a refused G-code shows Klipper's message, not the HTTP reason phrase
body = io.BytesIO(b'{"error": {"code": 400, "message": "Must home axis first: 0.000 0.000 0.000"}}')
err = urllib.error.HTTPError(S.API, 400, 'unknown', {}, body)
check('refusal shows the Klipper message', S.fail_text(err) == 'Must home axis first: 0.000 0.000 0.000')
tap('BACK');              check('BACK -> move screen', ui.screen == 'move')
tap('BACK')
# input shaping: sensor config switched by renaming files (in testkit's
# temp folder)
tap('MOVE'); tap('CALIBRATE')
if S.IS_1X:
    # SHAPER_CALIBRATE comes with the sensor's config, which only the DP200 has
    check('INPUT SHAPING is greyed out', greyed('INPUT SHAPING'))
    skip('input shaping page', 'no accelerometer config')
else:
    K.flag(S.ADXL_OFF)
    tap('INPUT SHAPING')
    check('MOVE -> CALIBRATE -> INPUT SHAPING', ui.screen == 'shaper')
    n = len(sent); tap('SENSOR ON')
    check('SENSOR ON asks to confirm', ui.confirm is not None and len(sent) == n)
    tap('YES')
    check('YES enables config + restarts', os.path.exists(S.ADXL_ON) and not os.path.exists(S.ADXL_OFF)
          and sent[-1] == ('/printer/restart', None))
    tap('TEST X'); tap('YES')
    check('TEST X sends SHAPER_CALIBRATE AXIS=X', sent[-1][1].endswith('SHAPER_CALIBRATE AXIS=X'))
    tap('TEST Y'); tap('YES')
    check('TEST Y sends SHAPER_CALIBRATE AXIS=Y', sent[-1][1].endswith('SHAPER_CALIBRATE AXIS=Y'))
    m = S.SHAPER_RE.findall('Recommended shaper_type_x = mzv, shaper_freq_x = 53.8 Hz')
    check('result line parsed', m == [('x', 'mzv', '53.8')])
    tap('SENSOR OFF'); tap('YES')
    check('SENSOR OFF disables config', os.path.exists(S.ADXL_OFF) and not os.path.exists(S.ADXL_ON))
    tap('BACK')
tap('BACK'); tap('BACK')
# CALIBRATE: paper tests, PID tune, saving - all through the stand-ins
# (post() records; manual_probe is faked; nothing moves or heats)
K.OBJECTS['manual_probe'] = {'is_active': True, 'z_position': 0.825}   # what ACCEPT reads
st0 = ui.st
ui.st = dict(st0)
tap('MOVE'); tap('CALIBRATE'); tap('Z HEIGHT')
check('Z HEIGHT asks if the bed is empty', ui.confirm is not None and 'EMPTY' in ui.confirm[0])
n = len(sent); tap('YES')
check('Z HEIGHT homes and starts the paper test',
      (GCODE, 'BED_CLEAR\nG28\n' + S.ZEND_MOVE + 'Z_ENDSTOP_CALIBRATE') in sent[n:] and ui.screen == 'papertest')
check('the head goes to the middle of this bed first', {'1X': 'G1 X114 Y100', '2X': 'T0 CLEAN=0\nG1 X114 Y100',
      '7X': 'G1 X195 Y195'}.get(K.MODEL, '') in S.ZEND_MOVE and bool(S.ZEND_MOVE) == S.IS_1X)
ui.st['manual_probe'] = {'is_active': True, 'z_position': 2.275}
tap('-0.1');              check('-0.1 sends TESTZ Z=-0.1', sent[-1] == (GCODE, 'TESTZ Z=-0.1'))
tap('ACCEPT')
check('ACCEPT sends ACCEPT', sent[-1] == (GCODE, 'ACCEPT') and ui.cal.get('done'))
ui.st['manual_probe'] = {'is_active': False}
tap('SAVE'); tap('YES')
check('SAVE sends SAVE_CONFIG', sent[-1] == (GCODE, 'SAVE_CONFIG') and ui.screen == 'calibrate')
if needs('PROBE OFFSET paper test', 'LV_PROBE_CALIBRATE'):
    tap('PROBE OFFSET'); tap('YES')
    check('PROBE OFFSET starts LV_PROBE_CALIBRATE', sent[-1] == (GCODE, 'BED_CLEAR\nLV_PROBE_CALIBRATE'))
    ui.st['manual_probe'] = {'is_active': True, 'z_position': 0.825}
    tap('ACCEPT')
    check('probe ACCEPT passes the height on',
          sent[-1] == (GCODE, 'ACCEPT\nLV_PROBE_CALIBRATE_SAVE Z=0.825'))
    tap('DISCARD');           check('DISCARD -> calibrate', ui.screen == 'calibrate' and not ui.cal)
else:
    check('PROBE OFFSET is greyed out', greyed('PROBE OFFSET'))
    ui.st['manual_probe'] = {'is_active': True, 'z_position': 0.825}
tap('Z HEIGHT'); tap('YES')
n = len(sent); tap('BACK')
check('BACK during a paper test sends ABORT', (GCODE, 'ABORT') in sent[n:]
      and ui.screen == 'calibrate')
ui.st['manual_probe'] = {'is_active': False}
NOZZLE = 'NOZZLE 1' if TWO else 'NOZZLE'
tap('PID TUNE'); tap(NOZZLE)
check('PID NOZZLE asks to confirm', ui.confirm is not None and '210' in ui.confirm[0])
tap('YES')
check('YES sends PID_CALIBRATE extruder 210',
      (GCODE, 'PID_CALIBRATE HEATER=extruder TARGET=210') in sent)
if TWO:
    tap('NOZZLE 2'); tap('YES')
    check('NOZZLE 2 tunes extruder1', sent[-1] == (GCODE, 'PID_CALIBRATE HEATER=extruder1 TARGET=210'))
else:
    skip('PID NOZZLE 2', 'one nozzle')
if S.NO_BED:
    check('no PID BED button', 'BED' not in labels)
else:
    tap('BED'); tap('YES')
    check('BED tunes heater_bed at 60', sent[-1] == (GCODE, 'PID_CALIBRATE HEATER=heater_bed TARGET=60'))
tap('SAVE'); tap('YES')
check('PID SAVE sends SAVE_CONFIG', sent[-1] == (GCODE, 'SAVE_CONFIG'))
ui.st['gcode_move'] = dict(st0['gcode_move'], homing_origin=[0.0, 0.0, 0.05, 0.0])
ui.screen = 'calibrate'
tap('SAVE Z OFFSET'); tap('YES')
check('SAVE Z OFFSET applies it and saves',
      sent[-1] == (GCODE, 'Z_OFFSET_APPLY_ENDSTOP\nSAVE_CONFIG'))
# HOME in the header (its label is the house icon: '' in the label map)
ui.screen = 'pid'
tap('');                  check('HOME from a deep page -> home', ui.screen == 'home')
find('LAMP');             check('no HOME button on the home page', '' not in labels)
ui.screen = 'calibrate'
tap('Z HEIGHT'); tap('YES')
ui.st['manual_probe'] = {'is_active': True, 'z_position': 2.0}
n = len(sent); tap('')
check('HOME during a paper test aborts it', (GCODE, 'ABORT') in sent[n:]
      and ui.screen == 'home')
K.OBJECTS['manual_probe'] = {'is_active': False, 'z_position': None}
ui.st = st0
ui.screen = 'home'
check('BACK x3 -> home', ui.screen == 'home')
# filament guide switch (shown when the config has FILAMENT_GUIDE)
saved_st = ui.st
vars0 = dict((saved_st.get('save_variables') or {}).get('variables') or {})
if needs('GUIDE switch', 'FILAMENT_GUIDE'):
    ui.st = dict(saved_st, save_variables={'variables': dict(vars0, filament_guide=0)})
    tap('FILAMENT'); n = len(sent); tap('GUIDE')
    check('GUIDE off -> asks first', ui.confirm is not None and len(sent) == n)
    tap('YES');           check('YES sends FILAMENT_GUIDE FITTED=1', sent[-1] == (GCODE, 'FILAMENT_GUIDE FITTED=1'))
    ui.st = dict(ui.st, save_variables={'variables': dict(vars0, filament_guide=1)})
    tap('GUIDE');         check('GUIDE on -> FITTED=0 at once',
                                ui.confirm is None and sent[-1] == (GCODE, 'FILAMENT_GUIDE FITTED=0'))
    ui.cmds.discard('FILAMENT_GUIDE')
    find('LOAD');         check('no FILAMENT_GUIDE macro -> no GUIDE button', 'GUIDE' not in labels)
    ui.cmds.add('FILAMENT_GUIDE')
    ui.st = saved_st
    tap('BACK')
else:
    ui.screen = 'filament'
    find('LOAD');         check('no FILAMENT_GUIDE macro -> no GUIDE button', 'GUIDE' not in labels)
    ui.screen = 'home'
tap('FILAMENT')
if needs('UNLOCK (cartridge latch)', 'CARTRIDGE_RELEASE'):
    tap('UNLOCK');        check('UNLOCK asks to confirm', ui.confirm is not None)
    tap('YES');           check('YES sends CARTRIDGE_RELEASE', sent[-1] == (GCODE, 'CARTRIDGE_RELEASE'))
else:
    check('UNLOCK is greyed out', greyed('UNLOCK'))
# filament dryer
if S.NO_BED:
    skip('filament dryer', 'no heated bed')
    check('DRYER is greyed out', greyed('DRYER'))
elif needs('filament dryer', 'FILAMENT_DRY'):
    tap('DRYER');                         check('FILAMENT -> DRYER', ui.screen == 'dryer')
    tap('PETG'); tap('6h'); n = len(sent); tap('START')
    check('START asks to confirm', ui.confirm is not None and len(sent) == n)
    tap('YES')
    check('YES sends FILAMENT_DRY PETG 65 C 6 h',
          sent[-1] == (GCODE, 'FILAMENT_DRY TEMP=65 HOURS=6 MATERIAL=PETG'))
    tap('ABS'); tap('START')
    check('80 C warns and adds FORCE=1', ui.confirm is not None and 'WARNING' in ui.confirm[0]
          and ui.confirm[1][1].endswith('FORCE=1'))
    n = len(sent); tap('NO');             check('NO sends nothing', len(sent) == n)
    saved_st = ui.st
    ui.st = dict(saved_st, **{'gcode_macro _DRY': {'active': 1, 'remaining': 100, 'total': 240, 'temp': 50,
                                                    'flipped': 1, 'sheet_max': 70}})
    tap('STOP DRYING'); tap('YES')
    check('running dryer: STOP DRYING sends FILAMENT_DRY_STOP', sent[-1] == (GCODE, 'FILAMENT_DRY_STOP'))
    ui.st = saved_st
    tap('BACK')
else:
    check('DRYER is greyed out', greyed('DRYER'))
# LOAD / UNLOAD: filament presets and a custom temperature (saved setting
# in testkit's temp folder)
check('still on the filament page', ui.screen == 'filament')

def yes(page):
    """YES to a LOAD or UNLOAD, then back to `page`: where the app is after
    it depends on whether the reply came before or after the running page."""
    tap('YES')
    ui.screen = page

tap('LOAD');                          check('LOAD -> filament choice', ui.screen == 'fil_mat')
n = len(sent); tap('PLA')
check('PLA asks to confirm', ui.confirm is not None and len(sent) == n)
yes('fil_mat');                           check('YES sends LOAD_FILAMENT TEMP=230 (PLA)',
                                            sent[-1] == (GCODE, 'LOAD_FILAMENT ' + HEAD + 'TEMP=230'))
tap('PETG'); yes('fil_mat');              check('PETG sends LOAD_FILAMENT TEMP=240',
                                            sent[-1] == (GCODE, 'LOAD_FILAMENT ' + HEAD + 'TEMP=240'))
tap('CUSTOM');                        check('CUSTOM -> temperature page', ui.screen == 'fil_custom')
t0 = ui.fil['temp']; tap('+10'); tap('-5')
check('+10 -5 changes the temperature', ui.fil['temp'] == t0 + 5)
for _ in range(12):
    tap('+10')
check('capped at the extruder limit', ui.fil['temp'] == S.FIL_MAX)
n = len(sent); tap('LOAD'); tap('NO')
check('custom LOAD asks first, NO sends nothing', len(sent) == n and ui.confirm is None)
tap('LOAD'); yes('fil_custom');            check('custom LOAD sends TEMP=260',
                                            sent[-1] == (GCODE, 'LOAD_FILAMENT %sTEMP=%d' % (HEAD, S.FIL_MAX)))
check('custom temperature saved', S.load_settings().get('fil_custom') == S.FIL_MAX)
tap('BACK'); tap('BACK');             check('BACK x2 -> filament', ui.screen == 'filament')
# not homed: LOAD homes only X/Y (never Z), so no bed question and no BED_CLEAR
ui.st['toolhead'] = dict(ui.st['toolhead'], homed_axes='')
tap('LOAD'); tap('PETG')
check('unhomed LOAD: no bed question', ui.confirm is not None and 'EMPTY' not in ui.confirm[0])
yes('fil_mat');                       check('YES sends LOAD_FILAMENT alone',
                                            sent[-1] == (GCODE, 'LOAD_FILAMENT ' + HEAD + 'TEMP=240'))
tap('CUSTOM'); tap('LOAD')
check('unhomed custom LOAD: no bed question', 'EMPTY' not in ui.confirm[0]
      and ui.confirm[1][1] == 'LOAD_FILAMENT %sTEMP=%d' % (HEAD, S.FIL_MAX))
tap('NO'); tap('BACK'); tap('BACK')
ui.st['toolhead'] = dict(ui.st['toolhead'], homed_axes='xyz')
tap('UNLOAD'); tap('ABS'); yes('fil_mat')
check('UNLOAD ABS sends UNLOAD_FILAMENT TEMP=250 MATERIAL=ABS',
      sent[-1] == (GCODE, 'UNLOAD_FILAMENT ' + HEAD + 'TEMP=250 MATERIAL=ABS'))
tap('BACK')
# the second head
if TWO:
    tap('NOZZLE 2'); tap('LOAD'); tap('PLA'); yes('filament')
    check('NOZZLE 2: LOAD sends HEAD=2', sent[-1] == (GCODE, 'LOAD_FILAMENT HEAD=2 TEMP=230'))
    tap('NOZZLE 1')
else:
    skip('LOAD with NOZZLE 2', 'one nozzle')
tap('BACK')
tap('PREHEAT')
if TWO:
    tap('BOTH')
tap('PLA');               check('PREHEAT PLA asks to confirm', ui.confirm is not None)
tap('YES')
want = 'M104 T0 S200\nM104 T1 S200' if TWO else 'M104 S200'
check('YES heats nozzle and bed (no bed: nozzle alone)',
      sent[-1] == (GCODE, want + ('' if S.NO_BED else '\nM140 S60')))
tap('BACK')
tap('MOVE'); tap('JOG');  check('MOVE -> JOG', ui.screen == 'jog')
if TWO:
    tap('NOZZLE 2'); tap('10'); tap('X +')
    check('JOG X moves the picked head', sent[-1] == (GCODE, 'JOG AXIS=X D=10 HEAD=2'))
    tap('NOZZLE 1'); tap('Y -')
    check('JOG Y names no head', sent[-1] == (GCODE, 'JOG AXIS=Y D=-10'))
else:
    tap('10'); tap('X +'); check('JOG X +10', sent[-1] == (GCODE, 'JOG AXIS=X D=10'))
tap('BACK')
tap('CLEAN')
if TWO:
    side = {'2X': 'right', '7X': 'left'}[K.MODEL]      # stock's nozzle 1 (T0)
    tap('NOZZLE 1');      check('CLEAN asks, with the right side of the head',
                                ui.confirm is not None and 'nozzle 1 (the %s head)' % side in ui.confirm[0])
    tap('YES');           check('YES sends CLEAN_NOZZLE HEAD=1', sent[-1] == (GCODE, 'CLEAN_NOZZLE HEAD=1'))
    tap('BACK')
else:
    tap('YES');           check('CLEAN sends CLEAN_NOZZLE', sent[-1] == (GCODE, 'CLEAN_NOZZLE'))
tap('MOTORS OFF')
check('MOTORS OFF: the config\'s macro where there is one',
      sent[-1] == (GCODE, 'MOTORS_OFF' if K.has('MOTORS_OFF') else 'M84'))
tap('BACK');              check('MOVE BACK -> home', ui.screen == 'home')
# STOP: a short tap must NOT stop, a 1 s hold must
tap('STOP');              check('short STOP tap ignored', all(p != '/printer/emergency_stop' for p, _ in sent))
box = find('STOP'); u, v = (box[0] + box[2]) // 2, (box[1] + box[3]) // 2
t0 = time.time()
while time.time() - t0 < 1.3:
    # like the real panel: frames every 50 ms (a gap > 0.3 s counts as lifted),
    # input handled each frame, a full redraw only now and then
    touch.frame(u, v)
    for ev in touch.poll():
        ui.on_touch(ev)
    ui.check_hold()
    time.sleep(0.05)
touch.lift(); step()
check('STOP held 1 s -> emergency_stop', ('/printer/emergency_stop', None) in sent)
# dim + wake: first tap only wakes
ui.last_touch = time.time() - S.DIM_AFTER - 5
check('dims when idle', bool(ui.dimmed()))
_ps = ui.st['print_stats']
ui.st['print_stats'] = dict(_ps, state='printing')
ui.last_touch = time.time() - S.DIM_AFTER - 5
check('never dims while printing', not ui.dimmed())
ui.st['print_stats'] = dict(_ps, state='complete')
check('the print has just ended: still lit', not ui.dimmed())
ui.last_touch -= S.DIM_AFTER + 5
check('  and dims when the time is over after it', bool(ui.dimmed()))
ui.st['print_stats'] = _ps
if 'extruder1' in ui.st:
    _e1 = ui.st['extruder1']
    ui.st['extruder1'] = dict(_e1, target=200)
    check('nozzle 2 alone is heating: lit', not ui.dimmed())
    ui.st['extruder1'] = _e1
ui.last_touch = time.time() - S.DIM_AFTER - 5
n = len(sent)
box = find('LAMP') if not ui.dimmed() else labels['LAMP'][0]
ui.last_touch = time.time() - S.DIM_AFTER - 5
for _ in range(4):
    touch.frame((box[0] + box[2]) // 2, (box[1] + box[3]) // 2)
step(); touch.lift(); step(); K.settle(); step()
check('wake tap sends nothing', len(sent) == n and not ui.dimmed())

# Bed level page: PROBE asks first (bed empty), YES confirms and meshes 4x4
ui.screen, ui.confirm = 'move', None
if K.has('BED_MESH_CALIBRATE'):
    tap('BED LEVEL');     check('MOVE -> BED LEVEL page', ui.screen == 'bedlevel')
    n = len(sent)
    tap('PROBE');         check('PROBE asks to confirm', ui.confirm is not None and len(sent) == n)
    tap('NO');            check('NO probes nothing', ui.confirm is None and len(sent) == n)
    tap('PROBE'); tap('YES')
    check('YES: BED_CLEAR + 4x4 mesh', len(sent) > n and sent[-1][1].startswith('BED_CLEAR\n')
          and 'PROBE_COUNT=4,4' in sent[-1][1])
    check('the bed is heated first only where there is one', ('M190' in sent[-1][1]) == (not S.NO_BED))
    check('the result page shows the mesh', ui.bl['mode'] == 'result' and ui.bl['mesh'] is not None)
    ui.bl['mode'] = 'start'
    skip('bed level by touches', 'probes a mesh')
elif K.has('BED_LEVEL'):
    skip('bed level by mesh', 'touches three points')
    K.OBJECTS['gcode_macro _LEVEL'].update(back=1.0, fl=1.4, fr=1.02, click=0.19, ok=0.05, cw_raises=1)
    tap('BED LEVEL');     check('MOVE -> BED LEVEL page', ui.screen == 'bedlevel')
    n = len(sent)
    tap('MEASURE');       check('MEASURE asks to confirm', ui.confirm is not None and 'EMPTY' in ui.confirm[0]
                                and len(sent) == n)
    tap('NO');            check('NO touches nothing', ui.confirm is None and len(sent) == n)
    tap('MEASURE'); tap('YES')
    check('YES: BED_CLEAR + BED_LEVEL', sent[n:] == [(GCODE, 'BED_CLEAR\nBED_LEVEL SCRUB=0')])
    check('the result: which wheel, how far', ui.lv['mode'] == 'result'
          and ui.lv_advice(ui.lv['res'], 'fl')[0] == '2 clicks counter-clockwise'
          and ui.lv_advice(ui.lv['res'], 'fr')[0] == 'OK')
    ui.lv['mode'] = 'start'
else:
    skip('bed level page', 'neither a mesh nor BED_LEVEL in its config')
    check('BED LEVEL is greyed out', greyed('BED LEVEL'))
ui.screen = 'home'

# Bed-empty dialog: shown while BED_CLEAR.asking, YES / NO answer it
ui.screen, ui.confirm = 'home', None
ui.st = dict(ui.st, **{'gcode_macro BED_CLEAR': {'ok': 0, 'asking': 1}})
ui.bed_answered = 0.0                 # (a bed answer given in the last 5 s keeps it away)
ui.render()
check('bed-empty dialog pops up', ui.confirm is not None and 'EMPTY' in ui.confirm[0])
tap('YES');                check('YES sends BED_CLEAR', sent[-1][1] == 'BED_CLEAR' and ui.confirm is None)
ui.render();               check('no re-pop while status lags', ui.confirm is None)
ui.bed_answered = 0.0
tap('NO');                 check('NO sends BED_CLEAR CANCEL=1', sent[-1][1] == 'BED_CLEAR CANCEL=1')
ui.st = dict(ui.st, **{'gcode_macro BED_CLEAR': {'ok': 0, 'asking': 1}})
ui.bed_answered = 0.0; ui.confirm = None
ui.render();               check('bed dialog up again while asking', ui.confirm is not None)
ui.st = dict(ui.st, **{'gcode_macro BED_CLEAR': {'ok': 1, 'asking': 0}})
ui.render();               check('answered in Mainsail: the dialog closes', ui.confirm is None)
ui.st = dict(ui.st, **{'gcode_macro BED_CLEAR': {'ok': 0, 'asking': 0}})
ui.confirm = None

# cancel one object during a print (exclude_object)
saved = ui.st
ps = dict(ui.st['print_stats'], state='printing', filename='three.gcode')
ui.st = dict(ui.st, print_stats=ps, exclude_object={
    'objects': [{'name': 'CUBE_A'}, {'name': 'CUBE_B'}, {'name': 'CUBE_C'}],
    'excluded_objects': [], 'current_object': 'CUBE_B'})
ui.screen = 'home'; ui.render()
check('a print shows the print page', ui.screen == 'print')
tap('OBJECTS');            check('OBJECTS -> objects page', ui.screen == 'objects')
n = len(sent); tap('CUBE_A')
check('an object asks to confirm', ui.confirm is not None and 'CUBE_A' in ui.confirm[0] and len(sent) == n)
tap('YES');                check('YES sends EXCLUDE_OBJECT', sent[-1] == (GCODE, 'EXCLUDE_OBJECT NAME=CUBE_A'))
ui.st['exclude_object'] = dict(ui.st['exclude_object'], excluded_objects=['CUBE_A', 'CUBE_B'])
ui.render(); n = len(sent); tap('CUBE_A'); tap('CUBE_C')
check('skipped and last objects: no action', ui.confirm is None and len(sent) == n)
tap('BACK');               check('objects BACK -> print', ui.screen == 'print')
ui.st['exclude_object'] = {'objects': [{'name': 'ONLY'}], 'excluded_objects': []}
labels.clear(); ui.render(); check('one object: no OBJECTS button', 'OBJECTS' not in labels)
ui.screen = 'objects'; ui.st = saved; ui.render()
check('print over: objects page -> home', ui.screen == 'home')

# Panel: partial updates must equal a full redraw
def fb_file(pages):
    f = tempfile.NamedTemporaryFile(delete=False, dir=K.TMP)
    f.write(b'\0' * S.FB_W * S.FB_H * S.FB_BYTES * pages); f.close()
    return f.name

name = fb_file(2)
p = S.Panel(name)
a = ui.frame(); p.show(a)
ui.screen = 'move'; b = ui.frame(); p.show(b)
full = S.rgb565(b if S.LANDSCAPE else b.transpose(Image.Transpose.ROTATE_270))
data = open(name, 'rb').read()
check('a frame has %d bytes per pixel' % S.FB_BYTES, len(full) == S.FB_W * S.FB_H * S.FB_BYTES)
# (the bytes themselves: the panels' own formats, not what rgb565() says)
want = {2: b'\x00\xf8' b'\xe0\x07' b'\x1f\x00', 3: b'\xff\0\0' b'\0\xff\0' b'\0\0\xff'}[S.FB_BYTES]
got = b''.join(S.rgb565(Image.new('RGB', (1, 1), c)) for c in ((255, 0, 0), (0, 255, 0), (0, 0, 255)))
check('red, green and blue as the panel takes them', got == want, got)
check('partial fb update == full image (page 0)', data[:len(full)] == full)
check('partial fb update == full image (page 1)', data[len(full):] == full)

# Mainline simplefb has one page: nothing may be written past it
name = fb_file(1)
p = S.Panel(name)
check('one-page fb: one page', p.pages == (0,))
p.show(a); p.show(b)
data = open(name, 'rb').read()
check('one-page fb: size unchanged', len(data) == S.FB_W * S.FB_H * S.FB_BYTES)
check('one-page fb: image correct', data == full)
K.finish()
