# One run-from-USB stick for every model

**Status (2027-01-02): runs on the 2X since 2027-01-01 (start at
power-on, an update from a file, prints with both heads); open there: the
stick pulled, GO BACK, the fallback. The other models are untested.** The 1X-only stick that did run is in
[1x_usb_stick.md](1x_usb_stick.md); this page is its successor
(PROJECTS #13). Progress and what is tested: the table at the end.

One image, written to one stick, starts our system on whichever of
these printers it is put in, and writes nothing to the printer: DP200
family (DP200, DP201, DP203, DP102), 3DWOX 1, 1X, 2X, 7X / 5X. Take it
out, power off and on: stock again.

## The stick

An MBR disk image (the DP200's 3.2 kernel reads no GPT) with four
partitions (since 2027-01-01; three before, without the second place for
the system):

| # | Format, label | Size in the image | Holds |
|---|---|---|---|
| 1 | FAT32, `KLIPPER` | 256 MB | One folder per model line, each with the start file packed with that line's key, and the README. This is all stock ever looks at, and all a Windows PC shows. An update file goes here |
| 2 | ext3, `klip-root` | 600 MB | The system for every model: Debian trixie armel, the DP200 stick installer's payload, with the 1X/2X/7X/5X start folder (`stage/`) added |
| 3 | empty in the image | 600 MB | The second place for the system: an update is written to the place that is not running |
| 4 | ext3, `klip-data` | 500 MB; grown to the end of the stick at the first start | Everything that belongs to a printer or its owner: one folder per printer, named by its wired MAC address |

Why it is cut this way:

- **One system** (since 2026-12-11; two before). The 3.2 kernel has no
  Thumb support, so the DP200 family needs armel, and armel runs on the
  newer machines too. Tried that day on the owner's printers: the 1X
  was stopped and started from the armel payload root with its own
  `stage/` folder added (Klipper ready on the pinned firmware,
  temperatures read, Moonraker, Mainsail, a camera picture, the screen
  app; then back to its installed root), and on the 2X the root's
  Python, Klipper helper, both Python environments, nginx and ustreamer
  ran under its kernel (nothing was stopped there). The Klipper host
  code was the same in both systems already (the payload has fork
  `5fcaf77e3`, whose host code is the pin's). Not done: a print, or
  any move, from the armel root on a 1X or 2X. What the two sides
  share and must not spoil for each other:
  - `usr/local/bin/upctool`: the 6270 start installs its own build
    there (`stage/bin/upctool`); the image keeps the DP200 family's as
    `upctool.dp200` and that family's start puts it back.
  - `printer_data` and `etc/dp200`: always a printer's own folder bound
    over them (below), on the data partition or, without a usable one,
    in `printers/` on the system partition; never one shared folder.
  - The screen app and its helpers are this checkout's for every model.
- **ext3 for both.** ext3 is built into the 3.2 kernel; ext4 there is a
  module that stock loads at boot, one more thing to depend on. The
  4.2 kernel mounts ext3 through its ext4 driver.
- **Data apart from the system** (PROJECTS #13, point 4), so that an
  update can replace the system alone and keep every printer's
  calibration, print files and history. See "Updating a stick"
  below. A stick moved to another printer finds
  or makes that printer's own folder.
- **The data partition is the one that grows**, being last: print
  files are what needs the room. It is grown with the printer's own
  `fdisk`, `e2fsck` and `resize2fs`, which the 88PA6270 machines have
  (checked on the owner's 1X and 2X). The DP200's BusyBox has `fdisk`
  but no `e2fsck` or `resize2fs`, so the DP200 and 3DWOX 1 start
  (2026-12-11, not run on a printer) does the table step with stock's
  tools before anything of the stick is mounted, and the file system
  step with our armel system's `e2fsck` and `resize2fs` through
  `chroot`, after the system partition is mounted and before the data
  partition is.
  Those two tools grew an ext3 test image with the build's options on
  the dev DP200. The image carries 500 MB there (empty space packs to
  almost nothing in the download).

### Partition 1

| Folder | Printers | Cipher of the start file |
|---|---|---|
| `_update_rodin` | DP200, DP201, DP203, DP102 | des3 |
| `_update_rodin_up` | 3DWOX 1 | AES |
| `_update_rodin_1x` | 1X | AES |
| `_update_rodin_prime` | 2X | des3 |
| `_update_rodin_h` | 7X, 5X | AES |

Each folder holds `unmistakable_klipper_usb.she`. Stock's own
`auto_update.sh` decrypts and runs every `unmistakable*` in its model's
folder when a stick is found, at power-on or when it is put in. Two
start scripts exist, one per SoC family, because the stock systems
differ too much to share one:
`install/x1/usb/unmistakable_klipper_usb.sh` (6270) and
`install/usb/unmistakable_klipper_portable.sh` (6170). Keys come from
the survey stick's table (`sindoh_model_survey/pack.py`), never from
this repository.

### Partition 4: a printer's own folder

```
printers/<wired MAC, lower case, no colons>/
    printer_data/        config, saved variables, database, gcodes, logs
    etc_dp200/           the settings made on our screen: WiFi networks,
                         static addresses, time zone, camera
    MODEL                what the start script found (board, model ID, firmware)
```

At start the folder is made if missing (seeded from the system's
`printer_data` skeleton) and bind-mounted onto the system's
`home/klipper/printer_data`; `etc_dp200` is bound onto the system's
`etc/dp200`. On the DP200 family that folder also holds the system's
own start files (`rc.dp200`, `init.mainline`, `build`): those are
copied into the printer's folder anew at every start, everything else
in it is the printer's and is kept.

## The start, both families

1. Stock's hook runs the start file. It checks the board or firmware
   line, refuses a second run in the same power cycle and an unfinished
   Sindoh update, starts a background job and returns at once (stock's
   boot waits for it).
2. The job finds the stick's device from the mount point it was called
   with, and its partitions by number, checked by label.
3. First start on a larger stick: partition 4 is stretched and its
   file system grown.
4. It picks one of the two systems ("Updating a stick") and hands over
   to that system's own copy of the start script, which mounts it and
   partition 4 under `/tmp`
   (RAM mount points), binds the printer's folder in, and hands over to
   the family's normal start script with the root set to that mount
   point.
5. That script waits for stock to finish starting, stops stock's
   programs (on the 2X: freezes its watcher first), loads our firmware
   and starts Klipper, Moonraker, the web page and the screen.
6. A watch loop running from RAM stops everything safely when the
   stick is pulled.

### 88PA6270 family (1X, 2X, 7X, 5X)

The 1X stick's script, with:

- the 2X's boards (`TOC` = NAND board, `Prime_r2` = eMMC board) and its
  folder `_update_rodin_prime`;
- on the 2X, no `x1_boot.sh` (it is 1X-shaped): the job waits for
  stock's motion program itself, then runs `x1_stage4.sh start` and
  `x1_web.sh start` with `X1_ROOT` set, the sequence that is run by
  hand today; `x1_stop.sh` freezes stock's watcher before anything is
  stopped;
- the 2X's machine file from `x2_machine_cfg.sh`, the 7X's from
  `x7_machine_cfg.sh`, as today;
- the 7X / 5X still starts with the look-only config unless
  `KLIPPER_FULL.txt` is on partition 1.

### 88PA6170 family (DP200 family, 3DWOX 1)

New. The pieces exist from the SD-card root the DP200 first ran from:
`dp200-start.sh` takes its root from where it lies and already stops
stock's programs. What the portable start adds:

- **Runs after stock is up.** The hook is called before stock starts
  Wi-Fi and its app, so the job waits until `UIManager` runs and the
  radio has an address (up to 60 s; killing the app earlier left the
  3DWOX 1's radio without scans, Fredrik Gustafsson's finding), then
  stops `reset_monitor` first (it would write `/resetlog.txt` to the
  NAND), then the rest.
- **No file on the NAND.** Stock's `/var` is on its NAND root, so our
  scripts' pid files go to a RAM folder (`DP200_RUN`) instead of
  `/var/run`. `/etc/resolv.conf` is rewritten by DHCP, as stock itself
  does.
- **The model** (`etc/dp200/model`) and the machine file are read from
  the printer's database at every start, since the stick may have been
  in another printer.
- A printer that has our system installed (`/etc/dp200-boot.sh` or
  `/DEBUG_MACHINE`) is left alone: its own system starts.
- **The 3DWOX 1 starts with its full config** (owner's decision
  2026-12-08; no 3DWOX 1 has run it). Same script, `RODUP_` firmware,
  the 3DWOX 1's model IDs; an ID on the other line's firmware is
  refused.
  - **The driver board is read twice while stock still runs**, and both
    readings must agree or stock stays: the board-select pin
    (`/sys/class/gpio/gpio64/value`, which stock exported; 1 = A4982,
    0 = TMC2224) and the X, Y, E current counts stock set (PWM blocks
    27, 29, 31, read through the stick system's Python and `/dev/mem`:
    199/1 on all three = TMC2224). Both come from reading the stock
    program ([model_intake_results.md](model_intake_results.md),
    "Read later"); the pin was seen low on
    a TMC2224 3DWOX 1 (2026-12-30), the counts on none, and the
    register read has only run under our kernel on the dev DP200. The
    cross-check is there because the TMC2224 file on an A4982 board
    would be that board's maximum current.
  - **Config:** `printer_3dwox1.cfg` (made at image build from
    `klipper/config/3dwox1/printer.cfg` by
    `install/usb/printer_3dwox1.sh`) becomes the printer's
    `printer.cfg` at the first start; it includes `3dwox1_board.cfg`,
    which the start script copies from the found board's file at every
    start. A4982: `dp200_machine.cfg` from the database, as on the
    DP200. TMC2224: no machine file (stock ignores the stored offsets
    there); the board file has the currents and the 2 mm/s Z speed.
  - **TMC2224 set-up:** none from us. The drivers keep what stock gave
    them at this boot, since stock always starts first on a stick run.
  - A refusal after the stick's system is mounted copies the log to
    the system partition (`var/log/k_usb_last.log`), so the owner can
    send it.
  Nobody here has a unit.

## What the systems are made of

- **The 6270 start folder (`stage/`):** taken from a clean archive of
  the owner's 1X root (`make_stick_root.sh`, passed by
  `check_stick_root.py`); nothing else of that archive is used since
  2026-12-11. Over it the builder puts this checkout's start scripts
  and every model's configs. (The 1X and 2X themselves run checkout
  `9b174ab` with three modules copied in, the pin's host code except
  for one comment line in `upc_stats.py`; the stick's system has fork
  `5fcaf77e3`, the same host code.)
- **Firmware, one pair from the fork pin for every 6270 model**
  (`install/x1/build_fw_6270.sh`): `klipper_x1_io.bin` and
  `klipper_x1_fm.bin`. The 7X and 5X have their extruder and feed
  engines the other way round from the 1X and 2X; their config says so
  with its direction pin names (`smot_dir_e4`, `smot_dir_f3`, fork
  `e3034b25d`), so they need no build of their own. The first image
  of 2026-12-08 carried three pairs (the 1X's and the 2X's own files
  and a 7X build): one firmware at three ages, with identical commands
  and only pin names added between them.
- **The system (partition 2):** the stick installer's payload as it
  was built (`26c50d2c`, port `e899f22` of 2026-12-30, with fork
  `7d2202c22`), with
  its stock-side start scripts (`dp200/`) and the screen app replaced
  by this checkout's, and the 3DWOX 1's config files added.

## Build and check

```
python -I install/x1/usb/pack_usb.py --survey <sindoh-model-survey> --out SHE --model all
sh install/x1/build_fw_6270.sh FW          # the firmware set, from klipper/FORK
FW_DIR=FW \
  sh install/x1/usb/build_stick_image.sh HF_ROOT.tar.gz dp200_klipper_payload.tar.gz SHE OUT.img
sh install/x1/usb/verify_stick_image.sh OUT.img
python3 -I install/x1/usb/make_stick_update.py OUT.img OUTDIR     # the update file
```

In WSL as a normal user (fakeroot); about two minutes. The checker
reads the image without mounting it: partition table, clean file
systems, the labels by the same bytes the start scripts read, no ext4
feature the old kernels lack, the start file in every model folder,
every file a start script asks for, and nothing of an owner in either
system. Inputs, firmware and the built image are on the dev PC in
`D:\DP200\backup\all_models_stick_build\` (local, never published
from there).

## Writing the stick and the first runs

The newest image, version 2027.01.05 of 2027-01-02 (Mainsail v2.20.0),
is `klipper_usb_all_20270102.img.xz` in the build folder (56 MB; the
unpacked image is 1.9 GB, md5 `4a5d1bc1ad98afa6703195032790f021`, in the
`.md5` file beside it; its update file is
`klipper_stick_update_2027.01.05.tar`). It is the first with the Z fix of
2027-01-01 (hardware_notes.md, "Z slips on lifts"): **do not use an older
one on a 1X or 2X**, its parts come out too tall. Not on a printer yet.
The older ones are kept there in folders by version: `image_20270101\` is
2027.01.01, the one the 2X's stick was written with, `image_20270103\`
the one it updated itself to.
Any
stick of 4 GB or more; everything on it is overwritten. On Windows, a
raw-image writer that takes `.img.xz` (balenaEtcher, Rufus, Raspberry
Pi Imager's "use custom"); Windows then shows only the small first
partition and may offer to format the others: do not.

Then, with the owner at the printer (TODO, "Owner at a printer"):
the 2X first (it starts Sindoh's program at power-on and has nothing of
ours inside but the SD card partition), then the 1X (its own installed
start set to a stock boot first), and on each: our screen and Mainsail, the printer's folder on
partition 4, WiFi carried over from Sindoh's settings, the stick pulled
while idle, and nothing new on the printer afterward.

### First run on the 2X (2027-01-01, version 2027.01.01)

A 16 GB "General UDisk", written with Rufus, in the 2X at power-on, the
bed empty; watched over SSH (the 2X's remote shell file beside ours in
`_update_rodin_prime`: both run). No motion and no heat in the start;
afterward, with the owner at the printer, X (both heads), Y and Z homed
without an error, Z at the calibrated 1.345.

| Time after power-on | What |
|---|---|
| 21 s | Sindoh's start runs our start file, with the stick in from the start |
| 24 s to 7 min | partition 4 stretched from 500 MB to 13.5 GB (200 MB of writes) |
| 7 min 5 s | the system on partition 2 mounted, the printer's folder made, x1_boot started |
| 7 min 47 s | x1_boot done: Klipper, our screen, the web server and the camera started |
| about 12 min | Moonraker up, Mainsail connected: its new database alone took 3 minutes |

- Klipper ready, both MCUs, temperatures and filament sensors read
  sensibly, heaters off, no config warnings. `x2_machine.cfg` right (NAND
  board, older Y unit).
- The fixed Wi-Fi address and the saved networks came over from Sindoh's.
- **Nothing on the printer changed after the takeover:** the files on the
  NAND newer than power-on are all from Sindoh's own start (17:14 to
  17:20, ours took over at 17:21); the SD card had no write at all.
- **The stick decides the speed.** This one reads 9 MB/s but needs about
  5 s for one synced 4 KB write (8 MB in one piece: 1.4 MB/s). Moonraker's
  database makes many of those. Once started, Moonraker answers in 0.1 s.
  A 14-minute print with 27 tool changes did not pause once.
- **A cheap stick is the normal case** (owner, same day: this one was a
  giveaway, and others will use the like). What is slow or unreliable on
  this one is ours to work around (TODO 81), not a reason to ask for a
  better stick.
- A fresh stick has the template's Z (`position_endstop: 1.420`); this
  printer's calibrated value is 1.345. The owner's value, filament guide
  and bin counts were copied onto the stick by hand. An owner who already
  has our system in the printer must do the same or calibrate again.
- Two faults, fixed for the next version: no `wpa_cli` in the 2X's stock
  system (no address after a reconnect with DHCP), and the slow stretch.

## Updating a stick

Built 2027-01-01 (owner: build it). Tested on the PC and, without writing,
on the dev DP200 (the check of a whole update file: 81 s, 38 MB of
memory). First install on a printer, the 2X on 2027-01-01: refused after
5 minutes, the running version untouched ("the stick did not keep what was
written"). The data was right, but this cheap stick returns a wrong piece
about once in 5 GB without an error (read 20 times over since; the cause,
stick or USB side, is not settled). Since 2027.01.03 a piece that differs
is read again, and only one that stays wrong is a failure. The second
install the same evening (2027.01.03) went through: after switching off
and on the 2X started partition 3 by itself ("a new version, start 1 of
3"), Klipper was ready 2.5 minutes after power-on, and the version was
marked good a minute later, with this printer's settings. Not tried yet:
GO BACK, and a version that cannot start.

**For the user:** SYSTEM, UPDATE on the touch screen. CHECK NOW looks for
a newer version; INSTALL downloads it. Without internet: copy
`klipper_stick_update_VERSION.tar` onto the drive a PC shows for the
stick, and the same page offers it. Then switch the printer off and on.
Settings, calibration and print files stay. GO BACK starts the version
before; STAY undoes either before the restart.

**How it works.** Partitions 2 and 3 are two places for the system. In
each one's root, `STICK_SLOT` has a number and a state (new or good), and
`STICK_TRIAL/` has each printer's own experience with it:

1. `install/display/stick_update.py` checks the whole file first, then
   makes the place that is not running invalid, writes it, reads it back
   and compares. The first MB, without which it is no file system, is
   written last. It is then marked new, with the higher number.
2. The start script on partition 1 starts the higher number. It counts
   this printer's starts of a new one.
3. The screen app marks it good for this printer once Klipper is ready.
   After three starts without that, this printer starts the other one. A
   start the printer itself refuses (unknown model, driver board not
   certain) is not counted. GO BACK is tried out the same way.

So a pulled stick, a power cut or a damaged file leaves the running
system as it was. An update is refused while the printer prints or moves,
stops within seconds if a print starts, and is refused when this
printer's settings are not on partition 4. The UPDATE page also opens when
Klipper is not ready.

**What an update can change:** everything in the system, the start
scripts included: the start file on partition 1 only picks the system and
then runs that system's own copy. It cannot change the start files on
partition 1, the partition sizes, or the system's size beyond 600 MB (280
MB used now): that takes a new image.

**What a new image does:** it erases the whole stick, the printers'
folders included. Sticks of the layout before 2027-01-01 need it once.

**Limits:** an install keeps a copy of this printer's config files
(`config_before_update/` in its folder, the last three); going back does
not put them back by itself, and Moonraker's database stays as the newer
version left it. A Mainsail updated on the screen is part of the system,
so an update brings its own version again. The download is checked against a checksum from this
repository over HTTPS; there is no signature.

**Publishing a version** (a step of its own, owner's decision):
`make_stick_update.py IMAGE OUT --url ADDRESS` writes the update file and
`stick_latest.json`. Put the file into a GitHub release of this
repository, then replace `install/x1/usb/stick_latest.json` with the new
one: from then on every stick finds it. The list is empty until the first.

## Not in the first stick

- "Install to this printer" from the running stick (PROJECTS #13,
  point 5).
- One armel system for every model. **It would run:** the DP200
  payload's armel root, unpacked into a test folder on the owner's 1X
  (stock kernel 4.2.8) and entered with `chroot`, ran its Python
  (3.13, `arm-linux-gnueabi`), loaded Klipper's compiled helper, both
  Python environments, Pillow, `upctool` and nginx (2026-12-08; the
  folder was removed again, nothing was started). What it takes: the
  1X/2X/7X start scripts, configs and firmware in that root, one
  Klipper host version for all models (the 1X and 2X run an older one
  with local changes), and a full test on the 1X and 2X.

## Where each model can be tested

| Model | Can run here | State |
|---|---|---|
| 1X | yes (owner's unit; set its hook to a stock boot first) | the old one-model stick ran; the new layout has not |
| 2X | yes (owner's unit) | not run from a stick |
| DP200 family | **not on the dev DP200**: it boots our kernel from mtd0 and has no stock root left. The work printer has our system installed (stock's app removed). Needs a stock DP200; the dev unit is not reverted for this (owner, 2026-12-09), so until it is on stock for another reason the first reports come from testers | not run |
| 7X / 5X | no unit | written from the firmware, not run |
| 3DWOX 1 | no unit and no tester yet. Two owners known, both with the TMC2224 board: Fredrik Gustafsson (no answer since 2026-11-20) and the owner of the survey report of 2026-12-30 (not asked yet). That report has every command and file system the start needs, an accepted model ID and firmware, and the board pin at the expected level | our system printed on his, installed by hand; the stick start is not run |

## Progress

| Piece | State |
|---|---|
| This design | written 2026-12-08 |
| Pack tool: all five folders | done (`install/x1/usb/pack_usb.py --model all`) |
| Update function: two places for the system, fallback, the UPDATE page | written 2027-01-01 (`install/display/stick_update.py`, `test_stick_update.py`); not run on a printer |
| 6270 start script: 2X, printer folders | written (`install/x1/usb/unmistakable_klipper_usb.sh`, `x1_boot.sh` takes the 2X from a stick) |
| Image builder: four partitions, one system | written (`install/x1/usb/build_stick_image.sh`) |
| 6170 start script | written for the DP200 family and the 3DWOX 1 (`install/usb/unmistakable_klipper_portable.sh`; our scripts' run files to RAM by `DP200_RUN`) |
| README on the stick | written (`install/x1/usb/README_stick_all.txt`) |
| Firmware pair per board | done (`x1_stage4.sh`; the builder wants all six files) |
| Image built | 2027-01-01, version 2027.01.01 (one system in two places, four partitions): 1.9 GB (56 MB packed), from the v0.1.2 test payload `26c50d2c` and the `stage/` folder of the 1X archive of 2026-12-08; with its md5 and update file in the build folder on the dev PC. One script there runs pack, build, the checker, both start tests and the packing (`all.sh`); `quick.sh` runs the tests alone, `mutate.sh` breaks the code on purpose and looks whether they notice |
| Offline checks of the image | pass (`install/x1/usb/verify_stick_image.sh`) |
| The start scripts' logic on a PC (stand-ins for the printer's files) | pass: `install/x1/usb/test_usb_start.sh OUT.img` (21 checks: a 1X on a stick 1 GB larger than the image, where the table entry is rewritten and the file system grown and checked; a 2X; a 7X with and without `KLIPPER_FULL.txt`; an unknown board; a second call) and `install/usb/test_portable_start.sh` (46 checks: partition growth, the folder in the system partition when the data partition cannot be used, DP200, the same printer again with a newer system, DP201, a 3DWOX 1 on each driver board and with readings that disagree, and every refusal) |
| First run on the 2X | 2027-01-01: starts at power-on and runs (above); homing, an update from a file and a two-head print done the same day; the stick pulled is open |
| First run on the 1X | open |
