#!/usr/bin/env python3
"""Make the update archive for an installed 3DWOX 1X, or with --root the
install archive for one that has Sindoh's firmware only
(docs/1x_install_plan.md).

    python -I make_update_1x.py --klipper DIR (--fw DIR | --no-fw) --out DIR
                                [--upctool FILE] [--moonraker DIR]
                                [--root FILE [--stock DIR]... [--private FILE]]

  --klipper    a checkout of the fork (klipper/get_fork.sh makes one). The
               commit in klipper/FORK is packed from its history, whatever
               the files in the checkout look like: klippy/ and scripts/
  --fw         the folder build_fw_6270.sh wrote (klipper_x1_io.bin,
               klipper_x1_fm.bin, SOURCE), of the same fork commit
  --no-fw      leave the firmware as it is on the printer
  --upctool    a new stage/bin/upctool (static ARM build of host/upctool.c)
  --moonraker  a Moonraker checkout: its HEAD is packed. Only when the
               printer's Python environment has what that version needs.
  --root       a clean archive of our Debian root (make_stick_root.sh on a
               1X): the INSTALL archive is made, from this root with
               everything above put in place of what it had
  --stock, --private   for the check of the install archive
               (check_stick_root.py): folders with Sindoh's files, none of
               which may be in it; a file ("-": stdin) with one text per
               line that may be nowhere in it (this printer's serial number,
               network names)

Writes OUT/x1_klipper_update.tar.gz and OUT/x1_klipper_update.info; both go
next to unmistakable_klipper_update_1x.she (pack_usb.py --model 1x-update)
in the stick's _update_rodin_1x folder. Everything else comes from this
checkout: the start scripts, the 1X configs, the screen app, the network
scripts. In the archive: UNITS (what is exchanged as a whole, one path per
line), MANIFEST.md5 (every file) and files/ (paths under
/userdata/klipper). Runs on Windows and Linux.

With --root: OUT/x1_klipper_install.tar.gz and .info, for
unmistakable_klipper_install_1x.she (--model 1x-install). In it:
MANIFEST.md5 and files/ with boot.sh and the whole root/. Not taken from the
root: settings, saved values, print files, logs, network files, start
scripts, test configs, the Klipper checkout. The finished archive is checked
once more, and deleted when something is in it that must not leave a printer.

SPDX-License-Identifier: GPL-3.0-or-later
"""
import argparse
import datetime
import gzip
import hashlib
import io
import os
import posixpath
import re
import subprocess
import sys
import tarfile

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.dont_write_bytecode = True
import check_stick_root  # noqa: E402

PORT = os.path.normpath(os.path.join(HERE, "..", "..", ".."))
NAME = "x1_klipper_update"
INSTALL_NAME = "x1_klipper_install"
KHOME = "root/home/klipper/"
# where each file of this checkout lives under /userdata/klipper. Never
# here: printer_data (the owner's), etc/dp200 but for "build", ssh.
FILES = {"boot.sh": "install/x1/x1_hook.sh"}
for f in ("x1_boot.sh", "x1_stage4.sh", "x1_web.sh", "x1_stop.sh", "x1_machine_cfg.sh", "x1_moonraker.conf"):
    FILES["root/stage/" + f] = "install/x1/" + f
for f in ("printer.cfg", "x1_printer.cfg", "x1_macros.cfg"):      # printer.cfg: the template for a first start
    FILES["root/stage/" + f] = "klipper/config/x1/" + f
for f in ("x1_tmc.py", "x1_query.py", "x1_gcode.py", "x1_estopd.py"):
    FILES["root/stage/" + f] = "tools/" + f
FILES["root/stage/dp200-power-request"] = "install/rootfs/usr/local/sbin/dp200-power-request"
FILES["root/stage/sudo-standin"] = "install/rootfs/usr/local/lib/dp200/sudo-standin"
for f in ("dp200-wifi.sh", "dp200-wifi-action.sh", "dp200-netd.sh"):
    FILES["root/dp200/" + f] = "install/printer/" + f
for f in ("dp200_screen.py", "dp200_net.py", "dp200_wifi.py", "printer_name.py"):
    FILES["root/usr/local/bin/" + f] = "install/display/" + f
