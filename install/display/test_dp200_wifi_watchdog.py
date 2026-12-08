#!/usr/bin/env python3
"""dp200_wifi.watchdog: the return to the preferred network (TODO 26b).
Run: python3 -I test_dp200_wifi_watchdog.py"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import dp200_wifi as W


class FakeW:
    def __init__(self):
        self.sent = []

    def ok(self, c):
        self.sent.append(c)
        return True


def run(current, in_range, saved):
    """-> (result, commands sent, scans made)"""
    w, scans = FakeW(), []
    W.time.sleep = lambda s: None
    W.load_saved = lambda path=None: [{'ssid': s, 'priority': p} for s, p in saved.items()]
    W.list_networks = lambda w: [(i, s, '') for i, s in enumerate(saved)]
    W.status = lambda w: {'wpa_state': 'COMPLETED', 'ssid': current, 'ip_address': '10.0.0.2'}

    def scan(w, wait=8.0, fresh=True):
        scans.append(fresh)
        return [{'ssid': s, 'level': l} for s, l in in_range.items()]
    W.scan = scan
    W.scan_results = lambda w: [{'ssid': current, 'level': -40}]     # the stale cache
    return W.watchdog(w, {}), w.sent, scans


saved = {'backup': 5, 'main': 22}
# on the back-up network, the main one back in range: a fresh scan, then the switch
r, sent, scans = run('backup', {'backup': -40, 'main': -45}, saved)
assert r == 'switched to preferred network', r
assert scans == [True], scans
assert sent[0] == 'SELECT_NETWORK 1' and sent[-1] == 'ENABLE_NETWORK all', sent
# the main one weak or absent: scanned, no switch
for seen in ({'backup': -40, 'main': -80}, {'backup': -40}):
    r, sent, scans = run('backup', seen, saved)
    assert r is None and sent == [] and scans == [True], (r, sent, scans)
# already on the top network: no scan at all
r, sent, scans = run('main', {'backup': -40, 'main': -45}, saved)
assert r is None and sent == [] and scans == [], (r, sent, scans)
print('ok')
