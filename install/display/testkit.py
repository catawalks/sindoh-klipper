"""Shared part of the touch screen tests: the board, a stand-in for
Moonraker, the paths, simulated touches, and the counting of results.

Import it before dp200_screen; it imports the app itself:

    import testkit as K
    S = K.S                           # the app, as on the chosen board

The board: --board NAME on the test's command line, or DP200_SCREEN_BOARD:
DP200, DP201, 1X_r1, TOC (2X), H_r1 (7X, landscape). Without either, the
printer the test runs on, or a DP200 on a PC.

Nothing here can reach a printer. S.API points at the stand-in below, on a
port of its own, also when a real Moonraker answers on 7125, so a request
that slips past a test's stubs ends in it. S.post and S.UI.emergency_stop
are replaced as well: they only write to `sent`.

What the stand-in knows (status objects, macros, G-code commands) is read
from that model's Klipper config in klipper/config, so a check that needs a
macro follows the config. On a printer, copy klipper/config along or it
takes /home/klipper/printer_data/config."""
import ast, atexit, glob, http.server, json, os, re, shutil, sys, tempfile, threading, time, urllib.parse

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

# board -> the model the app must take it for. Kept here, not asked of the
# app: a board it no longer knows would else be tested as a DP200 and pass.
MODELS = {'DP200': 'DP200', 'DP201': 'DP201', '1X_r1': '1X', 'TOC': '2X', 'H_r1': '7X'}
BOARDS = tuple(MODELS)
# the config files read for each model: its printer.cfg, and the model file
# that the installer or the start scripts put next to it on a printer
CONFIGS = {'DP200': ('printer.cfg', 'dp200_model_dp200.cfg'),
           'DP201': ('printer_dp201.cfg', 'dp200_model_dp201.cfg'),
           '1X': ('x1/printer.cfg',), '2X': ('x2/printer.cfg',),
           '7X': ('x7/printer.cfg', 'x7/x7_model_7x.cfg')}


def _board():
    if '--board' in sys.argv:
        return sys.argv[sys.argv.index('--board') + 1]
    b = os.environ.get('DP200_SCREEN_BOARD')
    if b or os.path.exists('/sys/kernel/board_name') or os.path.exists('/dev/fb0'):
        return b                      # None on a printer: the app finds out itself
    return 'DP200'


BOARD = _board()
if BOARD:
    if BOARD not in BOARDS:
        sys.exit('unknown board %r: one of %s' % (BOARD, ', '.join(BOARDS)))
    os.environ['DP200_SCREEN_BOARD'] = BOARD
import dp200_screen as S

MODEL = MODELS[BOARD] if BOARD else S.MODEL
BOARD = BOARD or S.BOARD or 'DP200'
if S.BOARD_TEST:
    S.FB_BYTES = 3 if MODEL in ('1X', '2X') else 2     # their panels: 24 bit, the others RGB565
if not os.path.exists(S.FONT):        # a PC without DejaVu: any bold TrueType font
    for _f in ('C:/Windows/Fonts/arialbd.ttf', '/Library/Fonts/Arial Bold.ttf'):
        if os.path.exists(_f):
            S.FONT = _f
            S.font.__defaults__ = (_f,)
            break

# ---- files: everything the app reads or writes about the printer's state ---
TMP = tempfile.mkdtemp(prefix='screentest.')
atexit.register(shutil.rmtree, TMP, True)
for _n in ('POWER_OK', 'NET_OK', 'POWER_REQ', 'POWER_KEY', 'BOOT_COLD', 'DRAWN', 'REPAINT_REQ',
           'TOUCH_DEBUG', 'SHUT_DIR', 'SETTINGS', 'MACROS_FILE', 'ADXL_ON', 'ADXL_OFF', 'TZ_FILE',
           'REVERT_MARK', 'OUR_KERNEL', 'STICK_SLOT', 'STICK_TOOL', 'STICK_MNT', 'STOCK_INFO', 'BOOTBAR_STOP'):
    setattr(S, _n, os.path.join(TMP, _n.lower()))
