#!/usr/bin/env python3
"""Tests of the stick updater (install/display/stick_update.py) and of
make_stick_update.py on a PC (Linux or WSL, no root): files stand in for
the stick's partitions, debugfs for mounting them. Real: the update file,
every check, the writing and its order, the downloads (from a server in
this test), e2fsck.

    python3 test_stick_update.py
"""
import contextlib, glob, hashlib, http.server, importlib.util, io, json, os, re, shutil, subprocess, sys, tarfile, tempfile, threading

HERE = os.path.dirname(os.path.abspath(__file__))
os.environ['PATH'] = '/usr/sbin:/sbin:' + os.environ['PATH']
spec = importlib.util.spec_from_file_location('stick_update', os.path.join(HERE, '../../display/stick_update.py'))
U = importlib.util.module_from_spec(spec)
sys.dont_write_bytecode = True
spec.loader.exec_module(U)
T = tempfile.mkdtemp(prefix='stickupd.')
MB = 1 << 20
MAC = '001122aabbcc'
fails = []


def check(name, ok):
    print('%s  %s' % ('ok  ' if ok else 'FAIL', name), flush=True)
    if not ok:
        fails.append(name)


def sh(*a, **k):
    return subprocess.run(a, check=True, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, **k).stdout


def system_image(path, version, build, size=12):
    """A small system partition, as build_stick_image.sh makes it."""
    d = tempfile.mkdtemp(dir=T)
    os.makedirs(d + '/stick')
    os.makedirs(d + '/home/klipper/mainsail')
    for f, t in (('home/klipper/mainsail/release_info.json', '{"project_name":"mainsail","version":"v2.20.0"}'),
                 ('KLIPPER_USB', 'version ' + version), ('STICK_SLOT', 'seq=0\nstate=good\n'),
                 ('stick/VERSION', 'version=%s\nbuild=%d\n' % (version, build))):
        open(os.path.join(d, f), 'w').write(t)
    open(d + '/big', 'wb').write(os.urandom(5 * MB))
    sh('mke2fs', '-q', '-t', 'ext3', '-L', 'klip-root', '-d', d, path, '%dM' % size)


def update_file(version, build, size=12):
    """Through a disk image and make_stick_update.py."""
    p2, img, out = T + '/p2', T + '/disk.img', T + '/upd'
    system_image(p2, version, build, size)
    with open(img, 'wb') as f:
        f.truncate((9 + 2 * size + 4) * MB)
    subprocess.run(['sfdisk', '-q', img], check=True, text=True, stdout=subprocess.DEVNULL,
                   input='label: dos\n2048,16384,c\n18432,%d,83\n%d,%d,83\n' % (size * 2048, 18432 + size * 2048, size * 2048))
    with open(img, 'r+b') as f:
        f.seek(9 * MB)
        f.write(open(p2, 'rb').read())
    sh(sys.executable, '-I', os.path.join(HERE, 'make_stick_update.py'), img, out, '--url', 'URL')
    return os.path.join(out, 'klipper_stick_update_%s.tar' % version)


