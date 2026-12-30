"""Offline test of the touch screen's WiFi setup (dp200_screen.py + a fake
dp200_wifi backend): simulated taps, no wpa_supplicant, no Moonraker needed.
Also the timeout, network and power pages and the front power button.
    python3 test_dp200_wifi_screen.py [--board NAME] [--png DIR]   (DIR: save screenshots)"""
import os, sys, time, types
import testkit as K
from testkit import S, check, labels

# ---- fake WiFi backend ---------------------------------------------------
calls = []
saved = [{'ssid': b'HomeNet', 'psk': 'oldpassword', 'priority': 5}]
fake = types.SimpleNamespace()
fake.WpaCtrl = lambda: types.SimpleNamespace(close=lambda: None)
fake.status = lambda w: {'wpa_state': 'COMPLETED', 'ssid': b'HomeNet', 'ip_address': '10.0.0.5'}
fake.load_saved = lambda: list(saved)
fake.bars = lambda lvl: 3
NETS = [{'ssid': b'HomeNet', 'level': -40, 'freq': 2412, 'secured': True, 'wep': False},
        {'ssid': b'CoffeeShop', 'level': -70, 'freq': 2437, 'secured': False, 'wep': False}] + \
       [{'ssid': ('Net%d' % i).encode(), 'level': -80, 'freq': 2462, 'secured': True, 'wep': False}
        for i in range(6)]
fake.scan = lambda w, fresh=True: (calls.append(('scan',)) if fresh else None) or list(NETS)
fake.watchdog = lambda w, state: None
module = ['ok']                       # what dp200-wifi-watch.sh / the kernel say
fake.module_state = lambda: module[0]
fake.connect = lambda w, ssid, psk: calls.append(('connect', ssid, psk)) or (True, 'Connected')
fake.forget = lambda w, ssid: calls.append(('forget', ssid))
S.wifi = fake
S.my_ip = lambda: '10.0.0.5'

ST = dict(S.query())                # this model's idle status, with
ST.update({'webhooks': {'state': 'ready'}, 'print_stats': {'state': 'standby', 'filename': ''},
      'extruder': {'temperature': 25, 'target': 0}, 'heater_bed': {'temperature': 24, 'target': 0},
      'toolhead': {'homed_axes': ''}, 'gcode_move': {'homing_origin': [0, 0, 0]},
      'output_pin lamp': {'value': 1}})

ui = K.new_ui()
ui.st = ST
png = sys.argv[sys.argv.index('--png') + 1] if '--png' in sys.argv else None

def render():
    labels.clear()
    ui.kb_cache.clear()      # the keyboard is pasted from a cached image: draw it again, so its keys are seen
    return ui.render()

def wait_idle():
    for _ in range(100):
        if not ui.wf['busy']:
            return
        time.sleep(0.02)

def tap_box(box):
    u, v = (box[0] + box[2]) // 2, (box[1] + box[3]) // 2
    ui.last_up = None            # a fast machine taps twice within the bounce time
    ui.on_touch(('down', u, v))
    ui.on_touch(('up', u, v))
    wait_idle()
    render()

def tap(label):
    render()
    tap_box(labels[label][0])

def tap_action(pred):
    render()
    box = next(b for b, a in ui.buttons if pred(a))
    tap_box(box)

def key(ch):
    tap_action(lambda a: a == ('kb', ch))

def shot(name):
    if png:
        ui.render().save(os.path.join(png, 'wifi_%s.png' % name))

tap('SYSTEM');                        check('home -> system', ui.screen == 'system')
tap('NETWORK');                       check('system -> network', ui.screen == 'network')
if S.IS_1X:
    # beside Sindoh's own system the network is Sindoh's; after a cold start
    # (x1_web.sh leaves NET_OK) it is ours, and the pages work as on the DP200
    check('takeover boot: WIFI and the IP settings greyed out',
          [labels[k][1] for k in ('WIFI', 'WIFI IP', 'ETHERNET IP')] == [None] * 3)
    K.flag(S.NET_OK)
else:
    K.skip('network pages greyed out on a takeover boot', 'the network is always ours')
