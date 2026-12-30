#!/usr/bin/env python3
"""Pack the run-from-USB start files for a stick.

    python -I pack_usb.py --survey DIR --out OUT [--model 1x|2x|7x|dp200|3dwox1|all|1x-install|1x-remove|1x-update]

DIR is a checkout of catawalks/sindoh-model-survey (for she_crypto.py and
its model table). Writes OUT/<model folder>/unmistakable_klipper_usb.she,
packed with that model line's key and checked by decrypting it again:

    1x      _update_rodin_1x      (3DWOX 1X)
    2x      _update_rodin_prime   (3DWOX 2X)
    7x      _update_rodin_h       (3DWOX 7X and 5X)
    dp200   _update_rodin         (DP200, DP201, DP203, DP102)
    3dwox1  _update_rodin_up      (3DWOX 1)
    all     every folder above (the all-models stick,
            docs/usb_stick_all_models.md)

The 1X, 2X and 7X get unmistakable_klipper_usb.sh from this folder; the
DP200 family and the 3DWOX 1 get
../../usb/unmistakable_klipper_portable.sh (another stock system, another
script).

Three more, to install our system on a 1X, remove and update it
(docs/1x_install_plan.md), each written to a folder of its own because each
needs a stick of its own (they refuse to run next to another start file);
not part of "all":

    1x-install  OUT/1x-install/_update_rodin_1x/unmistakable_klipper_install_1x.she
                (the archive next to it: make_update_1x.py --root)
    1x-remove   OUT/1x-remove/_update_rodin_1x/unmistakable_klipper_remove_1x.she
    1x-update   OUT/1x-update/_update_rodin_1x/unmistakable_klipper_update_1x.she
                (the archive next to it: make_update_1x.py)

Refuses a script that holds anything that looks like a key or a
network setting.

SPDX-License-Identifier: GPL-3.0-or-later
"""
import argparse
import bz2
import hashlib
import io
import os
import re
import sys
import tarfile

HERE = os.path.dirname(os.path.abspath(__file__))
NAME = "unmistakable_klipper_usb.sh"          # the name stock sees, every model
S6270 = os.path.join(HERE, "unmistakable_klipper_usb.sh")
S6170 = os.path.join(HERE, "..", "..", "usb", "unmistakable_klipper_portable.sh")
# model -> (folder on the stick, source script)
MODELS = {
    "1x": ("_update_rodin_1x", S6270),
    "2x": ("_update_rodin_prime", S6270),
    "7x": ("_update_rodin_h", S6270),
    "dp200": ("_update_rodin", S6170),
    "3dwox1": ("_update_rodin_up", S6170),
}
# sticks of their own: model -> the script, whose name stock sees
SINGLE = {
    "1x-install": "unmistakable_klipper_install_1x.sh",
    "1x-remove": "unmistakable_klipper_remove_1x.sh",
    "1x-update": "unmistakable_klipper_update_1x.sh",
}
SECRET = re.compile(rb"ssh-rsa |ecdsa-sha2|ssh-ed25519|BEGIN [A-Z ]*PRIVATE KEY|psk=|ssid=|password", re.I)


def pack(model, out, she_crypto, survey_pack):
    if model in SINGLE:
        name = SINGLE[model]
        folder, src, out = MODELS["1x"][0], os.path.join(HERE, name), os.path.join(out, model)
    else:
        name = NAME
        folder, src = MODELS[model]
    cipher, key = next((c, k) for _, f, c, k in survey_pack.MODELS if f == folder)
    script = open(src, "rb").read().replace(b"\r\n", b"\n")
    m = SECRET.search(script)
    if m:
        sys.exit("%s holds something like a key or network setting: %r" % (src, m.group()))
    blob = survey_pack.tar_bz2(name, script)
    if cipher == "des3":
        # the salt from the script: the same script packs to the same file
        she = she_crypto.des3_encrypt(key, blob, hashlib.md5(script).digest()[:8])
    else:
        she = she_crypto.aes_encrypt(key, blob)
    with tarfile.open(fileobj=io.BytesIO(bz2.decompress(she_crypto.decrypt(cipher, key, she)))) as t:
        if t.getnames() != [name] or t.extractfile(name).read() != script:
            sys.exit("self-check failed for " + folder)
    d = os.path.join(out, folder)
    os.makedirs(d, exist_ok=True)
    with open(os.path.join(d, name + "e"), "wb") as f:
        f.write(she)
    print(f"{folder}/{name}e {len(she)} bytes ({cipher}, {os.path.basename(src)}), verified")


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--survey", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--model", choices=sorted(MODELS) + ["all"] + sorted(SINGLE), default="1x")
    a = ap.parse_args()
    sys.path.insert(0, os.path.abspath(a.survey))
    import she_crypto  # noqa: E402
    import pack as survey_pack  # noqa: E402

    for model in (sorted(MODELS) if a.model == "all" else [a.model]):
        pack(model, a.out, she_crypto, survey_pack)


if __name__ == "__main__":
    main()
