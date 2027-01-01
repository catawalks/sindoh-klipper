#!/usr/bin/python3
"""Update our system on the run-from-USB stick (docs/usb_stick_all_models.md,
"Updating a stick"). Runs as root inside our system, on the printer, while
it runs from the stick. Nothing here touches the printer's own flash.

    stick_update.py status             what runs, what is in the other slot
    stick_update.py check              ask GitHub for the newest version
    stick_update.py install net        download it and install it
    stick_update.py install stick      install the klipper_stick_update*.tar
                                       on the stick's first partition (the
                                       one a PC shows)
    stick_update.py back               start the other slot from now on
    stick_update.py stay               keep starting this one (undoes "back"
                                       or an installed update)
    stick_update.py good               this version has come up (screen app)

The stick holds the system twice, on partitions 2 and 3 ("slots"). An update
is written to the slot that is NOT running:
  1. the file is checked as a whole before anything is written;
  2. the slot is made invalid (its first MB zeroed);
  3. everything but the first MB is written, then read back and compared
     (a piece that differs is read again: see write_image);
  4. the first MB is written: only now is it a file system again;
  5. it is checked (e2fsck) and marked new, with a higher number.
The start script on partition 1 starts the slot with the higher number. Each
printer tries a new one out for itself: after three of its starts that did
not reach "good" it starts the other slot. A power cut
or a pulled stick at any point leaves the running slot as it was. Printers'
settings are on partition 4 and are not touched.

An update file is a tar with two members: stick_update.json (format,
version, build, size and sha256 of the image) and system.img.xz (partition
2 of a stick image). make_stick_update.py makes it.

Progress goes to stdout as lines "progress PERCENT text"; the last line is
"done ..." or "error ...". Used by the touch screen app (SYSTEM, UPDATE).

SPDX-License-Identifier: GPL-3.0-or-later
"""
import contextlib, fcntl, glob, hashlib, json, lzma, os, re, shutil, stat, subprocess, sys, tarfile, time
import http.client, urllib.error, urllib.request

FORMAT = 1
WORN = 'the stick did not keep what was written: it may be worn out'
MANIFEST_URL = ('https://raw.githubusercontent.com/catawalks/sindoh-klipper/main/'
                'install/x1/usb/stick_latest.json')
RELEASES = 'https://github.com/catawalks/sindoh-klipper/releases/download/'
LABEL = b'klip-root'
SLOTS = (2, 3)
MB = 1 << 20
CHUNK = 4 * MB
READS = 5                               # how often a piece that reads wrong is read
ROOT = '/'                              # our system (the tests put it elsewhere)
SYS_BLOCK = '/sys/block'
WORK = '/run/dp200/stick_update'        # RAM: device nodes, mount points
DATA = '/home/klipper/printer_data'     # this printer's folder (partition 4)
API = 'http://127.0.0.1:7125'
NET_ADDRESS = '/sys/class/net/eth0/address'
LOCK_WAIT = 15.0                        # s to wait for a short job (status, good) to end
WATCH = 4.0                             # s between looks at the printer during an install
MAINSAIL = r'^v[0-9][0-9A-Za-z._-]{0,20}\Z' # the web page's version in an update: only shown
FILE_GLOB = 'klipper_stick_update*.tar'
AGENT = {'User-Agent': 'klipper-stick-update'}


class UpdateError(Exception):
    pass


def say(pct, text):
    print('progress %d %s' % (pct, text), flush=True)


def run(*cmd):
    p = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=900)
    return p.returncode, p.stdout.decode('utf-8', 'replace').strip()


# ---- the stick --------------------------------------------------------------
def _read(path, default=''):
    try:
        with open(path) as f:
            return f.read().strip()
    except OSError:
        return default


def own_partition():
    """(disk, partition number) our system runs from, e.g. ('sda', 2), or
    None when it does not run from one of a stick's two slots."""
    if not os.path.exists(os.path.join(ROOT, 'STICK_SLOT')):
        return None
    d = os.stat(ROOT).st_dev
    want = '%d:%d' % (os.major(d), os.minor(d))
    for p in glob.glob(os.path.join(SYS_BLOCK, 'sd*', 'sd*', 'dev')):
        if _read(p) == want:
            part = os.path.basename(os.path.dirname(p))
            m = re.match(r'^(sd[a-z]+)(\d+)$', part)
            if m and int(m.group(2)) in SLOTS:
                return m.group(1), int(m.group(2))
    return None