S.ADXL_OFF = S.ADXL_ON + '.off'
S.my_ip = lambda: '192.0.2.7'         # a documentation address (RFC 5737)


def flag(path, on=True):
    """Make or remove a flag file such as S.POWER_OK."""
    if on:
        open(path, 'w').close()
    elif os.path.exists(path):
        os.remove(path)


# ---- the model's Klipper config --------------------------------------------
def _config_dir():
    for d in (os.environ.get('DP200_TEST_CONFIG'), os.path.join(HERE, '..', '..', 'klipper', 'config'),
              os.path.join(HERE, 'config')):
        if d and os.path.isdir(d):
            return d
    return None


def _read_cfg(path, out):
    """Klipper config file -> {section: {option: value}}, [include] followed."""
    sec = opt = None
    with open(path, encoding='utf-8') as f:
        for line in f:
            if line.startswith('#'):
                continue
            m = re.match(r'\[([^\]]+)\]', line)
            if m:
                sec, opt = ' '.join(m.group(1).split()), None
                if sec.startswith('include '):
                    # no match for the files made on the printer: as Klipper's globs
                    for p in sorted(glob.glob(os.path.join(os.path.dirname(path), sec[8:]))):
                        _read_cfg(p, out)
                    sec = None
                else:
                    out.setdefault(sec, {})
                continue
            m = re.match(r'([A-Za-z0-9_]+)\s*[:=]\s*(.*?)\s*(?:#.*)?$', line)
            if m and sec:
                opt = m.group(1).lower()
                out[sec][opt] = m.group(2)
            elif sec and opt and line[:1] in ' \t' and line.strip():
                out[sec][opt] = (out[sec][opt] + '\n' + line.strip()).strip()
    return out


CFG = {}
_dir = _config_dir()
if _dir:
    for _f in CONFIGS[MODEL]:
        _read_cfg(os.path.join(_dir, _f), CFG)
elif os.path.exists('/home/klipper/printer_data/config/printer.cfg') and not S.BOARD_TEST:
    _read_cfg('/home/klipper/printer_data/config/printer.cfg', CFG)
else:
    sys.exit('testkit: no Klipper config found: copy klipper/config next to the tests as "config", '
             'or set DP200_TEST_CONFIG')

if not S.BOARD_TEST and MODEL == 'DP200' and 'heater_bed' not in CFG:
    MODEL = 'DP201'                   # run on a printer: its config tells, not its board

# Klipper's own commands that have a help text, by the section they come with
# ('' = always): what GET /printer/gcode/help lists besides the macros
BUILTIN = {
    '': 'RESTART FIRMWARE_RESTART STATUS HELP SAVE_CONFIG SET_GCODE_OFFSET SAVE_GCODE_STATE '
        'RESTORE_GCODE_STATE GET_POSITION TURN_OFF_HEATERS TEMPERATURE_WAIT SET_HEATER_TEMPERATURE '
        'PID_CALIBRATE SET_VELOCITY_LIMIT SET_PRESSURE_ADVANCE ACTIVATE_EXTRUDER SYNC_EXTRUDER_MOTION '
        'SET_STEPPER_ENABLE QUERY_ENDSTOPS QUERY_ADC MANUAL_PROBE TUNING_TOWER SET_IDLE_TIMEOUT',
    'virtual_sdcard': 'SDCARD_RESET_FILE SDCARD_PRINT_FILE SET_PRINT_STATS_INFO',
    'display_status': 'SET_DISPLAY_TEXT',
    'pause_resume': 'PAUSE RESUME CANCEL_PRINT CLEAR_PAUSE',
    'exclude_object': 'EXCLUDE_OBJECT EXCLUDE_OBJECT_DEFINE EXCLUDE_OBJECT_START EXCLUDE_OBJECT_END',
    'respond': 'RESPOND',
    'save_variables': 'SAVE_VARIABLE',
    'force_move': 'FORCE_MOVE SET_KINEMATIC_POSITION STEPPER_BUZZ',
    'bed_mesh': 'BED_MESH_CALIBRATE BED_MESH_PROFILE BED_MESH_CLEAR BED_MESH_OUTPUT BED_MESH_MAP BED_MESH_OFFSET',
    'probe': 'PROBE QUERY_PROBE PROBE_CALIBRATE PROBE_ACCURACY Z_OFFSET_APPLY_PROBE',
    'bltouch': 'PROBE QUERY_PROBE PROBE_CALIBRATE PROBE_ACCURACY Z_OFFSET_APPLY_PROBE BLTOUCH_DEBUG',
    'dual_carriage': 'SET_DUAL_CARRIAGE SAVE_DUAL_CARRIAGE_STATE RESTORE_DUAL_CARRIAGE_STATE',
    'resonance_tester': 'SHAPER_CALIBRATE TEST_RESONANCES MEASURE_AXES_NOISE',
    'gcode_macro': 'SET_GCODE_VARIABLE', 'delayed_gcode': 'UPDATE_DELAYED_GCODE',
    'output_pin': 'SET_PIN', 'fan_generic': 'SET_FAN_SPEED',
    'filament_switch_sensor': 'QUERY_FILAMENT_SENSOR SET_FILAMENT_SENSOR',
    'filament_motion_sensor': 'QUERY_FILAMENT_SENSOR SET_FILAMENT_SENSOR'}