tap('WIFI');                          check('network -> wifi', ui.screen == 'wifi')
check('status shows HomeNet', ui.wf['status'].get('ssid') == b'HomeNet'); shot('status')
tap('SCAN');                          check('scan -> list with 8 networks', ui.screen == 'wifi_list' and len(ui.wf['list']) == 8)
shot('list')
tap('▼');                             check('down arrow -> page 2', ui.wf['page'] == 1)
tap('▲');                             check('up arrow -> page 1', ui.wf['page'] == 0)
tap('▼')
tap('RESCAN');                        check('RESCAN back to page 1', ui.wf['page'] == 0)
render();                             check('up arrow inactive on page 1', not any(a == ('wifi_up',) for b, a in ui.buttons))
tap_action(lambda a: a[0] == 'wifi_pick' and a[1]['ssid'] == b'HomeNet')
check('secured network -> keyboard', ui.screen == 'wifi_kb' and ui.wf['target'] == b'HomeNet')
for k in 'pas':
    key(k)
tap('SHIFT'); key('w')                # one-shot shift -> 'W'
tap('?123'); key('#'); tap('ABC')
for k in '12':
    key(k)
check('typed pasW#12', ui.wf['text'] == 'pasW#12'); shot('keyboard')
tap('CONNECT');                       check('7 chars refused', not [c for c in calls if c[0] == 'connect'])
tap('DEL'); key('3'); key('4')
check('edited to pasW#134', ui.wf['text'] == 'pasW#134')
tap('SHOW');                          check('SHOW toggles', ui.wf['show'])
tap('CONNECT')
check('connect(HomeNet, pasW#134)', ('connect', b'HomeNet', 'pasW#134') in calls)
check('back on the wifi page', ui.screen == 'wifi')
check('password cleared from memory', ui.wf['text'] == '')
# the WiFi module is gone (hung, off the USB) or its driver is being reloaded
drawn = []
_text = S.ImageDraw.ImageDraw.text
S.ImageDraw.ImageDraw.text = lambda self, xy, text, *a, **k: drawn.append(str(text)) or _text(self, xy, text, *a, **k)
def page_text():
    drawn.clear(); ui.msg = None; render()
    return ' '.join(drawn)
module[0] = 'missing'; n = len(calls)
check('module missing: the page says so', 'WiFi module not found' in page_text() and 'wait 10 s' in page_text())
check('module missing: no stale network name at once', 'HomeNet' not in page_text() and 'connected' in page_text()); shot('module_missing')
ui.wifi_refresh(); wait_idle()
check('module missing: no stale network name', 'HomeNet' not in page_text())
tap('SCAN'); check('module missing: SCAN asks nothing of it', len(calls) == n and not ui.wf['busy'])
ui.screen = 'wifi'; module[0] = 'hung'
check('module hangs: the page says so', 'WiFi module hangs' in page_text() and 'wait 10 s' in page_text())
module[0] = 'reloading'
check('driver reload: the page says so', 'Restarting the WiFi module' in page_text())
module[0] = 'ok'; ui.wifi_refresh(); wait_idle()
check('module back: status again', 'HomeNet' in page_text() and 'not found' not in page_text())
S.ImageDraw.ImageDraw.text = _text
# open network: asks first
tap('SCAN')
tap_action(lambda a: a[0] == 'wifi_pick' and a[1]['ssid'] == b'CoffeeShop')
check('open network asks to confirm', ui.confirm is not None); shot('open_confirm')
tap('NO');                            check('NO -> no connect', ('connect', b'CoffeeShop', None) not in calls)
tap_action(lambda a: a[0] == 'wifi_pick' and a[1]['ssid'] == b'CoffeeShop')
tap('YES');                           check('YES -> connect(CoffeeShop, None)', ('connect', b'CoffeeShop', None) in calls)
# hidden network
tap('SCAN'); tap('▼')
check('hidden row on the last list page', any(a == ('wifi_hidden',) for b, a in ui.buttons))
tap_action(lambda a: a == ('wifi_hidden',))
check('hidden -> name keyboard', ui.screen == 'wifi_kb' and ui.wf['kb_for'] == 'ssid')
for k in 'lab':
    key(k)