def part_info(disk, n):
    """(major, minor, bytes) of a partition, or None."""
    base = os.path.join(SYS_BLOCK, disk, '%s%d' % (disk, n))
    m = re.match(r'^(\d+):(\d+)$', _read(os.path.join(base, 'dev')))
    size = _read(os.path.join(base, 'size'))
    return (int(m.group(1)), int(m.group(2)), int(size) * 512) if m and size.isdigit() else None


def node(disk, n):
    """A device node of our own for a partition (our /dev has none)."""
    info = part_info(disk, n)
    if not info:
        raise UpdateError('partition %d of the stick is missing' % n)
    os.makedirs(WORK, exist_ok=True)
    path = os.path.join(WORK, 'part%d' % n)
    with contextlib.suppress(FileNotFoundError):
        os.remove(path)
    os.mknod(path, 0o600 | stat.S_IFBLK, os.makedev(info[0], info[1]))
    return path


@contextlib.contextmanager
def mounted(dev, fstypes, rw=False):
    """Mount a partition of the stick for a moment."""
    mp = os.path.join(WORK, 'mnt')
    os.makedirs(mp, exist_ok=True)
    opts = ('rw' if rw else 'ro') + ',nosuid,nodev,noexec,noatime'
    out = ''
    for t in fstypes:
        rc, out = run('mount', '-t', t, '-o', opts, dev, mp)
        if rc == 0:
            break
    else:
        raise UpdateError('could not read the stick: %s' % (out.splitlines() or ['mount failed'])[-1])
    try:
        yield mp
    finally:
        for i in range(5):
            rc, out = run('umount', mp)
            if rc == 0:
                break
            time.sleep(1)
        else:
            raise UpdateError('the stick partition stayed busy: %s' % out)


EXT = ('ext4', 'ext3')                  # the 3.2 kernel's ext4 is a module: then ext3


def has_label(dev):
    """Is there one of our systems (ext2/3/4 magic, label klip-root)?"""
    try:
        with open(dev, 'rb') as f:
            head = f.read(2048)
    except OSError:
        return False
    return head[1080:1082] == b'\x53\xef' and head[1144:1160].split(b'\0')[0] == LABEL


def read_kv(path):
    out = {}
    for line in _read(path).splitlines():
        k, _, v = line.partition('=')
        out[k.strip()] = v.strip()
    return out


def _int(v):
    return int(v) if re.match(r'^\d{1,14}$', str(v or '')) else 0


def trial_file(root):
    """This printer's experience with a version (the start script's ID)."""
    mac = _read(NET_ADDRESS).replace(':', '').lower()
    return os.path.join(root, 'STICK_TRIAL', mac if re.match(r'^[0-9a-f]{12}$', mac) else 'nomac')


def slot_state(root):
    """state is this printer's: 'good', or 'new' with the starts so far."""
    s, v = read_kv(os.path.join(root, 'STICK_SLOT')), read_kv(os.path.join(root, 'stick/VERSION'))
    trial = _read(trial_file(root))
    new = s.get('state') == 'new' and trial != 'good'
    return {'seq': _int(s.get('seq')), 'state': 'new' if new else 'good', 'tries': _int(trial) if new else 0,
            'version': v.get('version') or '-', 'build': _int(v.get('build'))}


def write_slot(root, seq, state):
    write_file(os.path.join(root, 'STICK_SLOT'), 'seq=%d\nstate=%s\n' % (seq, state))


def write_file(path, text):
    root = os.path.dirname(path)
    os.makedirs(root, exist_ok=True)
    with open(path + '.new', 'w') as f:
        f.write(text)
        f.flush()
        os.fsync(f.fileno())
    os.replace(path + '.new', path)
    d = os.open(root, os.O_RDONLY)
    try:
        os.fsync(d)
    finally:
        os.close(d)
    os.sync()


def other_slot(disk, n):
    """The other slot's state, or None when nothing usable is in it."""
    o = SLOTS[0] + SLOTS[1] - n
    dev = node(disk, o)
    if not has_label(dev):
        return None
    with mounted(dev, EXT) as mp:
        if not os.path.exists(os.path.join(mp, 'KLIPPER_USB')):
            return None
        return slot_state(mp)