def _commands():
    out = set()
    for sec, opts in CFG.items():
        kind, _, name = sec.partition(' ')
        out |= set(BUILTIN.get(kind, '').split())
        if kind == 'gcode_macro':
            out.add(name.upper())
            if opts.get('rename_existing'):
                out.add(opts['rename_existing'].upper())
    if 'position_endstop' in CFG.get('stepper_z', {}):
        out |= {'Z_ENDSTOP_CALIBRATE', 'Z_OFFSET_APPLY_ENDSTOP'}
    return out | set(BUILTIN[''].split())


CMDS = _commands()


def has(*cmds):
    """Does this model's Klipper know all these commands?"""
    return all(c in CMDS for c in cmds)


def _objects():
    """The status objects of this config, an idle printer at room temperature."""
    heat = {'temperature': 24.6, 'target': 0.0, 'power': 0.0}
    noz = dict(heat, can_extrude=False, pressure_advance=0.0)
    st = {'webhooks': {'state': 'ready', 'state_message': 'Printer is ready'},
          'gcode_move': {'homing_origin': [0.0] * 4, 'gcode_position': [0.0] * 4, 'position': [0.0] * 4,
                         'speed': 1500.0, 'speed_factor': 1.0, 'extrude_factor': 1.0},
          'toolhead': {'homed_axes': '', 'position': [0.0] * 4, 'extruder': 'extruder', 'print_time': 100.0,
                       'estimated_print_time': 100.0},
          'idle_timeout': {'state': 'Idle', 'printing_time': 0.0},
          'manual_probe': {'is_active': False, 'z_position': None, 'z_position_lower': None,
                           'z_position_upper': None},
          'configfile': {'settings': {k.lower(): v for k, v in CFG.items()}}}
    for sec, opts in CFG.items():
        kind, _, name = sec.partition(' ')
        if kind == 'virtual_sdcard':
            st[sec] = {'progress': 0.0, 'is_active': False, 'file_path': None, 'file_position': 0, 'file_size': 0}
            st['print_stats'] = {'state': 'standby', 'filename': '', 'print_duration': 0.0, 'total_duration': 0.0,
                                 'filament_used': 0.0, 'message': ''}
        elif kind == 'display_status':
            st[sec] = {'progress': 0.0, 'message': None}
        elif re.match(r'extruder\d*$', kind):
            st[sec] = dict(noz)
        elif kind in ('heater_bed', 'heater_generic'):
            st[sec] = dict(heat)
        elif kind == 'output_pin':
            st[sec] = {'value': 1.0 if name == 'lamp' else 0.0}
        elif kind == 'filament_switch_sensor':
            st[sec] = {'filament_detected': False, 'enabled': True}
        elif kind == 'filament_motion_sensor':
            st[sec] = {'filament_detected': True, 'enabled': False}
        elif kind == 'dp200_cartridge':
            st[sec] = {'present': False}
        elif kind == 'exclude_object':
            st[sec] = {'objects': [], 'excluded_objects': [], 'current_object': None}
        elif kind == 'save_variables':
            st[sec] = {'variables': {}}
        elif kind == 'bed_mesh':
            st[sec] = {'profile_name': 'level', 'probed_matrix': [[0.02 * (r - c) for c in range(4)] for r in range(4)]}
        elif kind == 'gcode_macro':
            v = {}
            for k, val in opts.items():
                if k.startswith('variable_'):
                    try:
                        v[k[9:]] = ast.literal_eval(val)
                    except (ValueError, SyntaxError):
                        v[k[9:]] = val
            st[sec] = v
    return st