# keys, networks, passwords: as in pack_usb.py, but values only (the
# scripts here read and write such lines, they never hold one)
SECRET = re.compile(rb"(ssh-(rsa|ed25519)|ecdsa-sha2-nistp\d+) AAAA|BEGIN [A-Z ]*PRIVATE KEY|^\s*psk=[0-9a-f]{64}", re.M)
GOOD_PATH = re.compile(r"[A-Za-z0-9_./+-]+\Z")
# what an install archive does not take from the given root: what comes from
# this checkout and the fork, and everything a system in use adds
UPCTOOL = "stage/bin/upctool"
NOT_FROM_ROOT = re.compile(
    r"(stage|dp200|etc/dp200|root|mnt|media|lost\+found|home/klipper/klipper|home/klipper/printer_data)(/|$)|"
    r"(proc|sys|dev|run|tmp|var/tmp|var/cache/apt/archives|var/lib/apt/lists)/.|"
    r"etc/(resolv\.conf|hostname|machine-id|localtime|timezone)$|"
    r"home/klipper/(x1_[^/]*\.py|\.cache|\.bash_history)(/|$)|"
    r"usr/local/s?bin/(.*\.prev|.*\.before_.*|__pycache__.*)$")
EMPTY_DIRS = ("proc", "sys", "dev", "run", "tmp", "var/tmp", "var/log", "root", "mnt", "stage", "dp200", "etc/dp200",
              "home/klipper/printer_data", "home/klipper/printer_data/config", "home/klipper/printer_data/gcodes",
              "home/klipper/printer_data/logs", "home/klipper/printer_data/comms")
DIR_MODES = {"tmp": 0o1777, "var/tmp": 0o1777, "root": 0o700}
# without these it is not our root, or not one that can build and start Klipper
NEEDED = ("usr/bin/python3", "usr/bin/tar", "usr/bin/gcc", "usr/bin/su", "usr/sbin/nginx", "etc/passwd",
          "home/klipper/klippy-env/bin/python", "home/klipper/moonraker-env/bin/python",
          "home/klipper/moonraker/moonraker/server.py", "home/klipper/mainsail/index.html", UPCTOOL)


def git(d, *args, text=True):
    r = subprocess.run(["git", "-c", "core.autocrlf=false", "-c", "core.eol=lf", "-C", d, *args],
                       stdout=subprocess.PIPE, check=True)
    return r.stdout.decode().strip() if text else r.stdout


def from_git(d, commit, paths, unit, version_file):
    """The files of a commit as {path: (data, mode, mtime)}, plus the
    .version file Klipper and Moonraker read when there is no .git."""
    out = {}
    with tarfile.open(fileobj=io.BytesIO(git(d, "archive", "--format=tar", commit, *paths, text=False))) as t:
        for m in t:
            if m.isfile():
                out[unit + "/" + m.name] = (t.extractfile(m).read(), 0o755 if m.mode & 0o100 else 0o644, m.mtime)
            elif not m.isdir():
                sys.exit("%s: %s is a link: not supported" % (d, m.name))
    v = git(d, "describe", "--always", "--tags", "--long", commit)
    out[unit + "/" + version_file] = ((v + "\n").encode(), 0o644, int(git(d, "log", "-1", "--format=%ct", commit)))
    return out


def arm(name, data):
    if data[:4] != b"\x7fELF" or data[18:20] != b"\x28\x00":
        sys.exit("%s is not an ARM program" % name)
    return data


def blocks(size):
    return (size + 4095) // 4096 * 4


def owner(p):
    return 1000 if p.startswith(KHOME) or p + "/" == KHOME else 0


def add_file(t, name, data, mode, mtime, uid):
    i = tarfile.TarInfo(name)
    i.size, i.mode, i.mtime, i.uid, i.gid = len(data), mode, mtime, uid, uid
    t.addfile(i, io.BytesIO(data))