def on_partition1(disk):
    """(file name, header) of the newest good update file on partition 1."""
    best = None
    with mounted(node(disk, 1), ('vfat',)) as mp:
        for p in glob.glob(os.path.join(glob.escape(mp), FILE_GLOB)):
            with contextlib.suppress(UpdateError, OSError, tarfile.TarError):
                h = read_header(p)
                if best is None or h['build'] > best[1]['build']:
                    best = (os.path.basename(p), h)
    return best


def status(look=True):
    """What the UPDATE page shows; {} when not running from a stick."""
    own = own_partition()
    if not own:
        return {}
    st = slot_state(ROOT)
    st.update(slot=own[1], other=None, file=None, problem=None, lost=data_on_slot())
    if look:
        try:
            st['other'] = other_slot(*own)
            f = on_partition1(own[0])
            if f:
                st['file'] = dict(f[1], name=f[0])
        except UpdateError as e:
            st['problem'] = str(e)
    return st


# ---- update files -----------------------------------------------------------
def check_header(h):
    if not isinstance(h, dict) or h.get('format') != FORMAT:
        raise UpdateError('this update needs a newer stick: write the new image instead')
    if not (re.match(r'^[0-9A-Za-z._-]{1,32}$', str(h.get('version', '')))
            and type(h.get('build')) is int and 0 < h['build'] < 10 ** 14
            and type(h.get('size')) is int and h['size'] > 2 * MB and h['size'] % MB == 0
            and re.match(r'^[0-9a-f]{64}$', str(h.get('sha256', '')))):
        raise UpdateError('the update file is damaged (its description)')
    out = {k: h[k] for k in ('format', 'version', 'build', 'size', 'sha256')}
    if re.match(MAINSAIL, str(h.get('mainsail', ''))):
        out['mainsail'] = h['mainsail']         # only shown
    return out


def read_header(path):
    with tarfile.open(path, 'r:') as t:
        m = t.next()
        if m is None or m.name != 'stick_update.json' or not m.isfile() or m.size > 65536:
            raise UpdateError('not an update file for this stick')
        try:
            return check_header(json.loads(t.extractfile(m).read().decode('utf-8')))
        except ValueError:
            raise UpdateError('the update file is damaged (its description)')


@contextlib.contextmanager
def image_stream(path):
    """The system image in an update file, unpacked while it is read."""
    with tarfile.open(path, 'r:') as t:
        t.next()
        m = t.next()
        if m is None or m.name != 'system.img.xz' or not m.isfile():
            raise UpdateError('the update file is damaged (no system in it)')
        with lzma.open(t.extractfile(m), 'rb') as f:
            yield f


def read_full(f, n):
    """n bytes, or fewer only at the end."""
    buf = bytearray()
    while len(buf) < n:
        b = f.read(n - len(buf))
        if not b:
            break
        buf += b
    return bytes(buf)


def blocks(path, size):
    """The image in CHUNK pieces; it must be exactly `size` bytes."""
    with image_stream(path) as f:
        left = size
        try:
            while left:
                b = read_full(f, min(CHUNK, left))
                if not b:
                    raise UpdateError('the update file is cut short')
                left -= len(b)
                yield b
            if f.read(1):
                raise UpdateError('the update file is damaged (too long)')
        except (lzma.LZMAError, EOFError):
            raise UpdateError('the update file is damaged')


# ---- GitHub -----------------------------------------------------------------
def fetch_manifest():
    """The newest published version, or None when there is none yet."""
    with urllib.request.urlopen(urllib.request.Request(MANIFEST_URL, headers=AGENT), timeout=20) as r:
        raw = r.read(65537)
    try:
        m = json.loads(raw.decode('utf-8')) if len(raw) <= 65536 else None
    except ValueError:
        m = None
    if not isinstance(m, dict):
        raise UpdateError('the version list could not be read')
    if not m.get('version'):
        return None
    if m.get('format') != FORMAT:
        raise UpdateError('the newest version needs a new stick image')
    if not (re.match(r'^[0-9A-Za-z._-]{1,32}$', str(m['version']))
            and type(m.get('build')) is int and type(m.get('file_size')) is int
            and 0 < m['file_size'] < 2048 * MB
            and re.match(r'^[0-9a-f]{64}$', str(m.get('file_sha256', '')))
            and str(m.get('url', '')).startswith(RELEASES) and '..' not in m['url']):
        raise UpdateError('the version list is not valid')
    if not re.match(MAINSAIL, str(m.get('mainsail', ''))):
        m.pop('mainsail', None)
    return m