# ---- the stand-in for Moonraker --------------------------------------------
OBJECTS = _objects()                  # what a status query answers; tests may change it
posts = []                            # POSTs that got here: (path, script). The app's power-off
                                      # on the 1X family sends its own (UI.power_request)
strange = []                          # requests this stand-in has no answer for
gstore = []                           # Klipper's console lines: {'message', 'time'}
METADATA = {'gcode_start_byte': 1000, 'gcode_end_byte': 101000, 'filament_total': 5000.0,
            'estimated_time': 3600}


def answer(path):
    """GET path -> the 'result' Moonraker would give, or None (404)."""
    p, _, q = path.partition('?')
    if p == '/printer/objects/query':
        out = {}
        for part in q.split('&'):
            name = urllib.parse.unquote(part.partition('=')[0])
            # Klipper answers {} for an object it does not have
            # (webhooks.py, QueryStatusHelper)
            out[name] = OBJECTS.get(name, {})
        return {'eventtime': time.monotonic(), 'status': out}
    if p == '/printer/objects/list':
        return {'objects': sorted(OBJECTS)}
    if p == '/printer/gcode/help':
        return {c: 'help' for c in CMDS}
    if p == '/printer/info':
        return {'state': 'ready', 'software_version': 'v0.13.0-test'}
    if p == '/server/info':
        return {'klippy_state': 'ready', 'moonraker_version': 'v0.9.3-test'}
    if p == '/server/gcode_store':
        return {'gcode_store': list(gstore)}
    if p == '/server/files/metadata':
        return dict(METADATA)
    if p == '/machine/update/status':
        return {'busy': False, 'version_info': {
            'mainsail': {'version': 'v2.14.0', 'remote_version': 'v2.14.0'},
            'klipper': {'version': 'v0.13.0-test', 'remote_version': '?'},
            'moonraker': {'version': 'v0.9.3-test', 'remote_version': '?'}}}
    return None