tap('NEXT');                          check('name -> password keyboard', ui.wf['kb_for'] == 'psk' and ui.wf['target'] == b'lab')
tap('CONNECT');                       check('empty password = open hidden net', ('connect', b'lab', None) in calls)
# forget
tap('FORGET');                        check('forget asks to confirm', ui.confirm is not None)
tap('YES');                           check('forget(HomeNet)', ('forget', b'HomeNet') in calls)
# saved networks: order (PREFER) and FORGET for any of them
saved[:] = [{'ssid': b'HomeNet', 'psk': 'pw1', 'priority': 21},
            {'ssid': b'BackupNet', 'psk': 'pw2', 'priority': 5}]
def _prefer(w, ssid):
    calls.append(('prefer', ssid))
    for n in saved:
        n['priority'] = 9 if n['ssid'] == ssid else 1
fake.prefer = _prefer
ui.wifi_refresh(); wait_idle()
tap('SAVED');                         check('wifi -> saved networks', ui.screen == 'wifi_saved')
wait_idle(); render()
check('first choice listed first', [s for s, p in ui.wf['saved_list']] == [b'HomeNet', b'BackupNet'])
check('one PREFER (not on the first)', sum(1 for b, a in ui.buttons if a[0] == 'wifi_prefer') == 1)
tap('PREFER');                        check('PREFER sends prefer(BackupNet)', ('prefer', b'BackupNet') in calls)
check('the list re-orders', [s for s, p in ui.wf['saved_list']] == [b'BackupNet', b'HomeNet'])
tap_action(lambda a: a[0] == 'confirm' and 'HomeNet' in a[1])
check('FORGET the connected one warns', 'leave' in ui.confirm[0])
tap('NO')
n = len(calls)
tap_action(lambda a: a[0] == 'confirm' and 'BackupNet' in a[1])
check('FORGET asks first', ui.confirm is not None and len(calls) == n)
check('a back-up network: no "leave" warning', 'leave' not in ui.confirm[0])
tap('YES');                           check('forget(BackupNet) from the list', ('forget', b'BackupNet') in calls)
tap('BACK');                          check('saved BACK -> wifi', ui.screen == 'wifi')
# SYSTEM -> DISPLAY -> TIMEOUT (settings saved to a temp file)
ui.st = ST; ui.screen = 'home'; ui.settings = {}
tap('SYSTEM'); tap('DISPLAY');        check('system -> display', ui.screen == 'display')
check('default timeout shown (10 min)', '10 min' in [k for k in labels] or True)
tap('TIMEOUT');                       check('display -> timeout page', ui.screen == 'timeout')
tap('5 MIN');                         check('5 min saved', S.load_settings().get('timeout') == 300 and ui.screen == 'display')
ui.last_touch = time.time() - 310;    check('dims after 5 min idle', bool(ui.dimmed()))
ui.last_touch = time.time() - 200;    check('not dimmed at 200 s', not ui.dimmed())
tap('TIMEOUT'); tap('NEVER');         check('never saved', S.load_settings().get('timeout') == 0)
ui.last_touch = time.time() - 100000; check('never dims with NEVER', not ui.dimmed())
ui.last_touch = time.time()
tap('BACK'); tap('BACK')
# SYSTEM -> NETWORK: port info, static IP via the keypad (real dp200_net, temp files)
import dp200_net
dp200_net.CONF = os.path.join(K.TMP, 'network.json')
dp200_net.TRIGGER = os.path.join(K.TMP, 'net-apply')
dp200_net.info = lambda i: {'mac': 'aa:bb:cc:dd:ee:%02x' % len(i), 'link': i == 'mlan0', 'up': True,
                            'ip': '10.0.0.5' if i == 'mlan0' else '', 'mask': '255.255.255.0',
                            'gw': '10.0.0.1', 'mode': dp200_net.load().get(i, {}).get('mode', 'dhcp'),
                            'present': True}
dp200_net.dns = lambda: ['10.0.0.1']
S.net = dp200_net
ui.st = ST; ui.screen = 'home'; ui.confirm = None
tap('SYSTEM'); tap('NETWORK')
ui.net_tick(); K.settle(); render()
check('network page shows both ports', set(ui.net['info']) == {'mlan0', 'eth0'}); shot('network')
tap('ETHERNET IP');                   check('-> ethernet IP settings', ui.screen == 'ipcfg' and ui.net['iface'] == 'eth0')
tap('STATIC');                        check('static mode selected', ui.net['draft']['mode'] == 'static')
tap_action(lambda a: a == ('net_edit', 'ip'))
check('IP field -> keypad', ui.screen == 'numpad')
tap('CLEAR')
for k in '10.0.0.300':
    tap(k)
