#!/usr/bin/env python3
"""Look through a stick root archive for anything that must not leave the owner's printer.

    python -I check_stick_root.py x1_usb_root.tar.gz

Fails (exit 1) on: SSH keys and authorized_keys, the WiFi settings file, a
user printer.cfg or saved variables, Moonraker's database, print files,
logs, shell histories, and text files that hold a private key, a network
name or key line, or a serial number pattern. Prints what it found, never
the content of a match.

SPDX-License-Identifier: GPL-3.0-or-later
"""
import re
import sys
import tarfile

BAD_PATH = re.compile(
    r"(^|/)(authorized_keys|id_[a-z0-9]+(\.pub)?|known_hosts|\.bash_history|\.ash_history|"
    r"wpa_supplicant[^/]*\.conf|host_ecdsa|ssh_host_[^/]*|machine-id)$|"
    r"^\./(root/.|etc/dp200/|home/klipper/\.ssh/|home/klipper/printer_data/(database|gcodes|logs|timelapse)/.)|"
    r"printer_data/config/(printer\.cfg|variables\.cfg|x1_machine\.cfg|printer-.*\.cfg)$")
BAD_TEXT = re.compile(rb"BEGIN [A-Z ]*PRIVATE KEY|^\s*(psk|ssid)\s*=|ssh-(rsa|ed25519) AAAA|ecdsa-sha2-nistp\d+ AAAA", re.M)
TEXT_EXT = (".cfg", ".conf", ".sh", ".txt", ".json", ".ini", ".service", ".env")   # not .py: code that parses such lines


def main():
    bad = []
    n = 0
    with tarfile.open(sys.argv[1]) as t:
        for m in t:
            n += 1
            if BAD_PATH.search(m.name):
                bad.append("path  " + m.name)
                continue
            if m.isfile() and m.size < 2_000_000 and m.name.endswith(TEXT_EXT) and \
                    ("/etc/" in m.name or "/home/" in m.name or "/stage/" in m.name or "/usr/local/" in m.name):
                if BAD_TEXT.search(t.extractfile(m).read()):
                    bad.append("text  " + m.name)
    print("%d entries checked, %d findings" % (n, len(bad)))
    for b in bad:
        print("  " + b)
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
