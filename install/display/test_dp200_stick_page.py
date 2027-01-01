"""Offline test of SYSTEM -> UPDATE on our run-from-USB stick, and of the
mark that says a new version has come up. stick_update.py is played by a
stub (its own tests: install/x1/usb/test_stick_update.py).
    python3 test_dp200_stick_page.py [--board NAME] [--png DIR]"""
import json, os, sys, time
import testkit as K
from testkit import S, check, labels

T = K.TMP
SCENE, CALLS = os.path.join(T, 'scene.json'), os.path.join(T, 'calls')
with open(S.STICK_TOOL, 'w') as f:
    f.write('''import json, sys, time
s = json.load(open(%r)); a = sys.argv[1:]
open(%r, 'a').write(' '.join(a) + '\\n')
if a[0] in ('status', 'check'):
    r = s.get(a[0])
    print(r if isinstance(r, str) else json.dumps(r)); sys.exit(1 if isinstance(r, str) else 0)
if a[0] == 'install':
    print('progress 37 Writing', flush=True); time.sleep(0.6)
print(s['job']); sys.exit(1 if s['job'].startswith('error') else 0)
''' % (SCENE, CALLS))


def calls():
    try:
        return open(CALLS).read().split('\n')[:-1]
    except OSError:
        return []


OLD = {'seq': 0, 'state': 'good', 'tries': 0, 'version': '2027.01.01', 'build': 202701010000}
NEW = {'seq': 1, 'state': 'new', 'tries': 0, 'version': '2027.02.01', 'build': 202702010000}
FILE = {'name': 'klipper_stick_update_2027.02.01.tar', 'version': '2027.02.01', 'build': 202702010000}
PNG = sys.argv[sys.argv.index('--png') + 1] if '--png' in sys.argv else None
shots = 0


def status(me=OLD, other=None, file=None, problem=None):
    return dict(me, slot=2, other=other, file=file, problem=problem)


def page(st, net=None, job='done ok', press='UPDATE'):
    """A fresh app, SYSTEM -> UPDATE opened with this stick."""
    global shots
    json.dump({'status': st, 'check': net, 'job': job}, open(SCENE, 'w'))
    ui = K.new_ui()
    ui.screen = 'system'
    ui.run(('upd_open',))
    K.settle()
    return ui


def draw(ui):
    global shots
    labels.clear()
    texts.clear()
    im = ui.render()
    if PNG:
        shots += 1
        im.save(os.path.join(PNG, 'stick_%s_%d.png' % (K.BOARD, shots)))
    return set(labels)


texts = []
_text = S.ImageDraw.ImageDraw.text


def _spy(self, xy, text, *a, **k):
    texts.append(str(text))
    return _text(self, xy, text, *a, **k)


S.ImageDraw.ImageDraw.text = _spy


def drawn():
    return ' '.join(texts)


def green():
    return [l for l in labels if K.colours[l] == S.C_ON]


def press(ui, label, answer='yes'):
    draw(ui)
    act = labels[label][1]
    if act[0] == 'confirm':
        act = act[2]
    ui.run(act)


# ---- not on a stick: as before, the tool is never run
ui = page(status())
check('not on a stick: nothing about one', not {'INSTALL', 'GO BACK', 'RESTART'} & draw(ui) and ui.su['st'] == {} and calls() == [])
ui.su['at'] = -100
ui.su_tick()
check('not on a stick: no mark', calls() == [] and ui.su['good'])