class _Handler(http.server.BaseHTTPRequestHandler):
    def _send(self, code, obj):
        data = json.dumps(obj).encode()
        self.send_response(code)
        self.send_header('Content-Type', 'application/json')
        self.send_header('Content-Length', str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def do_GET(self):
        r = answer(self.path)
        if r is None:
            strange.append('GET ' + self.path)
            self._send(404, {'error': {'code': 404, 'message': 'Not Found'}})
        else:
            self._send(200, {'result': r})

    def do_POST(self):
        body = self.rfile.read(int(self.headers.get('Content-Length') or 0))
        try:
            script = json.loads(body or b'{}').get('script')
        except ValueError:
            script = None
        posts.append((self.path, script))
        self._send(200, {'result': 'ok'})

    def log_message(self, *a):
        pass


_server = http.server.ThreadingHTTPServer(('127.0.0.1', 0), _Handler)
_server.daemon_threads = True
_serving = threading.Thread(target=_server.serve_forever, name='testkit', daemon=True)
_serving.start()
S.API = 'http://127.0.0.1:%d' % _server.server_address[1]

sent = []                             # what the app would have sent: (path, script)
S.post = lambda path, body=None: sent.append((path, (body or {}).get('script')))
# the STOP button sends on its own connection (not through post): it once
# stopped an idle 1X from a test (2026-11-28)
S.UI.emergency_stop = lambda self: sent.append(('/printer/emergency_stop', None))


# ---- the app, driven -------------------------------------------------------
labels = {}                           # the buttons drawn by the last render: label -> (box, action);
                                      # action None: greyed out
colours = {}                          # label -> the button's color
_button = S.UI.button


def _spy_button(self, d, box, label, action, *a, **k):
    labels[label] = (box, None if self.unavailable(action) else action)
    colours[label] = a[0] if a else k.get('colour', S.C_BTN)
    return _button(self, d, box, label, action, *a, **k)


S.UI.button = _spy_button


def new_ui(st=True):
    """A UI as the main loop has it after its first status poll."""
    ui = S.UI()
    ui.settings = {}
    ui.st = S.query() if st else None
    ui.cmds_tick()
    return ui


def settle(secs=5.0):
    """Wait until the app's worker threads are done."""
    t0 = time.time()
    while time.time() - t0 < secs:
        if not [t for t in threading.enumerate() if t is not threading.main_thread() and t is not _serving
                and 'process_request' not in t.name]:
            return
        time.sleep(0.002)


class FakeTouch(S.Touch):
    """The touch reader on a pipe, fed with the controller's raw events."""
    def __init__(self):
        self.r, self.w = os.pipe()
        os.set_blocking(self.r, False)
        self.fd = self.r
        self.x = self.y = None
        self.pos = self.up = False
        self.samples, self.down, self.last = [], False, 0.0

    def send(self, *evs):
        os.write(self.w, b''.join(S.EVENT.pack(0, 0, t, c, v) for t, c, v in evs))

    def frame(self, u, v):
        """The finger on the page's point (u, v)."""
        rx, ry = raw_for(u, v)
        self.send((S.EV_ABS, S.ABS_MT_X, rx), (S.EV_ABS, S.ABS_MT_Y, ry), (S.EV_SYN, S.SYN_REPORT, 0))

    def lift(self):
        up = ((S.EV_KEY, S.BTN_TOUCH, 0),) if S.LANDSCAPE else ()
        self.send(*up, (S.EV_SYN, S.SYN_REPORT, 0))


def raw_panel(x, y):
    """Landscape panel point -> raw values (the calibration solved back)."""
    a, b, c, d, e, f, s = S.CAL_LAND
    det = a * e - b * d
    return (int(round((e * (x * s - c) - b * (y * s - f)) / det)),
            int(round((a * (y * s - f) - d * (x * s - c)) / det)))


def raw_for(u, v):
    """Page point -> raw controller values."""
    if S.LANDSCAPE:
        return raw_panel(S.PAGE_X + u * S.PAGE_S, v * S.PAGE_S)
    return int((v - S.CAL_V[1]) / S.CAL_V[0]), int((u - S.CAL_U[1]) / S.CAL_U[0])


# ---- results ---------------------------------------------------------------
passed, failed, skipped = [], [], []


def check(name, ok, got=None):
    print('%-60s %s' % (name, 'ok' if ok else 'FAIL' + ('' if got is None else '   got %r' % (got,))))
    (passed if ok else failed).append(name)
    return bool(ok)


def skip(name, why):
    """A check (or group) that does not apply to this model: by name."""
    print('%-60s SKIP (%s: %s)' % (name, MODEL, why))
    skipped.append(name)


def needs(name, *cmds):
    """True when this model's config has the commands; else `name` is skipped."""
    lack = [c for c in cmds if c not in CMDS]
    if lack:
        skip(name, 'no %s in its config' % ', '.join(lack))
    return not lack


def finish(posts_ok=()):
    """The last line, read by run_tests.sh, and the exit code. posts_ok:
    scripts the app may have sent past post() (see `posts`)."""
    check('nothing asked that the stand-in cannot answer', not strange, strange)
    past = [p for p in posts if p[1] not in posts_ok]
    check('nothing sent past the stubs', not past, past)
    print('RESULT %s: %d ok, %d failed, %d skipped' % (BOARD, len(passed), len(failed), len(skipped)))
    sys.exit(1 if failed else 0)
