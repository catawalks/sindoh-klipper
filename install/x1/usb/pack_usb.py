#!/usr/bin/env python3
"""Pack unmistakable_klipper_usb.sh as the stick's start file.

    python -I pack_usb.py --survey DIR --out OUT [--model 1x|7x]

DIR is a checkout of catawalks/sindoh-model-survey (for she_crypto.py and
its model table). Writes OUT/<model folder>/unmistakable_klipper_usb.she
(1X: _update_rodin_1x; 7X and 5X: _update_rodin_h), packed with that
model's key and checked by decrypting it again. Refuses a script that holds anything that
looks like a key or a network setting.

SPDX-License-Identifier: GPL-3.0-or-later
"""
import argparse
import bz2
import io
import os
import re
import sys
import tarfile

SCRIPT = "unmistakable_klipper_usb.sh"
FOLDERS = {"1x": "_update_rodin_1x", "7x": "_update_rodin_h"}
SECRET = re.compile(rb"ssh-rsa |ecdsa-sha2|ssh-ed25519|BEGIN [A-Z ]*PRIVATE KEY|psk=|ssid=|password", re.I)


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--survey", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--model", choices=sorted(FOLDERS), default="1x")
    a = ap.parse_args()
    FOLDER = FOLDERS[a.model]
    sys.path.insert(0, os.path.abspath(a.survey))
    import she_crypto  # noqa: E402
    import pack as survey_pack  # noqa: E402

    cipher, key = next((c, k) for _, f, c, k in survey_pack.MODELS if f == FOLDER)
    src = os.path.join(os.path.dirname(os.path.abspath(__file__)), SCRIPT)
    script = open(src, "rb").read().replace(b"\r\n", b"\n")
    m = SECRET.search(script)
    if m:
        sys.exit("the script holds something like a key or network setting: %r" % m.group())
    blob = survey_pack.tar_bz2(SCRIPT, script)
    she = (she_crypto.des3_encrypt(key, blob) if cipher == "des3"
           else she_crypto.aes_encrypt(key, blob))
    with tarfile.open(fileobj=io.BytesIO(bz2.decompress(she_crypto.decrypt(cipher, key, she)))) as t:
        if t.getnames() != [SCRIPT] or t.extractfile(SCRIPT).read() != script:
            sys.exit("self-check failed")
    d = os.path.join(a.out, FOLDER)
    os.makedirs(d, exist_ok=True)
    with open(os.path.join(d, SCRIPT + "e"), "wb") as f:
        f.write(she)
    print(f"{FOLDER}/{SCRIPT}e {len(she)} bytes, verified")


if __name__ == "__main__":
    main()
