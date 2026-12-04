#!/usr/bin/python3
"""Give Mainsail a printer name from the model, once.

Mainsail shows its own "Printer Name" (Settings -> General), kept in
Moonraker's database (namespace "mainsail", key general.printername); when
that is not set it shows the system's hostname ("granite2" on the 1X/2X/7X,
whose kernel is stock's; "dp200-klipper" on the DP200). At every start this
fills the setting from the model ID (Sindoh's MachineTLI, which the start
scripts copy into /run/dp200/stock_info as "model="; under the mainline
kernel the DP200 installer's /etc/dp200/model) - but ONLY when it has
never been set: a name the user typed, or cleared, is left alone.

The IDs and brands are the stock programs' own tables (sindoh
docs/model_ids.md). An ID this table does not know gets no name (the
hostname stays).

  printer_name.py            wait for Moonraker (up to 5 min), then set it
  printer_name.py --name ID  print the name for a model ID (for tests)
"""
import json
import re
import sys
import time
import urllib.error
import urllib.request

MOONRAKER = 'http://127.0.0.1:7125'
INFO = ('/run/dp200/stock_info',   # written at every start from karas.db
        '/etc/dp200/model')          # written by the DP200 installer (mainline kernel)
KEY = 'general.printername'

# First match wins: the more specific patterns come first.
NAMES = [
    # DP200 line
    (r'ST3DP1Q?', 'Stanley Model 1'),
    (r'LEON3D2XQ', 'Leon 3D 2X'),
    (r'LEON3DQ?', 'Leon 3D'),
    (r'3DP102.*', 'Sindoh 3DWOX DP102'),
    (r'3DP200.*', 'Sindoh 3DWOX DP200'),
    (r'3DP201.*|ORAL3DQ|RDPL.*|3DPL.*', 'Sindoh 3DWOX DP201'),
    (r'3DP202.*', 'Sindoh 3DWOX DP202'),
    (r'3DP203.*', 'Sindoh 3DWOX DP203'),
    (r'3DF1ECO.*', 'Sindoh F1 ECO'),
    # 1X before the 3DWOX 1 (both start with 3D1)
    (r'3D1X.*|3DP302.*|RD1X.*', 'Sindoh 3DWOX 1X'),
    (r'3D1J[QH]', 'Mimaki 3DFF-222'),
    (r'3D1.*|3DP103.*|RDPU.*', 'Sindoh 3DWOX 1'),
    # 2X
    (r'B101500H?|RIZE2XC.*', 'RIZE 2XC'),
    (r'3D2X.*|3DP303.*|RDPR|RDPP.*', 'Sindoh 3DWOX 2X'),
    # 7X line
    (r'B101501', 'RIZE 7XC'),
    (r'3D5X|RODIN-HL', 'Sindoh 3DWOX 5X'),
    (r'3D7X.*|RODIN-HH|RDPH', 'Sindoh 3DWOX 7X'),
]


def name_for(tli):
    tli = (tli or '').strip()
    for pat, name in NAMES:
        if re.fullmatch(pat, tli):
            return name
    return None


def model_id():
    for path in INFO:
        try:
            with open(path) as f:
                for line in f:
                    if line.startswith('model=') and line[6:].strip():
                        return line[6:].strip()
        except OSError:
            pass
    return ''


def call(path, data=None):
    req = urllib.request.Request(MOONRAKER + path)
    if data is not None:
        req.data = json.dumps(data).encode()
        req.add_header('Content-Type', 'application/json')
    with urllib.request.urlopen(req, timeout=10) as r:
        return json.load(r)


def main():
    if len(sys.argv) == 3 and sys.argv[1] == '--name':
        print(name_for(sys.argv[2]) or '')
        return 0
    tli = model_id()
    name = name_for(tli)
    if not name:
        print('printer_name: model ID %r not known: no name set' % tli)
        return 0
    for _ in range(60):
        try:
            call('/server/info')
            break
        except (OSError, ValueError):
            time.sleep(5)
    else:
        print('printer_name: Moonraker did not answer')
        return 1
    try:
        call('/server/database/item?namespace=mainsail&key=' + KEY)
        print('printer_name: a name is already set: left as it is')
        return 0
    except urllib.error.HTTPError as e:
        if e.code != 404:
            print('printer_name: Moonraker answered %d' % e.code)
            return 1
    call('/server/database/item', {'namespace': 'mainsail', 'key': KEY, 'value': name})
    print('printer_name: set to %r' % name)
    return 0


if __name__ == '__main__':
    sys.exit(main())
