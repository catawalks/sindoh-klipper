#!/usr/bin/env python3
"""Look through a root archive of ours for anything that must not leave a printer.

    python -I check_stick_root.py ARCHIVE.tar.gz [--stock DIR]... [--private FILE]

ARCHIVE is what make_stick_root.sh made, or the 1X install archive
(make_update_1x.py --root runs this check by itself).

Fails (exit 1) on: SSH keys and authorized_keys, the WiFi settings file, a
user printer.cfg or saved variables, this printer's motor currents,
Moonraker's database, print files, logs, shell histories; text files (in
etc, home, var, usr/local and our own folders, whatever their name) that
hold a private key, a network name or key line, a serial number line or a
hardware (MAC) address; a password in etc/shadow; files with the names of
Sindoh's or Marvell's programs, and kernel modules. With --stock also any
file that is, byte for byte, one of those under DIR (the name does not
matter; empty and tiny files and the terminal and time zone tables of open
projects do not count). With --private also any file,
of any kind, that holds one of the texts in FILE (one per line; "-": stdin),
such as this printer's serial number and network names. Prints where it found
something, never the content.

SPDX-License-Identifier: GPL-3.0-or-later
"""
import argparse
import hashlib
import os
import re
import sys
import tarfile

BAD_PATH = re.compile(
    r"(^|/)(authorized_keys|id_[a-z0-9]+(\.pub)?|known_hosts|\.bash_history|\.ash_history|"
    r"wpa_supplicant[^/]*\.conf|[^/]*\.nmconnection|host_ecdsa|ssh_host_[^/]*|dropbear_[^/]*host_key|machine-id)$|"
    r"^\./(root/.|etc/dp200/(?!build$).|home/klipper/\.ssh/|"
    r"home/klipper/printer_data/(database|gcodes|logs|timelapse)/.)|"
    r"printer_data/config/(printer\.cfg|[^/]*variables\.cfg|x1_machine\.cfg|printer-.*\.cfg)$")
VENDOR_PATH = re.compile(
    r"(^|/)(marvell_[^/]*|[^/]*granite[^/]*|[^/]*\.ko|karas[^/]*\.db|tinydebug|appBrowser|UIManager|powerkeyd|stdin2log|"
    r"crypto_key\.dat|snapshot_version\.sh|auto_update\.sh|mlanutl|uaputl[^/]*|[^/]*8782[^/]*|[^/]*\.she|SVN_GUI)(/|$)")
BAD_TEXT = re.compile(rb"BEGIN [A-Z ]*PRIVATE KEY|^\s*(psk|ssid)\s*=|ssh-(rsa|ed25519) AAAA|ecdsa-sha2-nistp\d+ AAAA|"
                      rb"^serial=\S|\b(?!(?:00:){5}00|(?:ff:){5}ff|FF:)[0-9A-Fa-f]{2}(?::[0-9A-Fa-f]{2}){5}\b(?!:)", re.M)
# where settings can be: every text file there, whatever its name. Not .py
# (nor .py.prev): code that parses such lines. Not site-packages: public
# certificates and test keys of open projects.
TEXT_PATH = re.compile(r"^(\./(etc|home|root|stage|dp200|opt|srv|var|usr/local|usr/src)/(?!.*/site-packages/)|files/boot\.sh$)")
TINY = 64
# data files of open projects that Sindoh's Linux and Debian both carry
PUBLIC_PATH = re.compile(r"^\./(usr/share/(terminfo|zoneinfo)|lib/terminfo|etc/terminfo)/")


def private_texts(path):
    if not path:
        return []
    if path == "-":
        data = sys.stdin.buffer.read()
    else:
        with open(path, "rb") as f:
            data = f.read()
    texts = sorted({x.strip() for x in data.split(b"\n") if x.strip()})
    if not texts or min(map(len, texts)) < 5:
        sys.exit("--private: no text, or one with fewer than 5 characters (it would be found everywhere)")
    return texts


def stock_sums(folders):
    sums = set()
    for top in folders:
        if not os.path.isdir(top):
            sys.exit("--stock: no folder " + top)
        for d, _, names in os.walk(top):
            for n in names:
                p = os.path.join(d, n)
                if os.path.isfile(p) and os.path.getsize(p) > TINY:
                    with open(p, "rb") as f:
                        sums.add(hashlib.md5(f.read()).digest())
    return sums


def check(archive, stock=(), private=()):
    """(what was found, number of entries)"""
    bad = []
    n = 0
    stock = stock_sums(stock)
    with tarfile.open(archive) as t:
        for m in t:
            n += 1
            name = m.name
            if name.startswith("files/"):           # an install archive
                name = "./" + name[11:] if name.startswith("files/root/") else name
            if BAD_PATH.search(name):
                bad.append("path  " + m.name)
                continue
            if VENDOR_PATH.search(name):
                bad.append("stock " + m.name)
                continue
            if not m.isfile():
                continue
            data = t.extractfile(m).read()
            if stock and len(data) > TINY and not PUBLIC_PATH.search(name) and hashlib.md5(data).digest() in stock:
                bad.append("stock " + m.name + " (the same file)")
            if any(x in data for x in private):
                bad.append("text  " + m.name + " (private text)")
            elif name == "./etc/shadow":
                if re.search(rb"^[^:]+:[^:*!]", data, re.M):
                    bad.append("text  " + m.name + " (a password)")
            elif m.size < 2_000_000 and TEXT_PATH.search(name) and not re.search(r"\.py(\.|$)", name) and b"\0" not in data:
                if BAD_TEXT.search(data):
                    bad.append("text  " + m.name)
    return bad, n


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("archive")
    ap.add_argument("--stock", action="append", default=[])
    ap.add_argument("--private")
    a = ap.parse_args()
    bad, n = check(a.archive, a.stock, private_texts(a.private))
    print("%d entries checked, %d findings" % (n, len(bad)))
    for b in bad:
        print("  " + b)
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
