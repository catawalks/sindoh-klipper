#!/usr/bin/env python3
"""Make the update archive for an installed 3DWOX 1X (docs/1x_install_plan.md).

    python -I make_update_1x.py --klipper DIR (--fw DIR | --no-fw) --out DIR
                                [--upctool FILE] [--moonraker DIR]

  --klipper    a checkout of the fork (klipper/get_fork.sh makes one). The
               commit in klipper/FORK is packed from its history, whatever
               the files in the checkout look like: klippy/ and scripts/
  --fw         the folder build_fw_6270.sh wrote (klipper_x1_io.bin,
               klipper_x1_fm.bin, SOURCE), of the same fork commit
  --no-fw      leave the firmware as it is on the printer
  --upctool    a new stage/bin/upctool (static ARM build of host/upctool.c)
  --moonraker  a Moonraker checkout: its HEAD is packed. Only when the
               printer's Python environment has what that version needs.

Writes OUT/x1_klipper_update.tar.gz and OUT/x1_klipper_update.info; both go
next to unmistakable_klipper_update_1x.she (pack_usb.py --model 1x-update)
in the stick's _update_rodin_1x folder. Everything else comes from this
checkout: the start scripts, the 1X configs, the screen app, the network
scripts. In the archive: UNITS (what is exchanged as a whole, one path per
line), MANIFEST.md5 (every file) and files/ (paths under
/userdata/klipper). Runs on Windows and Linux.

SPDX-License-Identifier: GPL-3.0-or-later
"""
import argparse
import datetime
import gzip
import hashlib
import io
import os
import re
import subprocess
import sys
import tarfile

HERE = os.path.dirname(os.path.abspath(__file__))
PORT = os.path.normpath(os.path.join(HERE, "..", "..", ".."))
NAME = "x1_klipper_update"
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


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--klipper", required=True)
    fw = ap.add_mutually_exclusive_group(required=True)
    fw.add_argument("--fw")
    fw.add_argument("--no-fw", action="store_true")
    ap.add_argument("--upctool")
    ap.add_argument("--moonraker")
    ap.add_argument("--out", required=True)
    a = ap.parse_args()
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
            data = f.read()
        if data[:4] != b"\x7fELF" or data[18:20] != b"\x28\x00":
            sys.exit("%s is not an ARM program" % a.upctool)
        binaries.append(("root/stage/bin/upctool", data, 0o755))
    for dst, data, mode in binaries:
        files[dst] = (data, mode, now)
        units.append(dst)

    port = git(PORT, "rev-parse", "--short", "HEAD")
    if git(PORT, "status", "--porcelain", "--", *sorted(set(FILES.values()))):
        port += "+"                     # files that are in no commit
    version = "%s %s" % (datetime.date.today().isoformat(), port)
    files["root/etc/dp200/build"] = (("1X update %s fork %s\n" % (version, commit[:9])).encode(), 0o644, now)
    units.append("root/etc/dp200/build")

    for p, (data, _, _) in files.items():
        if not GOOD_PATH.match(p) or ".." in p or "printer_data" in p:
            sys.exit("not a path for the archive: " + p)
        if SECRET.search(data):
            sys.exit("%s holds something like a key: not packed" % p)

    names = sorted(files, key=lambda p: ("./" + p).encode())
    manifest = "".join("%s  ./%s\n" % (hashlib.md5(files[p][0]).hexdigest(), p) for p in names)
    raw = io.BytesIO()
    size = 0
    with tarfile.open(fileobj=raw, mode="w", format=tarfile.GNU_FORMAT) as t:
        def add(name, data, mode, mtime, uid):
            i = tarfile.TarInfo(name)
            i.size, i.mode, i.mtime, i.uid, i.gid = len(data), mode, mtime, uid, uid
            t.addfile(i, io.BytesIO(data))
        add("UNITS", ("\n".join(units) + "\n").encode(), 0o644, now, 0)
        add("MANIFEST.md5", manifest.encode(), 0o644, now, 0)
        for p in names:
            data, mode, mtime = files[p]
            # (the owner of a file is set again on the printer, by name)
            add("files/" + p, data, mode, mtime, 1000 if p.startswith(KHOME) else 0)
            size += (len(data) + 4095) // 4096 * 4
    blob = gzip.compress(raw.getvalue(), 9, mtime=now)
    os.makedirs(a.out, exist_ok=True)
    with open(os.path.join(a.out, NAME + ".tar.gz"), "wb") as f:
        f.write(blob)
    with open(os.path.join(a.out, NAME + ".info"), "w", newline="\n") as f:
        f.write("board=1X_r1\nversion=%s\nmd5=%s\nsize_kb=%d\nfork=%s\nfirmware=%s\n" % (
            version, hashlib.md5(blob).hexdigest(), size, commit[:9], "included" if a.fw else "not included"))
    print("%s.tar.gz: %d bytes, %d files in %d units, %d KB unpacked; version %s, fork %s, firmware %s" % (
        NAME, len(blob), len(files), len(units), size, version, commit[:9], "included" if a.fw else "NOT included"))


if __name__ == "__main__":
    main()