# ---- the stand-ins ----------------------------------------------------------
class Stick:
    """A stick running from partition `own`."""
    def __init__(self, own=2, size=12):
        self.d = tempfile.mkdtemp(dir=T)
        self.own, self.busy, self.spy, self.lost_data = own, None, None, False
        U.ROOT, U.DATA = self.d + '/root', self.d + '/data'
        U.SYS_BLOCK, U.WORK = self.d + '/sys', self.d + '/work'
        self.p1 = self.d + '/p1'
        for d in (U.ROOT + '/stick', U.DATA + '/config', self.p1):
            os.makedirs(d)
        open(U.DATA + '/config/printer.cfg', 'w').write('mine')
        system_image(self.part(own), 'old', 202701010000, size)
        open(self.part(5 - own), 'wb').write(b'empty'.ljust(size * MB, b'\0'))
        open(self.part(1), 'w').close()
        open(self.part(4), 'wb').write(os.urandom(MB))
        st = os.stat(U.ROOT).st_dev
        for n in (1, 2, 3, 4):
            b = '%s/sda/sda%d' % (U.SYS_BLOCK, n)
            os.makedirs(b)
            open(b + '/dev', 'w').write('%d:%d' % ((os.major(st), os.minor(st)) if n == own else (8, 200 + n)))
            open(b + '/size', 'w').write(str(os.path.getsize(self.part(n)) // 512))
        self.state(0, 'good', 0)
        U.node = lambda disk, n: self.part(n)
        U.data_on_slot = lambda: self.lost_data
        U.mounted = self.mounted
        U.printer_busy = lambda moves=False: self.busy
        U.NET_ADDRESS, U.WATCH = self.d + '/mac', 0
        U.LOCK_WAIT = 0
        open(U.NET_ADDRESS, 'w').write('00:11:22:AA:BB:CC\n')
        U.say = self.say
        self.said = []

    def part(self, n):
        return '%s/part%d' % (self.d, n)

    def state(self, seq, state, tries):
        open(U.ROOT + '/STICK_SLOT', 'w').write('seq=%d\nstate=%s\n' % (seq, state))
        os.makedirs(U.ROOT + '/STICK_TRIAL', exist_ok=True)
        open(U.ROOT + '/STICK_TRIAL/' + MAC, 'w').write(str(tries))
        open(U.ROOT + '/stick/VERSION', 'w').write('version=old\nbuild=202701010000\n')

    def say(self, pct, text):
        self.said.append((pct, text))
        if self.spy:
            self.spy(pct, text)

    @contextlib.contextmanager
    def mounted(self, dev, fstypes, rw=False):
        if dev == self.part(1):
            yield self.p1
            return
        d = tempfile.mkdtemp(dir=T)
        sh('debugfs', '-R', 'rdump / %s' % d, dev)
        try:
            yield d
        finally:
            if rw:
                subprocess.run(['debugfs', '-w', '-f', '-', dev], check=True, text=True, stdout=subprocess.DEVNULL,
                               stderr=subprocess.DEVNULL, input='rm /STICK_SLOT\nwrite %s/STICK_SLOT STICK_SLOT\n' % d +
                               ('' if os.path.exists(d + '/STICK_TRIAL/' + MAC) else 'rm /STICK_TRIAL/%s\n' % MAC))
            shutil.rmtree(d, True)

    def slot(self, n):
        if not U.has_label(self.part(n)):
            return None
        d = tempfile.mkdtemp(dir=T)
        sh('debugfs', '-R', 'rdump / %s' % d, self.part(n))
        s = U.slot_state(d)
        return s['version'], s['seq'], s['state'], s['tries']

    def sum(self, n):
        return hashlib.sha256(open(self.part(n), 'rb').read()).hexdigest()

    def starts(self):
        """Which partition the start script would take (its rule)."""
        best = None
        for n in (2, 3):
            s = self.slot(n) if n != self.own else (None,) + tuple(U.slot_state(U.ROOT)[k] for k in ('seq', 'state', 'tries'))
            if s and not (s[2] == 'new' and s[3] >= 3) and (best is None or s[1] > best[1]):
                best = (n, s[1])
        return best and best[0]


def call(*argv):
    out = io.StringIO()
    with contextlib.redirect_stdout(out):
        rc = U.main(list(argv))
    lines = out.getvalue().strip().splitlines()
    return rc, lines[-1] if lines else ''


good = update_file('2027.02.01', 202702010000)
raw = open(good, 'rb').read()

# ---- from a file on the stick's first partition
s = Stick()
check('status: version, no other system, no file', (lambda r: r['version'] == 'old' and r['other'] is None and r['file'] is None and r['slot'] == 2)(json.loads(call('status')[1])))
check('no file on the stick: says so', call('install', 'stick') == (1, 'error no good update file on the stick'))
shutil.copy(good, s.p1)
check('status: the file is offered', json.loads(call('status')[1])['file']['version'] == '2027.02.01')
check('  and which Mainsail it has', json.loads(call('status')[1])['file']['mainsail'] == 'v2.20.0')
h = {'format': 1, 'version': 'x', 'build': 1, 'size': 12 * MB, 'sha256': '0' * 64}
check('  left out when it makes no sense', all('mainsail' not in U.check_header(dict(h, mainsail=x)) for x in (None, 5, '', 'v2\nx', ['v2'], 'v' + '2' * 40)) and 'mainsail' not in U.check_header(h))
own, data, seen = s.sum(2), s.sum(4), []
s.spy = lambda p, t: seen.append((t, U.has_label(s.part(3))))
rc, last = call('install', 'stick')
check('installed: ' + last, rc == 0 and last.startswith('done version 2027.02.01 is installed'))
check('the other place: new version, next number, new, no starts', s.slot(3) == ('2027.02.01', 1, 'new', 0))
check('it was no valid system at any moment while it was written and compared', any(t == 'Writing' for t, _ in seen) and not any(v for _, v in seen))
check('progress never goes back, all stages seen', [p for p, _ in s.said] == sorted(p for p, _ in s.said) and {t for _, t in s.said} == {'Starting', 'Checking the file', 'Writing', 'Checking'})
check('the running system and the printers\' partition are untouched', s.sum(2) == own and s.sum(4) == data)
check('written exactly: all but the mark', subprocess.run(['e2fsck', '-fn', s.part(3)], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL).returncode == 0)
check('the settings were saved first', len(glob.glob(U.DATA + '/config_before_update/*_from_old.tar.gz')) == 1)
check('the start script takes the new one', s.starts() == 3)
check('stay: back to this one', call('stay')[0] == 0 and s.starts() == 2)
check('back: the other one again, with three starts', call('back')[0] == 0 and s.starts() == 3 and s.slot(3)[2:] == ('new', 0))
for i in range(4):
    call('install', 'stick')
    open(U.DATA + '/config_before_update/2026%d_from_x.tar.gz' % i, 'w').close()
call('install', 'stick')
check('three saved sets of settings are kept', len(os.listdir(U.DATA + '/config_before_update')) == 3)
real = U.time.strftime
U.time.strftime = lambda f: '19700101-000500'
call('install', 'stick')
U.time.strftime = real
check('with a wrong clock too, the one just saved among them', '19700101-000500_from_old.tar.gz' in os.listdir(U.DATA + '/config_before_update') and len(os.listdir(U.DATA + '/config_before_update')) == 3)
os.rename(U.DATA + '/config', U.DATA + '/config_')
rc, last = call('install', 'stick')
check('settings that cannot be saved: refused, no half file left', rc == 1 and 'could not save the settings' in last and not glob.glob(U.DATA + '/config_before_update/*.tmp'))
os.rename(U.DATA + '/config_', U.DATA + '/config')

# from the other place, over the older one
s = Stick(own=3)
shutil.copy(good, s.p1)
s.state(5, 'new', 1)
check('running from partition 3: goes to partition 2, number 6', call('install', 'stick')[0] == 0 and s.slot(2) == ('2027.02.01', 6, 'new', 0) and s.starts() == 2)
check('good: marks the running one', call('good') == (0, 'done version old is good') and U.slot_state(U.ROOT)['state'] == 'good' and U.slot_state(U.ROOT)['seq'] == 5)
check('  for this printer only: another one tries it out itself', open(U.ROOT + '/STICK_TRIAL/' + MAC).read() == 'good\n' and
      (open(U.NET_ADDRESS, 'w').write('0a:0b:0c:0d:0e:0f'), U.slot_state(U.ROOT)['state'])[1] == 'new')

# a version that has not come up must not overwrite the one that works
s = Stick(own=3)
system_image(s.part(2), 'works', 202612010000)
shutil.copy(good, s.p1)
s.state(5, 'new', 1)
before = s.sum(2)
rc, last = call('install', 'stick')
check('from a version that has not come up: ' + last, rc == 1 and 'has not come up yet' in last and 'works' in last and s.sum(2) == before)
call('good')
check('  once it has: allowed', call('install', 'stick')[0] == 0)

# going back is a trial too: the settings may have changed since
s = Stick()
system_image(s.part(3), 'older', 202612010000)
check('back to the system the stick was written with: three starts to prove itself', call('back')[0] == 0 and s.slot(3) == ('older', 1, 'new', 0) and s.starts() == 3)

s = Stick(own=3)
system_image(s.part(2), 'older', 202612010000)
s.state(5, 'new', 3)
call('back')
check('stay, on the third start: it gets its starts again', s.starts() == 2 and call('stay')[0] == 0 and s.starts() == 3)

# settings in the running system (partition 4 unusable): an update would lose them
s = Stick()
shutil.copy(good, s.p1)
s.lost_data = True
rc, last = call('install', 'stick')
check('settings not on their partition: ' + last, rc == 1 and 'lose your settings' in last and open(s.part(3), 'rb').read(5) == b'empty')
check('  the page is told', json.loads(call('status')[1])['lost'] is True)

# ---- files that are not right: nothing is written
def refused(name, data, want):
    s = Stick()
    system_image(s.part(3), 'older', 202612010000)
    open(s.p1 + '/klipper_stick_update_x.tar', 'wb').write(data)
    before = s.sum(2), s.sum(3), s.sum(4)
    rc, last = call('install', 'stick')
    check('%s: %s' % (name, last), rc == 1 and re.search(want, last) is not None and (s.sum(2), s.sum(3), s.sum(4)) == before)


def retar(change=None, members=None):
    with tarfile.open(fileobj=io.BytesIO(raw)) as t:
        parts = [(m.name, t.extractfile(m).read()) for m in t]
    h = json.loads(parts[0][1])
    h.update(change or {})
    parts[0] = (parts[0][0], json.dumps(h).encode())
    b = io.BytesIO()
    with tarfile.open(fileobj=b, mode='w') as t:
        for n, d in (members(parts) if members else parts):
            i = tarfile.TarInfo(n)
            i.size = len(d)
            t.addfile(i, io.BytesIO(d))
    return b.getvalue()


flip = bytearray(raw)
flip[len(raw) // 2] ^= 1
refused('one bit changed', bytes(flip), 'damaged')
refused('cut in half', raw[:len(raw) // 2], 'damaged|cut short|no good')
refused('not a tar', b'x' * 4096, 'no good update file')
refused('another checksum', retar({'sha256': '0' * 64}), 'damaged')
refused('says a smaller size', retar({'size': 8 * MB}), 'damaged')
refused('says a larger size', retar({'size': 24 * MB}), 'does not fit')
refused('another format', retar({'format': 2}), 'no good update file')
refused('a version with a path in it', retar({'version': '../x'}), 'no good update file')
refused('no system in it', retar(members=lambda p: p[:1]), 'damaged')
refused('a link for the system', retar(members=lambda p: [p[0], ('other', p[1][1])]), 'damaged')
s = Stick(size=12)
big = update_file('2027.03.01', 202703010000, 16)
shutil.copy(big, s.p1)
check('a system larger than the place: refused', call('install', 'stick') == (1, 'error this update does not fit this stick: write the new image instead') and s.slot(3) is None)
shutil.copy(good, s.p1)
open(s.p1 + '/klipper_stick_update_bad.tar', 'wb').write(b'junk')
check('the newest good file counts, a broken one beside it does not', json.loads(call('status')[1])['file']['version'] == '2027.03.01')

# ---- broken off, at every stage of the writing: never a half system
class Cut(Exception):
    pass


for stage, at in (('Writing', 41), ('Writing', 60), ('Writing', 75), ('Checking', 76), ('Checking', 95)):
    s = Stick()
    system_image(s.part(3), 'older', 202612010000)
    shutil.copy(good, s.p1)
    def cut(p, t):
        if t == stage and p >= at:
            raise Cut
    s.spy = cut
    try:
        call('install', 'stick')
        broke = False
    except Cut:
        broke = True
    check('cut off at %s %d %%: no system there, the running one starts' % (stage.lower(), at), broke and s.slot(3) is None and s.starts() == 2)
    s.spy = None
    check('  and the next try works', call('install', 'stick')[0] == 0 and s.starts() == 3)
s = Stick()
shutil.copy(good, s.p1)
real = U.run
def cut_run(*a):
    if a[0] == 'e2fsck':
        os._exit(7)                      # the power goes
    return real(*a)
pid = os.fork()
if pid == 0:
    U.run = cut_run
    sys.stdout = open(os.devnull, 'w')
    call('install', 'stick')
    os._exit(0)
os.waitpid(pid, 0)
check('power cut in the last check: a whole system, but the running one starts', s.slot(3) == ('2027.02.01', 0, 'good', 0) and s.starts() == 2)
check('  GO BACK to it then is a trial', call('back')[0] == 0 and s.slot(3) == ('2027.02.01', 1, 'new', 0))

# ---- the printer is in use
s = Stick()
shutil.copy(good, s.p1)
s.busy = 'a print is running'
check('while printing: refused, nothing written', call('install', 'stick') == (1, 'error not now: a print is running') and not glob.glob(U.DATA + '/config_before_update/*'))
s.busy = None
for stage, at, touched in (('Checking the file', 20, False), ('Writing', 41, True), ('Checking', 76, True), ('Checking', 95, True)):
    s = Stick()
    shutil.copy(good, s.p1)
    def start_print(p, t):
        if t == stage and p >= at:
            s.busy = 'a print is running'
    s.spy = start_print
    rc, last = call('install', 'stick')
    check('a print that starts at %s %d %%: stops there' % (stage.lower(), at), rc == 1 and last.startswith('error not now') and s.said[-1][0] <= max(at + 20, 40) and
          s.slot(3) is None and (open(s.part(3), 'rb').read(5) == b'empty') != touched and s.starts() == 2)
# what counts as in use: the real question, Moonraker played here
answers = []
class M(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        p, i = answers[0] if len(answers) == 1 else answers.pop(0)
        b = json.dumps({'result': {'status': {'print_stats': {'state': p}, 'idle_timeout': {'state': i}}}}).encode()
        self.send_response(200)
        self.send_header('Content-Length', str(len(b)))
        self.end_headers()
        self.wfile.write(b)

    def log_message(self, *a):
        pass


moon = http.server.ThreadingHTTPServer(('127.0.0.1', 0), M)
threading.Thread(target=moon.serve_forever, daemon=True).start()
V = importlib.util.module_from_spec(spec)
spec.loader.exec_module(V)
V.API, V.time.sleep, slept = 'http://127.0.0.1:%d' % moon.server_port, lambda t: None, V.time.sleep
for name, a, moves, want in (('idle', [('standby', 'Idle')], True, None), ('printing', [('printing', 'Printing')], False, 'a print is running'),
                             ('paused', [('paused', 'Idle')], False, 'a print is running'),
                             ('the dryer or a lamp, for a moment', [('standby', 'Printing'), ('standby', 'Ready')], True, None),
                             ('the dryer while it writes', [('standby', 'Printing')], False, None),
                             ('homing or heating', [('standby', 'Printing')], True, 'the printer is busy')):
    answers[:] = a
    check('in use? %s: %s' % (name, want or 'no'), V.printer_busy(moves) == want)
V.time.sleep = slept
moon.shutdown()
moon.server_close()
check('in use? no answer from Moonraker: no', V.printer_busy(True) is None)

# ---- a worn-out stick
s = Stick()
shutil.copy(good, s.p1)
def rot(p, t):
    if t == 'Writing' and p >= 75:
        with open(s.part(3), 'r+b') as f:
            f.seek(6 * MB)
            b = f.read(1)
            f.seek(6 * MB)
            f.write(bytes([b[0] ^ 1]))
s.spy = rot
rc, last = call('install', 'stick')
check('a stick that does not keep the data: ' + last, rc == 1 and 'worn out' in last and s.slot(3) is None)

# ---- a stick that gives back wrong data now and then, without an error (2X, 2027-01-01)
_read_full, _blocks = U.read_full, U.blocks


def flip(b):
    return bytes([b[0] ^ 1]) + b[1:]


def misread(at, times):
    """read_full() that is wrong `times` times at this place of partition 3."""
    left = [times]

    def f(h, n):
        here = h.tell() if getattr(h, 'name', None) == s.part(3) else None
        b = _read_full(h, n)
        if here == at and left[0]:
            left[0] -= 1
            return flip(b)
        return b
    return f


for at, times, ok, what in ((8 * MB, 1, True, 'one piece wrong once'), (4 * MB, 4, True, 'one piece wrong four times'),
                            (0, 1, True, 'the first piece wrong once'), (8 * MB, 99, False, 'a piece that stays wrong')):
    s = Stick()
    shutil.copy(good, s.p1)
    if at == 0:                                 # the last look at the first MB
        s.spy = lambda p, t: setattr(U, 'read_full', misread(0, 1)) if (p, t) == (95, 'Checking') else None
    else:
        U.read_full = misread(at, times)
    rc, last = call('install', 'stick')
    U.read_full = _read_full
    if ok:
        check('read back, %s: read again, installed: %s' % (what, last), rc == 0 and '(repeated reads: %d,' % times in last
              and s.slot(3) is not None and s.slot(3)[2] == 'new')
    else:
        check('read back, %s: refused' % what, rc == 1 and 'worn out' in last and s.slot(3) is None)


def bad_file(passes):
    """blocks() whose second piece is wrong in these passes over the file."""
    n = [0]

    def f(path, size):
        n[0] += 1
        for i, b in enumerate(_blocks(path, size)):
            yield flip(b) if i == 1 and n[0] in passes else b
    return f


for passes, ok, what in (((1,), True, 'the file read wrong once in its check: checked again, installed'),
                         ((1, 2), False, 'wrong twice: damaged, the other place untouched'),
                         ((2,), False, 'the file read wrong while writing: try again, nothing startable left')):
    s = Stick()
    shutil.copy(good, s.p1)
    before = s.sum(3)
    U.blocks = bad_file(passes)
    rc, last = call('install', 'stick')
    U.blocks = _blocks
    check(what, rc == (0 if ok else 1) and (s.slot(3) is not None) == ok
          and (ok or ('damaged' in last and s.sum(3) == before if passes == (1, 2) else 'try again' in last)))

# ---- downloads
class H(http.server.BaseHTTPRequestHandler):
    files = {}

    def do_GET(self):
        H.agent = self.headers.get('User-Agent')
        body, length = self.files.get(self.path, (None, 0))
        if body is None:
            self.send_error(404)
            return
        self.send_response(200)
        self.send_header('Content-Length', str(length))
        self.end_headers()
        with contextlib.suppress(OSError):
            self.wfile.write(body)

    def log_message(self, *a):
        pass


srv = http.server.ThreadingHTTPServer(('127.0.0.1', 0), H)
threading.Thread(target=srv.serve_forever, daemon=True).start()
base = 'http://127.0.0.1:%d' % srv.server_port
REPO_RELEASES = U.RELEASES
U.MANIFEST_URL, U.RELEASES = base + '/latest.json', base + '/rel/'
entry = {'format': 1, 'version': '2027.02.01', 'build': 202702010000, 'url': base + '/rel/v/u.tar',
         'file_size': len(raw), 'file_sha256': hashlib.sha256(raw).hexdigest()}


def serve(m, body=raw, length=None):
    j = m if isinstance(m, bytes) else json.dumps(m).encode()
    H.files = {'/latest.json': (j, len(j)), '/rel/v/u.tar': (body, len(body) if length is None else length)}


s = Stick()
serve(entry)
check('check: the published version', json.loads(call('check')[1])['version'] == '2027.02.01')
check('download and install', call('install', 'net')[0] == 0 and s.slot(3) == ('2027.02.01', 1, 'new', 0))
check('the download is removed, the request names nobody', not os.path.exists(U.DATA + '/.stick_update') and H.agent == 'klipper-stick-update')
for name, m, body, length, want in (
        ('none published yet', {'format': 1, 'version': ''}, raw, None, 'no version has been published'),
        ('breaks off', entry, raw[:100000], len(raw), 'broke off|not complete'),
        ('another file', entry, raw[:-1] + b'x', None, 'damaged'),
        ('a longer file', entry, raw + b'x', None, 'not the published file'),
        ('a shorter file', entry, raw[:-1], None, 'not complete'),
        ('an address outside our releases', dict(entry, url='http://192.0.2.1/rel/v/u.tar'), raw, None, 'not valid'),
        ('a way out of our releases', dict(entry, url=base + '/rel/../x/u.tar'), raw, None, 'not valid'),
        ('not JSON', b'<html>', raw, None, 'could not be read'),
        ('a list', b'[1]', raw, None, 'could not be read'),
        ('file gone', dict(entry, url=base + '/rel/none'), raw, None, 'GitHub'),
        ('no room', dict(entry, file_size=2047 * MB), raw, None, 'not enough room|not complete')):
    s = Stick()
    if name == 'no room':
        real = os.statvfs
        U.os.statvfs = lambda p: type('V', (), {'f_bavail': 100, 'f_frsize': 4096})
    serve(m, body, length)
    rc, last = call('install', 'net')
    if name == 'no room':
        U.os.statvfs = real
    check('download, %s: %s' % (name, last), rc == 1 and re.search(want, last) is not None and
          open(s.part(3), 'rb').read(5) == b'empty' and not os.path.exists(U.DATA + '/.stick_update'))
srv.shutdown()
srv.server_close()
rc, last = call('install', 'net')
check('no network: ' + last, rc == 1 and 'no answer from GitHub' in last)

# ---- the rest
with open(U.WORK + '/lock', 'w') as f:
    U.fcntl.flock(f, U.fcntl.LOCK_EX)
    check('a second update at the same time: refused', call('install', 'stick') == (1, 'error an update is already running'))
with open(U.WORK + '/lock', 'w') as f:
    U.fcntl.flock(f, U.fcntl.LOCK_EX)
    U.LOCK_WAIT = 10
    threading.Timer(0.5, f.close).start()
    check('a short job ends meanwhile: waited for', call('status')[0] == 0)
os.remove(U.ROOT + '/STICK_SLOT')
check('not on a stick: status is empty, install refuses', call('status') == (0, '{}') and call('install', 'stick')[0] == 1)
m = json.load(open(os.path.join(HERE, 'stick_latest.json')))
e = json.load(open(T + '/upd/stick_latest.json'))
check('the published entry names its Mainsail', e['mainsail'] == 'v2.20.0')
check('the list in the repository is one the updater takes', m['format'] == U.FORMAT and (m['version'] == '' or m['url'].startswith(REPO_RELEASES)))
check('make_stick_update.py writes such an entry', set(e) == {'format', 'version', 'build', 'mainsail', 'url', 'file_size', 'file_sha256'} and e['file_size'] == os.path.getsize(big))
shutil.rmtree(T, True)
print('FAILED: %d' % len(fails) if fails else 'PASS')
sys.exit(bool(fails))