K.flag(S.STICK_SLOT)
# ---- what the page offers
ui = page(status())
check('on a stick: version read, nothing to install', ui.su['st']['version'] == '2027.01.01' and not {'INSTALL', 'GO BACK', 'RESTART'} & draw(ui))
ui = page(status(file=FILE))
b = draw(ui)
check('a file on the stick: INSTALL', 'INSTALL' in b and labels['INSTALL'][1][2] == ('upd_stick', 'stick'))
check('  the page says which button, and only that one is green', 'Press INSTALL' in drawn() and '2027.02.01 is on the stick' in drawn() and green() == ['INSTALL'])
check('it asks first, and says what not to do', labels['INSTALL'][1][0] == 'confirm' and 'pull the stick' in labels['INSTALL'][1][1])
check('  an update file that does not say which Mainsail it has', 'its own Mainsail' in drawn())
ui.su['st']['file'] = dict(FILE, mainsail='v2.20.0')
draw(ui)
check('  one that does', 'and Mainsail v2.20.0.' in drawn())
NEWMS = {'mainsail': 'v1', 'mainsail_new': 'v2', 'klipper': 'v0.14.0-sindoh-1-8-g7d2202c22-and-more', 'moonraker': '-'}
ui.upd = dict(NEWMS)
draw(ui)
check('  a newer Mainsail is not offered beside it', green() == ['INSTALL'] and 'UPDATE' not in labels and 'latest' not in drawn())
ui.su['st'] = status(other=NEW)
draw(ui)
check('  nor while the new system waits for the restart', 'UPDATE' not in labels and 'Switch the printer off and on' in drawn() and len(green()) <= 1)
ui.su['st'] = status()
draw(ui)
check('only a newer Mainsail: UPDATE, and the page says so', green() == ['UPDATE'] and 'Press UPDATE' in drawn())
check('a long version stays on the page', 'v0.14.0' in drawn() and NEWMS['klipper'] not in drawn())
ui = page(status(me=NEW, other=OLD, file=FILE))
check('the file of the version that runs: not offered again', 'INSTALL' not in draw(ui))
ui = page(status(), net=dict(FILE, url='u'))
check('a published version is not known before CHECK NOW', 'INSTALL' not in draw(ui))
press(ui, 'CHECK NOW')
K.settle()
check('CHECK NOW asks for it: INSTALL, by download', 'INSTALL' in draw(ui) and labels['INSTALL'][1][2] == ('upd_stick', 'net') and 'check' in calls())
ui = page(status(me=NEW), net=dict(OLD, url='u'))
press(ui, 'CHECK NOW')
K.settle()
check('an older published version: not offered', 'INSTALL' not in draw(ui))
ui = page(status(), net='error no answer from GitHub (x)')
n = len(K.sent)
press(ui, 'CHECK NOW')
K.settle()
draw(ui)
check('no answer from GitHub: said on the page, and Mainsail is still asked for', 'GitHub' in drawn() and len(K.sent) > n)
def offered(running, other, file, net):
    v = lambda n: {'seq': 1, 'state': 'good', 'tries': 0, 'version': 'v%d' % n, 'build': n}
    ui = K.new_ui()
    ui.su['st'] = dict(v(running), other=other and v(other), file=file and v(file))
    ui.su['net'] = net and v(net)
    return ui.su_offer()


check('an old file left on the stick is not offered', offered(4, 3, 2, None) is None)
check('  and does not hide a newer published one', offered(4, 3, 2, 5) == ('net', 'v5'))
check('the newer of file and published', offered(4, 3, 5, 6) == ('net', 'v6') and offered(4, 3, 6, 5) == ('stick', 'v6') and offered(4, None, 5, 5) == ('stick', 'v5'))
check('a published version that was given up is not offered again', offered(4, 5, None, 5) is None)
ui = page(status(other=dict(OLD, version='2026.12.30')))
check('an older one in the other place: GO BACK', 'GO BACK' in draw(ui) and labels['GO BACK'][1][0] == 'confirm' and labels['GO BACK'][1][2] == ('upd_stick', 'back'))
ui = page(status(other=dict(NEW, tries=3)))
b = draw(ui)
check('one that did not start: TRY AGAIN, no RESTART', 'TRY AGAIN' in b and not {'GO BACK', 'RESTART'} & b)
ui = page(status(problem='could not read the stick: x'))
check('a stick that cannot be read: the page still opens', 'CHECK NOW' in draw(ui))

# ---- installing
ui = page(status(file=FILE), job='done version 2027.02.01 is installed')
press(ui, 'INSTALL')
t0 = time.time()
while time.time() - t0 < 5 and not (ui.busy and '37%' in ui.busy):
    time.sleep(0.02)
check('progress is shown', ui.busy == 'Stick: writing, 37%')
draw(ui)
json.dump({'status': status(other=NEW), 'check': None, 'job': 'done ok'}, open(SCENE, 'w'))
K.settle()
b = draw(ui)
check('installed: STAY, and RESTART where this app can restart', calls()[-2:] == ['install stick', 'status'] and 'STAY' in b and ('RESTART' in b) == (not S.IS_1X) and not {'INSTALL', 'GO BACK'} & b)
press(ui, 'STAY')
K.settle()
check('STAY keeps this version', calls()[-2] == 'stay')
K.flag(S.POWER_OK)
press(ui, 'RESTART')
check('RESTART opens the power page', ui.screen == 'power')
draw(ui)
check('the power page does not send a stick back to Sindoh', 'has to be started' not in drawn() and 'Sindoh' not in str(labels['REBOOT'][1]))
K.flag(S.POWER_OK, False)

