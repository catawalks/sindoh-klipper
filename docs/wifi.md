# WiFi in Klipper mode

## Why we need our own

The stock `/etc/profile` loads the WiFi driver (Marvell 88W8782, `mlan` +
`usb8xxx`) and starts `wpa_supplicant` (v2.5, wext) **before** the
`/DEBUG_MACHINE` check, but with only a placeholder config (`MV-Guest`).
Joining the owner's network is done by the stock app at runtime, from the
networks saved in `/app/nvram/karas.db` (table `RECD_SSIDBOOK`). In Klipper
mode the stock app doesn't run, so nothing would join the network.

**Don't restart `wpa_supplicant`.** After a restart the driver returns 0
scan results for a while (tested 2026-10-21). A driver reload (`rmmod usb8xxx
mlan`, `insmod` from `/lib/modules/8782`) brings it back after ~15 s. So we
keep the stock daemon and talk to its control socket.

## Pieces

| File | Where it runs | What it does |
|---|---|---|
| `install/printer/dp200-wifi.sh` | stock side, from dp200-start.sh | First run: writes `<root>/etc/dp200/wpa_supplicant.conf` (mode 600) from the stock saved networks. **Only secured ones** (no auto-joining open hotspots); the network the radio is on gets top priority. Starts `wpa_cli -a dp200-wifi-action.sh`. |
| `install/printer/dp200-wifi-action.sh` | stock side | On every CONNECTED event: restarts `udhcpc`, so a new network gets an address. |
| dp200-start.sh | stock side | Bind-mounts `/var/run/wpa_supplicant` into the chroot (`<root>/run/wpa_supplicant`). |
| `install/display/dp200_wifi.py` | chroot (root) | Control-socket client. The client socket is in the abstract namespace, so the daemon outside the chroot can reply. `apply` (rc.dp200 start) loads the saved networks into the daemon, keeping the current connection if it's one of them. Also scan / connect / forget for the screen. Never calls SAVE_CONFIG (that would write the stock NAND file); it maintains our config file itself. |
| `install/display/dp200_screen.py` | chroot (root) | System → **WIFI** page. Also reachable from the "Waiting for Klipper" and error pages. |

## Touch-screen flow

- **WIFI:** shows network, address, state and the number of saved
  networks. Buttons: SCAN, HIDDEN, FORGET (asks first), BACK.
- **SCAN:** networks strongest first, 5 per page (MORE), with signal bars and
  lock/open.
  - A **secured** network opens the keyboard for its password.
  - An **open** network asks first: "anyone can listen in".
- **Keyboard:** digits row, QWERTY, a symbols page (all printable ASCII),
  one-shot SHIFT, space, DEL, SHOW/HIDE, CANCEL, CONNECT. Passwords must be
  8–63 characters, which is refused on the spot otherwise.
- **Connecting:**
  1. the network is added and selected; we wait up to 30 s for
     `wpa_state=COMPLETED`;
  2. on success it's saved with the top priority;
  3. on failure ("wrong password?") it's removed and the saved networks are
     re-applied, so the printer goes back to its previous network.
- **HIDDEN:** type the network name, then the password. An empty password
  means an open network.

Tests: `install/display/test_dp200_wifi_screen.py` simulates taps against a
fake backend (25 checks).

## Not done yet

- A setup hotspot when no saved network is in range (the chip has
  `uap0`; stock `/etc/init.d/uap_start.sh` shows how).
- A `wifi.txt` on the USB install stick.
- WEP and WPA-Enterprise are not supported (WPA/WPA2-PSK and open only).

## Changes after the first real test (2026-10-22)

- **Scanning without dropping the network:** a standard `wpa_supplicant`
  SCAN made the Marvell driver leave the network for ~10 s. The screen now
  runs the driver's own user scan
  (`mlanutl mlan0 setuserscan keep=1 dur=30`, ~2 s, association kept;
  `wpa_supplicant` picks up the results). `mlanutl` is copied from the stock
  firmware into the chroot at boot (`/run/mlanutl`); it isn't shipped.
- **DHCP:** the action script renews (SIGUSR1) instead of restarting
  `udhcpc`, so a re-association doesn't drop the IP address. The screen app
  runs a watchdog that forces a re-association after 60 s associated
  without an address.
- **apply()** gives a kept (connected) network its saved priority.
- **UI:**
  - pressed buttons light up and their label shifts down 2 px;
  - a padlock icon on the signal bars replaces the "lock"/"open" words;
  - "Hidden network…" is the last row of the network list (no HIDDEN
    button on the WiFi page);
  - ▲/▼ buttons with a page counter replace MORE.
- **Real test by the user:** scan, keyboard and connect to the main home network
  worked; saved with priority 21.