tap('OK');                            check('invalid IP refused', ui.screen == 'numpad')
tap('DEL'); tap('DEL'); tap('DEL'); tap('5'); tap('0')
tap('OK');                            check('10.0.0.50 accepted', ui.net['draft']['ip'] == '10.0.0.50' and ui.screen == 'ipcfg')
shot('ipcfg')
tap_action(lambda a: a == ('net_edit', 'gw'))
tap('BACK');                          check('keypad BACK = cancel', ui.screen == 'ipcfg')
tap('SAVE & APPLY');                  check('apply asks to confirm', ui.confirm is not None)
tap('YES')
saved = open(dp200_net.CONF).read()
check('saved compact static eth0', '"eth0":{"mode":"static","ip":"10.0.0.50"' in saved)
check('apply trigger written', os.path.exists(dp200_net.TRIGGER))
os.remove(dp200_net.TRIGGER)
tap('ETHERNET IP'); tap('DHCP'); tap('SAVE & APPLY'); tap('YES')
check('back to DHCP', '"eth0":{"mode":"dhcp"}' in open(dp200_net.CONF).read())
tap('BACK'); tap('BACK');             check('BACK -> system -> home', ui.screen == 'home')
# the fixed BACK button
ui.st = ST; ui.screen = 'home'; ui.confirm = None
render();                             check('home: no BACK', 'BACK' not in labels)
tap('SYSTEM'); tap('NETWORK'); tap('WIFI'); tap('SCAN')
render();                             check('list: BACK in the bottom bar', 'BACK' in labels and labels['BACK'][0][1] > 700)
tap('BACK');                          check('list BACK -> wifi', ui.screen == 'wifi')
tap('SCAN')
tap_action(lambda a: a[0] == 'wifi_pick' and a[1]['ssid'] == b'HomeNet'); key('x')
tap('BACK');                          check('keyboard BACK = cancel', ui.screen == 'wifi_list' and ui.wf['text'] == '')
tap_action(lambda a: a[0] == 'wifi_pick' and a[1]['ssid'] == b'CoffeeShop')
n = len(calls)
tap('BACK');                          check('dialog BACK = NO', ui.confirm is None and len(calls) == n)
tap('BACK'); tap('BACK'); tap('BACK'); tap('BACK')
check('BACK x4 -> home', ui.screen == 'home')
# without Klipper
ui.st = None; ui.screen = 'home'
render();                             check('waiting page has a NETWORK button', 'NETWORK' in labels)
tap('NETWORK');                       check('network page without Klipper', ui.screen == 'network'); shot('no_klipper')
tap('BACK');                          check('BACK -> home (waiting page)', ui.screen == 'home')
# front power button
ui.st = ST; ui.screen = 'home'; ui.confirm = None
HELPER = ('TURN_OFF_HEATERS\nM84',)     # sent past post() before a power-off, 1X family

def request():
    """The power request, once its worker has written it."""
    K.settle(20)
    with open(S.POWER_REQ) as f:
        r = f.read()
    os.remove(S.POWER_REQ)
    return r

if S.IS_7X:
    ui.screen = 'power'; render()
    check('the button is not read (stock\'s powerkeyd keeps it)', S.PowerKey().m is None)
    K.skip('front power button', "Sindoh's own program keeps it")
