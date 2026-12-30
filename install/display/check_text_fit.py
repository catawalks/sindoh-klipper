"""Render every page of dp200_screen.py off-screen and report text that
runs past the panel's edges, and buttons that overlap. Nothing is sent to
a printer (testkit.py).
    python3 check_text_fit.py [--board DP200|DP201|1X_r1|TOC|H_r1]"""
import time
from PIL import ImageDraw
import testkit as K
from testkit import S

bad = []
_text = ImageDraw.ImageDraw.text


def text(self, xy, txt, *a, **k):
    f = k.get('font')
    anchor = k.get('anchor')
    try:
        x0, y0, x1, y1 = self.textbbox(xy, str(txt), font=f, anchor=anchor)
    except Exception:
        x0 = y0 = x1 = y1 = 0
    if txt and (x0 < -1 or x1 > S.PW + 1 or y1 > S.PH + 1):
        bad.append((CUR, str(txt)[:70], int(x0), int(x1), int(y1)))
    return _text(self, xy, txt, *a, **k)


ImageDraw.ImageDraw.text = text

ui = K.new_ui()
ui.info = S.system_info(ui.ip)
pages = sorted(n[5:] for n in dir(S.UI) if n.startswith('page_'))
# (preheat2 is no screen of its own: page_preheat draws it on a two-head printer)
skip = {'console', 'key_held', 'powering', 'preheat2'}
CUR = ''


def page(what, screen):
    """Render a page and note what does not fit."""
    global CUR
    CUR, ui.screen, ui.last_touch = what, screen, time.time()
    ui.last_pstate = ui.st['print_stats']['state']
    try:
        ui.render()
    except Exception as e:
        bad.append((CUR, 'RENDER FAILED: %r' % e, 0, 0, 0))
        return
    if ui.screen != screen:
        bad.append((CUR, 'shows the page %s instead' % ui.screen, 0, 0, 0))
    boxes = [b for b, a in ui.buttons]
    for i, p in enumerate(boxes):
        for q in boxes[:i]:
            if p[0] < q[2] and q[0] < p[2] and p[1] < q[3] and q[1] < p[3]:
                bad.append((CUR, 'buttons overlap', int(p[0]), int(q[0]), int(p[1])))


idle, printing = ui.st, dict(ui.st, print_stats=dict(ui.st['print_stats'], state='printing', filename='part.gcode',
                                                     print_duration=40000.0),
                             virtual_sdcard=dict(ui.st['virtual_sdcard'], progress=0.3, file_position=30000,
                                                 file_size=102000))
seen = 0
for name in pages:
    if name in skip:
        continue
    seen += 1
    # these two are left at once without a print
    ui.st = printing if name in ('print', 'objects') else idle
    for second in ((False, True) if name in ('key_off', 'timezone') else (False,)):
        if name == 'timezone':           # the region list, then America's cities
            ui.tz = {'region': 'America' if second else None, 'page': 0,
                     'cities': S.tz_cities('America') if second else []}
        ui.key_estop = second
        ui.key_off_at = time.time() + S.KEY_CANCEL_1X if name == 'key_off' else 0.0
        page(name + (' (second form)' if second else ''), name)
        ui.key_off_at = 0.0
ui.st = idle

# pages in the states a running or finished job leaves them in
ui.cal = {'pid_done': ['extruder'] + ['extruder1'] * S.two_heads(idle) + ['heater_bed'] * (not S.NO_BED)}
page('pid (all tuned)', 'pid')
ui.cal = {'mode': 'zend'}
ui.st = dict(idle, manual_probe={'is_active': True, 'z_position': 12.345})
page('papertest (running)', 'papertest')
ui.cal = {'mode': 'zend', 'done': True, 'z': 12.345}
page('papertest (accepted)', 'papertest')
ui.cal = {}
ui.st = dict(idle, gcode_move=dict(idle['gcode_move'], homing_origin=[0, 0, -0.125, 0]))
page('calibrate (with a Z offset)', 'calibrate')
ui.st = dict(idle, toolhead=dict(idle['toolhead'], homed_axes='xyz', position=[210.5, 190.5, 180.5, 0]))
page('jog (homed)', 'jog')
ui.st = dict(idle, print_stats=printing['print_stats'])
ui.st['print_stats'] = dict(ui.st['print_stats'], state='paused')
page('home (paused)', 'home')
page('print (paused)', 'print')
page('power (paused)', 'power')
ui.st = dict(idle)
if K.has('BED_LEVEL'):
    ui.lv.update(mode='running')
    page('bedlevel (touching)', 'bedlevel')
    ui.lv.update(mode='result', res={'back': 1.0, 'fl': 3.4, 'fr': -1.4, 'click': 0.19, 'ok': 0.05, 'h2': 1.4})
    page('bedlevel (touched)', 'bedlevel')
    ui.lv.update(mode='start')
if K.has('BED_MESH_CALIBRATE'):
    ui.bl.update(mode='probing')
    page('bedlevel (probing)', 'bedlevel')
    ui.bl.update(mode='result', xs=[18, 80, 142, 204], ys=[5, 60, 115, 170],
                 mesh=[[-0.9 + 0.2 * c + 0.4 * r for c in range(4)] for r in range(4)])
    page('bedlevel (probed)', 'bedlevel')
    ui.bl.update(mode='start')
if K.has('FILAMENT_DRY') and not S.NO_BED:
    ui.st = dict(idle, **{'gcode_macro _DRY': {'active': 1, 'remaining': 300, 'total': 480, 'temp': 85,
                                               'flipped': 1, 'sheet_max': 70}})
    page('dryer (running)', 'dryer')
    page('home (drying)', 'home')
    ui.st = idle
ui.upd = {'mainsail': 'v2.14.0', 'mainsail_new': 'v2.15.0', 'klipper': 'v0.13.0-321-g0123456', 'moonraker': 'v0.9.3-12'}
page('update (newer)', 'update')
if not S.IS_1X:
    K.flag(S.ADXL_ON)
    ui.shp['res'] = {'x': '3hump_ei @ 153.8 Hz', 'y': '3hump_ei @ 153.8 Hz'}
    page('shaper (measured)', 'shaper')
ui.confirm = ('Is the bed EMPTY?', ('cancel',))
page('a question', 'home')
K.check('%d pages: text and buttons fit' % seen, not bad)
for what, txt, x0, x1, y1 in bad:
    print('  %-28s x %d..%d (panel %d) y to %d: %r' % (what, x0, x1, S.PW, y1, txt))
K.finish()