def add_root(t, root, files, now):
    """The install archive's content: the root archive with files put over it.
    Returns (KB on the printer, number of links, number of files)."""
    seen, sums, kb, links = set(), [], 0, 0

    def folder(p, mode=0o755, mtime=now, uid=None, gid=None):
        nonlocal kb
        if p in seen or p == "files":
            return
        folder(posixpath.dirname(p))
        seen.add(p)
        i = tarfile.TarInfo(p)
        i.type, i.mode, i.mtime = tarfile.DIRTYPE, mode, mtime
        i.uid = i.gid = owner(p[6:])
        if uid is not None:
            i.uid, i.gid = uid, gid
        t.addfile(i)
        kb += 4

    have = set()
    with tarfile.open(root, "r|gz") as src:
        for m in src:
            p = posixpath.normpath(m.name)
            if p == ".":
                continue
            if p.startswith(("/", "..")) or re.search(r"[\\\x00-\x1f\x7f]", p):
                sys.exit("%s: not a path for the archive: %r" % (root, p))
            have.add(p)
            if p == UPCTOOL and "root/" + p not in files and m.isreg():
                files["root/" + p] = (arm(p, src.extractfile(m).read()), 0o755, now)
            if NOT_FROM_ROOT.match(p) or "root/" + p in files or (p.startswith("var/log/") and not m.isdir()):
                continue
            q = "files/root/" + p
            # (owners by number, without names: the stock tar would look the
            # names up in Sindoh's own list. Ids of the PC that packed the
            # root become root's.)
            uid, gid = (0, 0) if m.uid > 60000 else (m.uid, m.gid)
            if m.isdir():
                folder(q, DIR_MODES.get(p, m.mode), m.mtime, uid, gid)
                continue
            if q in seen:
                sys.exit("%s: %s is in it twice" % (root, p))
            folder(posixpath.dirname(q))
            i = tarfile.TarInfo(q)
            i.mode, i.mtime, i.uid, i.gid, i.type = m.mode, m.mtime, uid, gid, m.type
            data = None
            if m.isreg():
                data = src.extractfile(m).read()
                i.size, i.type = len(data), tarfile.REGTYPE
                kb += blocks(i.size)
                sums.append((hashlib.md5(data).hexdigest(), q))
            elif m.issym():
                i.linkname = m.linkname
                links += 1
            elif m.islnk():
                i.linkname = "files/root/" + posixpath.normpath(m.linkname)
                md5 = next((s for s, n in sums if n == i.linkname), None)
                if not md5:
                    sys.exit("%s: %s is a link to a file that is not packed" % (root, p))
                sums.append((md5, q))
            else:
                sys.exit("%s: %s is neither a file nor a folder nor a link" % (root, p))
            seen.add(q)
            t.addfile(i, io.BytesIO(data) if data is not None else None)
    missing = [p for p in NEEDED if p not in have and "root/" + p not in files]
    if missing:
        sys.exit("%s is not a root of ours: no %s" % (root, ", ".join(missing)))
    for p in EMPTY_DIRS:
        folder("files/root/" + p, DIR_MODES.get(p, 0o755))
    for p, (data, mode, mtime) in files.items():
        folder(posixpath.dirname("files/" + p))
        add_file(t, "files/" + p, data, mode, mtime, owner(p))
        kb += blocks(len(data))
        sums.append((hashlib.md5(data).hexdigest(), "files/" + p))
    lines = sorted(("%s  ./%s\n" % (s, n[6:])).encode("utf-8", "surrogateescape") for s, n in sums)
    add_file(t, "MANIFEST.md5", b"".join(lines), 0o644, now, 0)
    return kb, links, len(sums)


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--klipper", required=True)
    fw = ap.add_mutually_exclusive_group(required=True)
    fw.add_argument("--fw")
    fw.add_argument("--no-fw", action="store_true")
    ap.add_argument("--upctool")
    ap.add_argument("--moonraker")
    ap.add_argument("--root")
    ap.add_argument("--stock", action="append", default=[])
    ap.add_argument("--private")
    ap.add_argument("--out", required=True)
    a = ap.parse_args()
    if a.root and a.no_fw:
        ap.error("an install archive needs the firmware (--fw)")
    if a.moonraker and a.root:
        ap.error("an install archive takes Moonraker from the root")
    now = int(datetime.datetime.now().timestamp())
    files = {}

    with open(os.path.join(PORT, "klipper", "FORK")) as f:
        commit = re.search(r"^COMMIT=([0-9a-f]{40})$", f.read(), re.M).group(1)
    for dst, src in FILES.items():
        with open(os.path.join(PORT, src), "rb") as f:
            data = f.read().replace(b"\r\n", b"\n")
        x = dst.endswith((".sh", ".py")) or b"#!" == data[:2]
        files[dst] = (data, 0o755 if x else 0o644, now)
    units = list(files)

    files.update(from_git(a.klipper, commit, ["klippy", "scripts", "COPYING", "README.md"],
                          KHOME + "klipper", "klippy/.version"))
    units.append(KHOME + "klipper")
    if a.moonraker:
        files.update(from_git(a.moonraker, "HEAD", ["moonraker", "scripts", "LICENSE", "README.md"],
                              KHOME + "moonraker", "moonraker/.version"))
        units.append(KHOME + "moonraker")
    binaries = []
    if a.fw:
        with open(os.path.join(a.fw, "SOURCE")) as f:
            source = f.read()
        if source.split("\n")[0].strip() != "fork " + commit:
            sys.exit("the firmware in %s is not of the fork commit in klipper/FORK (%s)" % (a.fw, commit[:9]))
        for f in ("klipper_x1_io.bin", "klipper_x1_fm.bin"):
            with open(os.path.join(a.fw, f), "rb") as h:
                data = h.read()
            if not re.search(r"^%s [ *]%s$" % (hashlib.md5(data).hexdigest(), re.escape(f)), source, re.M):
                sys.exit("%s does not match its SOURCE" % f)
            binaries.append(("root/stage/fw/" + f, data, 0o644))
        binaries.append(("root/stage/fw/SOURCE", source.encode(), 0o644))
    if a.upctool:
        with open(a.upctool, "rb") as f:
            binaries.append(("root/stage/bin/upctool", arm(a.upctool, f.read()), 0o755))
    for dst, data, mode in binaries:
        files[dst] = (data, mode, now)
        units.append(dst)

    port = git(PORT, "rev-parse", "--short", "HEAD")
    if git(PORT, "status", "--porcelain", "--", *sorted(set(FILES.values()))):
        port += "+"                     # files that are in no commit
    version = "%s %s" % (datetime.date.today().isoformat(), port)
    files["root/etc/dp200/build"] = (("1X %s %s fork %s\n" % (
        "install" if a.root else "update", version, commit[:9])).encode(), 0o644, now)
    units.append("root/etc/dp200/build")

    for p, (data, _, _) in files.items():
        if not GOOD_PATH.match(p) or ".." in p or "printer_data" in p:
            sys.exit("not a path for the archive: " + p)
        if SECRET.search(data):
            sys.exit("%s holds something like a key: not packed" % p)

    os.makedirs(a.out, exist_ok=True)
    name = INSTALL_NAME if a.root else NAME
    blob = os.path.join(a.out, name + ".tar.gz")
    info = os.path.join(a.out, name + ".info")
    if os.path.exists(info):
        os.remove(info)                 # the old one does not fit the new archive
    ok = False
    try:
        with open(blob, "wb") as f, \
                gzip.GzipFile("", "wb", 6 if a.root else 9, f, now) as z, \
                tarfile.open(fileobj=z, mode="w", format=tarfile.USTAR_FORMAT if a.root else tarfile.GNU_FORMAT) as t:
            # (USTAR: long names without the GNU form, for the stock tar)
            if a.root:
                size, links, count = add_root(t, a.root, files, now)
            else:
                names = sorted(files, key=lambda p: ("./" + p).encode())
                add_file(t, "UNITS", ("\n".join(units) + "\n").encode(), 0o644, now, 0)
                add_file(t, "MANIFEST.md5", "".join(
                    "%s  ./%s\n" % (hashlib.md5(files[p][0]).hexdigest(), p) for p in names).encode(), 0o644, now, 0)
                for p in names:         # (their owner is set again on the printer, by name)
                    add_file(t, "files/" + p, *files[p], owner(p))
                size, count = sum(blocks(len(d)) for d, _, _ in files.values()), len(files)
        if a.root:
            found, _ = check_stick_root.check(blob, a.stock, check_stick_root.private_texts(a.private))
            if found:
                sys.exit("not made, these must not leave a printer:\n  " + "\n  ".join(found[:40]))
        ok = True
    finally:
        if not ok and os.path.exists(blob):
            os.remove(blob)
    h = hashlib.md5()
    with open(blob, "rb") as f:
        for c in iter(lambda: f.read(1 << 20), b""):
            h.update(c)
    with open(info, "w", newline="\n") as f:
        f.write("board=1X_r1\nversion=%s\nmd5=%s\nsize_kb=%d\n%sfork=%s\nfirmware=%s\n" % (
            version, h.hexdigest(), size, "links=%d\n" % links if a.root else "", commit[:9],
            "included" if a.fw else "not included"))
    print("%s.tar.gz: %d bytes, %d files%s, %d KB unpacked; version %s, fork %s, firmware %s" % (
        name, os.path.getsize(blob), count, " and %d links" % links if a.root else " in %d units" % len(units), size,
        version, commit[:9], "included" if a.fw else "NOT included"))


if __name__ == "__main__":
    main()