## 2.4 GHz only (2026-11-14)

The WiFi module is an LG Innotek TWFM-M311D (88W8782, USB). The chip is
dual-band and says so to access points, but nothing is attached to the
card's micro antenna connectors, on the DP200, the 1X and the 2X alike
(owner, 2026-12-08): Sindoh never meant the 5 GHz side to be used, and
5 GHz is weak on all three. 8 ft from an access point it measured
-29 dBm on 2.4 GHz and -78 dBm on 5 GHz, associated on 5 GHz and never got an
address. `dp200_wifi.py` therefore gives every saved network
`freq_list` and `scan_freq` for channels 1-14 (in the saved file and in the
running daemon) and leaves 5 GHz networks out of the scan list. An SSID that
exists only on 5 GHz cannot be joined.

## How stock handles the bands (read on the dev printer, 2026-11-17)

Read on the stock system (Sindoh update 200730_2) while it held the
preferred network, read-only (`iwpriv` getters, `/proc/mwlan`, a scan):

- Driver: Marvell's own `mlan` + `usb8xxx` (USB8782-14.69.12.p50,
  "FP69"), firmware `mrvl/usb8782_uapsta.bin`, wpa_supplicant `-Dwext`.
- `bandcfg` 31 = b/g/a/n all allowed: stock does not block 5 GHz either.
  A scan found 15 cells, 5 of them 5 GHz (channel 40, all -77 dBm, the
  same weak antenna). Before the update its supplicant once associated
  on the access point's 5 GHz radio (-77 dBm) and lost it again.
- `regioncode` 48 (0x30, ETSI/Europe); 802.11d off; `iwlist freq`
  lists channels 1-11.
- Power save: IEEE power management on, `deepsleep` on (100 ms),
  `pscfg` 0 1 0 0 10 1000 1. Ours runs with power save off.
- The screen's list showed 6 entries: named networks with a strong
  signal, one row per access point (an SSID on two access points shows
  twice). Hidden networks and everything at -73 dBm or weaker (all the
  5 GHz cells and the distant neighbors) were left out. All 5 GHz
  cells here are weak, so this does not tell whether the app filters by
  band or by signal.

## Power save on with our kernel (2026-11-17)

With power save off, the access point dropped our kernel every 91-95 s;
with it on, no drop in hours. So our kernel now runs with it on:
init.mainline sets it at boot and dp200-wifi-action.sh after every
connection, on every printer; the USB-stick install on the stock
kernel (dp200-start.sh) turns it on too (owner: stock runs it that
way). It had been off since 2026-11-02, after reason 15 drops on the
dev printer, then running the stock kernel with the stick install. `/etc/dp200/wifi_power_save` holding `on` or
`off` overrides both.

**2026-11-18: it is not the fix.** The drops stopped for 2 h after the
11-17 22:57 boot, then came back at 00:59 UTC (reason 7, every 95-125 s,
all night) with power save still on, and a steady ping does not stop
them. Power save stays on (stock runs that way); the cause is open
(TODO 26).

## The 91 s drops on our kernel: access point steering (found 2026-12-05, gone after an access point restart 12-06)

The dev DP200 on our kernel was disconnected every 91-95 s by one
(UniFi) access point, with power save off or on; the 1X and 2X on
Sindoh's kernel and driver, on the same access point and channel, were
not. What happens, read from wpa_supplicant's event stream (a monitor
on its control socket at debug level) and the kernel log:

| Time after association | Event |
|---|---|
| +30 s | The access point sends a WNM action frame: a BSS Transition Management request, "preferred list available", one candidate. wpa_supplicant scans (2.9 s, all 2.4 GHz channels), finds no such candidate and stays. |
| +60 s | The same request, the same scan. Near its end the kernel logs `CMD_RESP: cmd 0x23f error, result=0x2` (a channel query the 8782 firmware does not know; harmless). |
| +91 s | The access point disconnects: reason 34 (low ack) or a deauthentication the station sees as reason 6. "Have pending ack frames!" in the kernel log. Reconnect within 0.1 to 8 s. |

The candidate is not in any 2.4 GHz scan: the access point is steering
the DP200 to a radio it cannot use. Our `mwifiex` reports two bands
(`iw phy` lists Band 1 and Band 2), so the access point takes it for a
5 GHz-capable client; the module has no usable 5 GHz antenna, and our
saved networks are limited to the 2.4 GHz channels. This also explains
the 2.4/5 GHz flapping seen before that limit (2026-11-14).