# ---- Klipper not ready, or nothing to read from it: the way back is there
for what in ('error', 'none'):
    ui = page(status(other=dict(OLD, version='2026.12.30')))
    ui.screen = 'home'
    if what == 'error':
        ui.st['webhooks'] = {'state': 'error', 'state_message': 'Option x is not valid'}
    else:
        ui.st = None
    check('Klipper %s: UPDATE is on the page' % what, 'UPDATE' in draw(ui))
    press(ui, 'UPDATE')
    K.settle()
    b = draw(ui)
    check('  it opens, with GO BACK and BACK', ui.screen == 'update' and {'GO BACK', 'BACK', 'CHECK NOW'} <= b)
    check('  BACK returns', labels['BACK'][1] == ('screen', 'home'))
K.flag(S.STICK_SLOT, False)
ui = K.new_ui()
ui.st['webhooks'] = {'state': 'error', 'state_message': 'x'}
check('not on a stick: the error page is as before', 'UPDATE' not in draw(ui))
ui.screen = 'update'
draw(ui)
check('  and so is UPDATE then, without a BACK', 'CHECK NOW' not in labels and 'BACK' not in labels)
K.flag(S.STICK_SLOT)
ui = page(status(file=FILE), job='error not now: a print is running')
press(ui, 'INSTALL')
K.settle()
draw(ui)
check('a refusal is shown in full, and the state is read again', 'Not now: a print is running' in drawn() and ui.busy is None and calls()[-1] == 'status')
ui.msg = None
draw(ui)
check('  and it stays there', 'Not now: a print is running' in drawn())
ui.run(('upd_open',))
K.settle()
draw(ui)
check('  until the page is opened again', 'Not now' not in drawn())
ui = page(status(other=dict(OLD, version='2026.12.30')))
draw(ui)
check('GO BACK: settings stay', 'Your settings stay' in labels['GO BACK'][1][1])
ui = page(dict(status(other=dict(OLD, version='2026.12.30')), lost=True))
draw(ui)
check('GO BACK with the settings in this version: says they do not', 'empty settings' in labels['GO BACK'][1][1])
# a print that starts while the page is open gets its page and the bed question
ui = page(status())
draw(ui)
ui.st['print_stats'] = dict(ui.st['print_stats'], state='printing', filename='a.gcode')
draw(ui)
check('a print starts: the print page comes up', ui.screen == 'print')
ui = page(status(file=FILE, other=dict(OLD, version='2026.12.30')))
ui.st['print_stats'] = dict(ui.st['print_stats'], state='printing')
check('while printing: no INSTALL, no GO BACK', not {'INSTALL', 'GO BACK'} & draw(ui))

# ---- the mark
def tick(ui):
    ui.su['at'] = time.monotonic() - 11
    ui.su_tick()
    for _ in range(300):
        if not ui.su['busy']:
            break
        time.sleep(0.01)


def slot(state):
    open(S.STICK_SLOT, 'w').write('seq=1\nstate=%s\ntries=1\n' % state)


slot('new')
json.dump({'job': 'done version x is good'}, open(SCENE, 'w'))
info = {'state': 'startup'}
_get = S.get
S.get = lambda p: info if p == '/printer/info' else _get(p)
ui = K.new_ui()
n = len(calls())
tick(ui)
check('a new version, Klipper not ready: no mark', len(calls()) == n and not ui.su['good'])
info['state'] = 'ready'
ui.st = None
tick(ui)
check('Klipper ready, also with a look-only config: marked good, once', calls()[n:] == ['good'] and ui.su['good'])
tick(ui)
check('not again', calls()[n:] == ['good'])
slot('good')
ui = K.new_ui()
tick(ui)
check('a version known to be good: nothing to do', calls()[n:] == ['good'] and ui.su['good'])
slot('new')
json.dump({'job': 'error x'}, open(SCENE, 'w'))
ui = K.new_ui()
tick(ui)
check('the mark failed: tried again later', not ui.su['good'])
K.finish()