def download(m, lo, hi):
    """The published file, checked, into this printer's folder."""
    d = os.path.join(DATA, '.stick_update')
    shutil.rmtree(d, ignore_errors=True)        # what an interrupted download left
    os.makedirs(d)
    v = os.statvfs(d)
    if v.f_bavail * v.f_frsize < m['file_size'] + 50 * MB:
        shutil.rmtree(d, ignore_errors=True)
        raise UpdateError('not enough room on the stick for the download (%d MB): delete print files'
                          % (m['file_size'] // MB + 50))
    path, h, got = os.path.join(d, 'update.tar'), hashlib.sha256(), 0
    try:
        with urllib.request.urlopen(urllib.request.Request(m['url'], headers=AGENT), timeout=60) as r, \
                open(path, 'wb') as f:
            while True:
                b = r.read(256 * 1024)
                if not b:
                    break
                got += len(b)
                if got > m['file_size']:
                    raise UpdateError('the download is not the published file (too long)')
                h.update(b)
                f.write(b)
                check_idle(now=False)
                say(lo + (hi - lo) * got // m['file_size'], 'Downloading')
            f.flush()
            os.fsync(f.fileno())
        if got != m['file_size'] or h.hexdigest() != m['file_sha256']:
            raise UpdateError('the download is not complete or damaged: try again')
    except BaseException:
        shutil.rmtree(d, ignore_errors=True)
        raise
    return path


# ---- installing -------------------------------------------------------------
def printer_busy(moves=False):
    """Why the printer must not be disturbed now, or None: a print or, with
    `moves`, anything Klipper does for more than a moment (the dryer and a
    lamp switch look busy for under a second). Without an answer from
    Moonraker an update is allowed: it may be the repair."""
    try:
        with urllib.request.urlopen(API + '/printer/objects/query?print_stats&idle_timeout', timeout=5) as r:
            s = json.load(r)['result']['status']
    except Exception:
        return None
    if (s.get('print_stats') or {}).get('state') in ('printing', 'paused'):
        return 'a print is running'
    if moves and (s.get('idle_timeout') or {}).get('state') == 'Printing':
        if moves is not True and moves <= 1:
            return 'the printer is busy'
        time.sleep(1.2)
        return printer_busy(3 if moves is True else moves - 1)
    return None


looked = [0.0]


def check_idle(moves=False, now=True):
    """Stop the install when the printer is needed. now=False: for loops,
    looks at most every WATCH seconds."""
    if not now and time.monotonic() - looked[0] < WATCH:
        return
    looked[0] = time.monotonic()
    b = printer_busy(moves)
    if b:
        raise UpdateError('not now: %s' % b)


def data_on_slot():
    """Are this printer's settings in the running slot? The start script
    puts them there when partition 4 cannot be used; an update would leave
    them behind."""
    return os.stat(DATA).st_dev == os.stat(ROOT).st_dev


def keep_config(version):
    """This printer's settings files as they are now, for the way back
    (the last three are kept)."""
    d = os.path.join(DATA, 'config_before_update')
    try:
        os.makedirs(d, exist_ok=True)
        path = os.path.join(d, '%s_from_%s.tar.gz' % (time.strftime('%Y%m%d-%H%M%S'), version))
        try:
            with tarfile.open(path + '.tmp', 'w:gz') as t:
                t.add(os.path.join(DATA, 'config'), 'config')
            os.replace(path + '.tmp', path)
        finally:
            with contextlib.suppress(FileNotFoundError):
                os.remove(path + '.tmp')
        # (not by name alone: a printer without a network starts in the past)
        for old in sorted(p for p in glob.glob(os.path.join(glob.escape(d), '*.tar.gz')) if p != path)[:-2]:
            os.remove(old)
    except OSError as e:
        raise UpdateError('could not save the settings first: %s' % e)


def drop_cache(f):
    """So that reading back reads the stick, not our memory."""
    os.fsync(f.fileno())
    os.posix_fadvise(f.fileno(), 0, 0, os.POSIX_FADV_DONTNEED)
    with contextlib.suppress(OSError):
        with open('/proc/sys/vm/drop_caches', 'w') as c:
            c.write('1\n')


def check_file(path, h):
    """Step 1: the whole file, before the other slot is given up. Returns
    the digest of every CHUNK of the system in it."""
    for t in range(2):                          # a stick can read wrong once (see write_image)
        whole, sums, pos = hashlib.sha256(), [], 0
        try:
            for b in blocks(path, h['size']):
                whole.update(b)
                sums.append(hashlib.sha256(b).digest())
                pos += len(b)
                check_idle(now=False)
                say(20 + 20 * pos // h['size'], 'Checking the file')
            if whole.hexdigest() == h['sha256']:
                return sums
        except UpdateError as e:
            if t or 'damaged' not in str(e):
                raise
        with open(path, 'rb') as f:
            drop_cache(f)
    raise UpdateError('the update file is damaged')


def write_image(dev, path, size, sums):
    """Steps 2 to 4 of the description at the top. The first stick tried in
    a printer (2X, 2027-01-01) kept every byte, but now and then, about once
    in 5 GB, gave back a wrong piece without an error. So a piece that
    differs is read again, and only one that stays wrong is a failure.
    Returns how many times that was needed."""
    with open(dev, 'r+b', buffering=0) as f:
        def put(at, data):
            f.seek(at)
            view = memoryview(data)
            while view:
                view = view[f.write(view):]

        put(0, bytes(MB))
        os.fsync(f.fileno())
        since = 0
        for i, b in enumerate(blocks(path, size)):
            if hashlib.sha256(b).digest() != sums[i]:
                raise UpdateError('the stick gave back wrong data while the update file was read: try again')
            if i == 0:
                head = b[:MB]
                put(MB, b[MB:])
            else:
                put(i * CHUNK, b)
            since += len(b)
            if since >= 16 * MB:                # never much unwritten data in memory
                since = 0
                os.fsync(f.fileno())
            check_idle(now=False)
            say(40 + 35 * min((i + 1) * CHUNK, size) // size, 'Writing')
        drop_cache(f)
        again = 0
        for i, want in enumerate(sums):
            at = i * CHUNK
            n = min(CHUNK, size - at)
            for t in range(READS):
                if t:
                    again += 1
                    os.posix_fadvise(f.fileno(), at, n, os.POSIX_FADV_DONTNEED)
                f.seek(at)
                b = read_full(f, n)
                if len(b) != n:
                    raise UpdateError('the stick could not be read back')
                if i == 0:
                    b = head + b[MB:]           # (the first MB is not written yet)
                if hashlib.sha256(b).digest() == want:
                    break
            else:
                raise UpdateError(WORN)
            check_idle(now=False)
            say(75 + 20 * (at + n) // size, 'Checking')
        put(0, head)
        for t in range(READS):
            drop_cache(f)
            f.seek(0)
            if read_full(f, MB) == head:
                return again + t
        put(0, bytes(MB))
        os.fsync(f.fileno())
        raise UpdateError(WORN)


def spoil(dev):
    with contextlib.suppress(OSError):
        with open(dev, 'r+b', buffering=0) as f:
            f.write(bytes(MB))
            os.fsync(f.fileno())


def install(source):
    own = own_partition()
    if not own:
        raise UpdateError('this system does not run from an update-capable stick')
    disk, n = own
    o = SLOTS[0] + SLOTS[1] - n
    me = slot_state(ROOT)
    check_idle(moves=True)
    if data_on_slot():
        raise UpdateError('the settings partition of this stick cannot be used, so an update would lose your settings')
    say(0, 'Starting')
    if me['state'] == 'new':
        last = other_slot(disk, n)
        if last and last['state'] == 'good':
            # it would be overwritten, and with it the only version that works
            raise UpdateError('version %s has not come up yet: try again once Klipper is ready, or go back to %s'
                              % (me['version'], last['version']))
    with contextlib.suppress(OSError):
        os.nice(19)                             # Klipper goes first
    with contextlib.ExitStack() as done:
        if source == 'net':
            m = fetch_manifest()
            if not m:
                raise UpdateError('no version has been published yet')
            path = download(m, 1, 20)
            done.callback(shutil.rmtree, os.path.dirname(path), True)
        else:
            mp = done.enter_context(mounted(node(disk, 1), ('vfat',)))
            found = []
            for p in glob.glob(os.path.join(glob.escape(mp), FILE_GLOB)):
                with contextlib.suppress(UpdateError, OSError, tarfile.TarError):
                    found.append((read_header(p)['build'], p))
            if not found:
                raise UpdateError('no good update file on the stick')
            path = max(found)[1]
        h = read_header(path)
        info = part_info(disk, o)
        if not info or info[2] < h['size']:
            raise UpdateError('this update does not fit this stick: write the new image instead')
        sums = check_file(path, h)
        keep_config(me['version'])
        check_idle()                            # the last look before the other slot is given up
        # (mounted() uses one mount point: the slot's comes after partition 1)
        dev = node(disk, o)
        again = write_image(dev, path, h['size'], sums)
    try:
        check_idle()
        rc, out = run('e2fsck', '-fn', dev)
        if rc != 0:                             # (read wrong? once more, from the stick)
            with open(dev, 'rb') as f:
                drop_cache(f)
            rc, out = run('e2fsck', '-fn', dev)
        if rc != 0:
            raise UpdateError('the new system failed its check')
        with mounted(dev, EXT, rw=True) as mp:
            if slot_state(mp)['build'] != h['build'] or not os.path.exists(os.path.join(mp, 'KLIPPER_USB')):
                raise UpdateError('the new system is not what the file says')
            write_slot(mp, me['seq'] + 1, 'new')
    except BaseException:
        spoil(dev)
        raise
    return 'version %s is installed: switch the printer off and on to start it%s' % (
        h['version'], ' (repeated reads: %d, this stick reads unreliably)' % again if again else '')


def back():
    """From the next start on, the other slot."""
    own = own_partition()
    if not own:
        raise UpdateError('this system does not run from an update-capable stick')
    me, o = slot_state(ROOT), other_slot(*own)
    if not o:
        raise UpdateError('there is no other version on the stick')
    with mounted(node(own[0], SLOTS[0] + SLOTS[1] - own[1]), EXT, rw=True) as mp:
        # tried out like a new one, also when it worked before: the settings
        # may have changed since. If it does not come up, this one runs again
        with contextlib.suppress(FileNotFoundError):
            os.remove(trial_file(mp))
        write_slot(mp, max(me['seq'], o['seq']) + 1, 'new')
    return 'version %s starts when the printer is switched off and on' % o['version']


def stay():
    own = own_partition()
    if not own:
        raise UpdateError('this system does not run from an update-capable stick')
    me, o = slot_state(ROOT), other_slot(*own)
    if me['state'] == 'new':                    # its starts from the beginning, as with back
        with contextlib.suppress(FileNotFoundError):
            os.remove(trial_file(ROOT))
    write_slot(ROOT, max(me['seq'], o['seq'] if o else 0) + 1,
               'new' if read_kv(os.path.join(ROOT, 'STICK_SLOT')).get('state') == 'new' else 'good')
    return 'version %s stays' % me['version']


def good():
    if not own_partition():
        return 'not on a stick'
    me = slot_state(ROOT)
    if me['state'] != 'good':
        write_file(trial_file(ROOT), 'good\n')
    return 'version %s is good' % me['version']


@contextlib.contextmanager
def locked():
    os.makedirs(WORK, exist_ok=True)
    with open(os.path.join(WORK, 'lock'), 'w') as f:
        end = time.monotonic() + LOCK_WAIT
        while True:
            try:
                fcntl.flock(f, fcntl.LOCK_EX | fcntl.LOCK_NB)
                break
            except OSError:
                if time.monotonic() > end:
                    raise UpdateError('an update is already running')
                time.sleep(0.2)
        yield


def main(argv):
    cmd = argv[:1] and argv[0]
    try:
        with locked():
            if cmd == 'status':
                print(json.dumps(status()))
                return 0
            if cmd == 'check':
                print(json.dumps(fetch_manifest()))
                return 0
            if cmd == 'install' and argv[1:] in (['net'], ['stick']):
                msg = install(argv[1])
            elif cmd == 'back':
                msg = back()
            elif cmd == 'stay':
                msg = stay()
            elif cmd == 'good':
                msg = good()
            else:
                print(__doc__)
                return 2
        print('done ' + msg, flush=True)
        return 0
    except UpdateError as e:
        print('error %s' % e, flush=True)
    except urllib.error.URLError as e:
        print('error no answer from GitHub (%s)' % getattr(e, 'reason', e), flush=True)
    except http.client.HTTPException as e:
        print('error the download broke off (%s): try again' % type(e).__name__, flush=True)
    except tarfile.TarError:
        print('error the update file is damaged', flush=True)
    except OSError as e:
        print('error %s' % (e.strerror or e), flush=True)
    return 1


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