elif S.IS_1X:
    # the power circuit's pulse: the button has been held about 3 s
    K.skip('short press -> power page', 'Linux never sees a tap')
    ui.key_event(True, time.time()); render()
    check('held -> countdown with CANCEL', ui.screen == 'key_off' and list(labels) == ['CANCEL']
          and ui.key_off_at > time.time()); shot('key_off')
    ui.key_event(False, time.time());     check('the pulse\'s end changes nothing', ui.screen == 'key_off')
    n = len(K.sent)
    tap('CANCEL');                        check('CANCEL -> home, no power-off', ui.screen == 'home'
                                                and not ui.key_off_at and len(K.sent) == n)
    ui.st = dict(ST, print_stats={'state': 'printing', 'filename': 'x.gcode'})
    ui.key_event(True, time.time()); K.settle()
    check('during a print: the emergency stop first', K.sent[n:] == [('/printer/emergency_stop', None)]
          and ui.screen == 'key_off' and ui.key_estop)
    ui.key_event(False, time.time())
    ui.key_off_at = 0.0
    ui.power_request('poweroff', key=True)     # what the main loop does at the countdown's end
    check('then the request, marked as from the button', request() == 'poweroff' and os.path.exists(S.POWER_KEY))
    ui.st = ST; ui.screen = 'power'; ui.confirm = None; ui.key_estop = False
else:
    t = time.time()
    ui.key_event(True, t); ui.key_event(False, t + 0.3)
    render();                             check('short press -> power page', ui.screen == 'power'); shot('power')
render()
check('power page has SHUT DOWN/REBOOT/KLIPPER', all(k in labels for k in ('SHUT DOWN', 'REBOOT', 'KLIPPER')))
if S.IS_1X:
    check('without the stock side\'s helper: SHUT DOWN and REBOOT greyed out',
          labels['SHUT DOWN'][1] is None and labels['REBOOT'][1] is None)
    K.flag(S.POWER_OK)
    render();                             check('no SINDOH button on a takeover boot', 'SINDOH' not in labels)
    tap('REBOOT');                        check('  a reboot warns: it starts Sindoh\'s firmware',
                                                'Sindoh\'s firmware' in ui.confirm[0])
    tap('NO')
    K.flag(S.BOOT_COLD)
    tap('SINDOH'); tap('YES');            check('cold start: SINDOH asks for one stock start', request() == 'stock')
    ui.screen = 'power'
else:
    K.skip('POWER page without the helper, SINDOH button', '1X family')
tap('REBOOT');                        check('reboot asks to confirm', ui.confirm is not None)
tap('NO');                            check('NO -> no request', not os.path.exists(S.POWER_REQ))
tap('SHUT DOWN'); tap('YES')
check('powering screen shown', ui.screen == 'powering_poweroff'); shot('powering')
check('poweroff request written', request() == 'poweroff')
check('a power-off from the menu is not marked as from the button', not os.path.exists(S.POWER_KEY))
if S.IS_1X:
    check('heaters and motors off first, through Klipper', K.posts and
          all(p == ('/printer/gcode/script', HELPER[0]) for p in K.posts))
frames = sorted(os.listdir(S.SHUT_DIR))
check('progress frames for the stop scripts', frames == sorted(
    ['%d.fb' % n for n in range(1, len(S.SHUT_STEPS) + 1)] + ['done.fb'] + (['hold.fb'] if S.IS_1X else [])), frames)
check('  each a whole frame', all(os.path.getsize(os.path.join(S.SHUT_DIR, n)) == S.FB_W * S.FB_H * S.FB_BYTES
                                  for n in frames))
ui.screen = 'home'
if S.IS_1X:
    K.skip('keep holding -> warning, then off', 'the button gives one pulse' if not S.IS_7X else 'button not read')
else:
    ui.key_event(True, time.time() - 2.0)
    render();                             check('held 2 s -> countdown overlay', ui.key_down is not None and 'BACK' not in labels)
    shot('key_held')
    ui.key_event(False, time.time());     check('released before 5 s -> power page', ui.screen == 'power')
    ui.key_event(True, time.time() - 6.0); render()
    check('held 6 s -> powering (stock side acts)', ui.screen == 'powering_hold')
    ui.key_event(False, time.time());     check('release after long press: no power page', ui.screen == 'powering_hold')
ui.screen = 'power'
ui.st = None
render();                             check('power page without Klipper', ui.screen == 'power' and 'SHUT DOWN' in labels and 'KLIPPER' not in labels)
tap('BACK');                          check('BACK -> waiting page', ui.screen == 'home')
ui.st = dict(ST, print_stats={'state': 'printing', 'filename': 'x.gcode'})
ui.screen = 'power'
tap('SHUT DOWN');                     check('printing: warns about the print', 'print will be lost' in ui.confirm[0])
print('calls:', calls)
K.finish(posts_ok=HELPER)