The request, decoded from a wpa_supplicant debug log (2026-12-06):
request mode 0x03 (preferred list, abridged), no disassociation timer,
one candidate on **channel 40 (5 GHz)** whose address is the sibling of
the 2.4 GHz radio the DP200 is on. wpa_supplicant scans channel 40 for
it, hears nothing, answers "accept" naming its current radio, and
stays. The access point sends the same request again (same dialog
token) and disconnects after the third. So this is band steering to
5 GHz, enforced by a kick.

The 1X and 2X are on the same network name and the same radio (checked
by hash on all three, 2026-12-06) and are not steered. Sindoh's driver
is **dual-band too**: `iwpriv mlan0 bandcfg` reads 31 (B, G, A and both
11n bands) on both, and their scans list 5 GHz networks, weakly
(-72 to -83 dBm, against -18 and -35 dBm on 2.4 GHz), which is how the
2X could be on the 5 GHz network on 12-05 (no antenna is attached to
the card on any of the three: see "The WiFi module" above). (An earlier reading here,
"2.4 GHz only" from `iwlist mlan0 freq`, was wrong: that list is cut
short.) Their wpa_supplicant is v2.5 on `wext`, built without WNM.

**Nothing changed on the DP200's side stops it** (tests of 2026-12-06,
`mwifiex.ko` reloaded at run time, 4-5 minutes each, three kicks every
time):

| Change | Result |
|---|---|
| `disable_btm=1` in wpa_supplicant (12-05) | Requests still sent, kick at 90 s |
| Driver reports 2.4 GHz only (`iw phy`: one band) | Kick every 92 s |
| Driver no longer copies the access point's Extended Capabilities element into its own association request (mainline `mwifiex_cmd_append_11n_tlv` does that, so the station claims every capability the access point has, BSS transition included) | Kick every 92 s |
| Both driver changes and `disable_btm=1` | Requests still sent, kick every 92 s; unchanged over a 23-minute run (15 kicks, 12 of 1080 pings lost) |

So the access point does not decide this from what the DP200 announces
now. **It goes by the station's address** (tests of the same evening:
`mlan0` on a temporary random address for 400 s, wpa_supplicant events
counted, real address restored by the script, `/root/wband/mactest.sh`):

| Address | Driver | Steering requests in 400 s |
|---|---|---|
| DP200's real one | any of the above | one every 30 s, kick every 92 s |
| Never seen | 2.4 GHz only, no capability copy (two runs) | 0 |
| Never seen | installed, unchanged (two bands) | 0 |
| Never seen, after 90 s of trying 5 GHz channels only (it never joined there) | installed, unchanged | 0 |
| Never seen, 30-minute run | installed, unchanged | 0 in 1800 s |

(Each temporary-address run had one disconnect 30-45 s after the join,
reason 6 or 7, then stayed connected.) Only band steering is on at this
access point; BSS transition is off (owner, 2026-12-06). The access
point treats the DP200's real address differently, most likely from
its joins on 5 GHz before the 2.4 GHz limit (2026-11-14). Removing the
DP200 from the UniFi client list (owner, 2026-12-06) did not end it.
**Restarting the access point did:** after the restart, on its real
address with the installed, unchanged driver, the DP200 got no steering
request in an 8-minute watch, lost 0 of 1800 pings and was not
disconnected in the 52 minutes after the first 131 s of uptime (two
disconnects at 91 and 131 s after boot, like the one early disconnect
of every temporary-address run; not explained). So the record lived in
the access point's memory. How a station gets it could not be
reproduced (the 8782 did not join 5 GHz in the test), so it can come
back, here or on a user's network.

Side effects of that evening: with the client entry removed the DP200's
lease changed (10.10.0.21 -> .22), and during the access point's
restart the DP200 joined its second saved network and stayed there
until it was rebooted (TODO 26b).

The two driver changes did not matter in any test (stock is dual-band
as well) and are not in a kernel build: the test modules are the installed `mwifiex.ko`
(md5 `93185bb0...`) with one instruction changed each, on the PC in
`D:\DP200\kernel\out\wband\` (`mwifiex_24only.ko`,
`mwifiex_noextcap.ko`, `mwifiex_24_noextcap.ko`) and on the printer in
`/root/wband/` with the reload script (`test.sh`: loads a test module,
falls back to the installed one). The installed module is unchanged.
As source: mask `BAND_A` out of `fw_bands` for the 8782 in
`mwifiex_ret_get_hw_spec`, and drop the `bcn_ext_cap` copy in
`mwifiex_cmd_append_11n_tlv`.

- The 0x23f error and the periodic scans are consequences, not causes.
- Open: wpa_supplicant answers the request with "accept" although it
  stays; whether a "reject" would stop the kick is not tested.
- Way out for a station that has the record: restart the access point
  (or turn band steering off for that network).
