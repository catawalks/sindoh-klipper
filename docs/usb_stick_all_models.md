# One run-from-USB stick for every model

**Status (2026-12-08): the image is built and passes its offline
checks; nothing of this layout has run on a printer (the owner has no
stick at hand yet).** The 1X-only stick that did run is in
[1x_usb_stick.md](1x_usb_stick.md); this page is its successor
(PROJECTS #13). Progress and what is tested: the table at the end.

One image, written to one stick, starts our system on whichever of
these printers it is put in, and writes nothing to the printer: DP200
family (DP200, DP201, DP203, DP102), 3DWOX 1, 1X, 2X, 7X / 5X. Take it
out, power off and on: stock again.

## The stick

An MBR disk image (the DP200's 3.2 kernel reads no GPT) with four
partitions:

| # | Format, label | Size in the image | Holds |
|---|---|---|---|
| 1 | FAT32, `KLIPPER` | 64 MB | One folder per model line, each with the start file packed with that line's key, and the README. This is all stock ever looks at |
| 2 | ext4, `klip-6270` | about 1.7 GB | The system for the 88PA6270 machines (1X, 2X, 7X, 5X): Debian trixie armhf, as on the 1X stick |
| 3 | ext3, `klip-6170` | about 0.6 GB | The system for the 88PA6170 machines (DP200 family, 3DWOX 1): Debian trixie armel, the stick installer's payload |
| 4 | ext3, `klip-data` | 1000 MB; grown to the end of the stick at the first start on a 1X, 2X, 7X or 5X | Everything that belongs to a printer or its owner: one folder per printer, named by its wired MAC address |

Why it is cut this way:

- **Two systems, not one.** The 3.2 kernel has no Thumb support, so
  the DP200 family needs armel; the 1X family's root, firmware build
  and Python environment are armhf and proven. armel would run on the
  newer machines too, and one root for all is the better end state, but
  it means rebuilding and re-testing the 1X/2X side: later, not for the
  first stick.
- **ext3 for partitions 3 and 4.** ext3 is built into the 3.2 kernel;
  ext4 there is a module that stock loads at boot, one more thing to
  depend on. The 4.2 kernel mounts ext3 through its ext4 driver.
  Partition 2 stays ext4 without `metadata_csum`, `64bit` and
  `orphan_file`, as on the 1X stick.
- **Data apart from the systems** (PROJECTS #13, point 4). A new image
  or an update replaces partitions 2 and 3 and never touches a
  printer's calibration, print files or history. A stick moved to
  another printer finds or makes that printer's own folder.
- **The data partition is the one that grows**, being last: print
  files are what needs the room. It is grown with the printer's own
  `fdisk`, `e2fsck` and `resize2fs`, which the 88PA6270 machines have
  (checked on the owner's 1X and 2X). The DP200's BusyBox has `fdisk`
  but no `e2fsck` or `resize2fs`, so the DP200 and 3DWOX 1 start
  (2026-12-11, not run on a printer) does the table step with stock's
  tools before anything of the stick is mounted, and the file system
  step with our armel system's `e2fsck` and `resize2fs` through
  `chroot`, after partition 3 is mounted and before partition 4 is.
  Those two tools grew an ext3 test image with the build's options on
  the dev DP200. The image carries 1000 MB there (empty space packs to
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
   with, and partitions 2 to 4 by number, checked by label.
3. First start on a larger stick (6270 machines): partition 4 is
   stretched and its file system grown, before anything is mounted.
4. It mounts the family's system partition and partition 4 under `/tmp`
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
    "Read later"); neither has been read on a 3DWOX 1, and the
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
    partition 3 (`var/log/k_usb_last.log`), so the owner can send it.
  Nobody here has a unit.

## What the systems are made of

- **armhf system (partition 2):** a clean archive of the owner's 1X
  root (`make_stick_root.sh`, read on the idle printer, passed by
  `check_stick_root.py`), so it is the Klipper host code the 1X and 2X
  run today (the two printers' `klippy` trees are file for file the
  same, checked 2026-12-08). That is checkout `9b174ab` with three
  modules copied in (`feed_encoder.py`, `feed_until.py`,
  `sindoh_sound.py`, each the same file as in the fork pin): the pin's
  host code except for one comment line in `upc_stats.py`). Over it the builder puts this checkout's start scripts, every
  model's configs and the screen app.
- **Firmware, one pair from the fork pin for every 6270 model**
  (`install/x1/build_fw_6270.sh`): `klipper_x1_io.bin` and
  `klipper_x1_fm.bin`. The 7X and 5X have their extruder and feed
  engines the other way round from the 1X and 2X; their config says so
  with its direction pin names (`smot_dir_e4`, `smot_dir_f3`, fork
  `e3034b25d`), so they need no build of their own. The first image
  of 2026-12-08 carried three pairs (the 1X's and the 2X's own files
  and a 7X build): one firmware at three ages, with identical commands
  and only pin names added between them.
- **armel system (partition 3):** the stick installer's payload as it
  was built (`35db222` of 2026-11-30, the v0.1.2 test payload), with
  only its stock-side start scripts (`dp200/`) replaced by this
  checkout's, which know `DP200_RUN`.

## Build and check

```
python -I install/x1/usb/pack_usb.py --survey <sindoh-model-survey> --out SHE --model all
sh install/x1/build_fw_6270.sh FW          # the firmware set, from klipper/FORK
FW_DIR=FW \
  sh install/x1/usb/build_stick_image.sh HF_ROOT.tar.gz dp200_klipper_payload.tar.gz SHE OUT.img
sh install/x1/usb/verify_stick_image.sh OUT.img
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

The image of 2026-12-08 is `klipper_usb_all_20261208.img.xz` in the
build folder (234 MB; the unpacked image is 3.4 GB, md5
`55a610fc4af926bc54fc9b29eec74a10`, in the `.md5` file beside it). Any
stick of 4 GB or more; everything on it is overwritten. On Windows, a
raw-image writer that takes `.img.xz` (balenaEtcher, Rufus, Raspberry
Pi Imager's "use custom"); Windows then shows only the small first
partition and may offer to format the others: do not.

Then, with the owner at the printer (TODO, "Owner at a printer"):
the 1X (its own installed start set to a stock boot first), the 2X,
and on each: our screen and Mainsail, the printer's folder on
partition 4, WiFi carried over from Sindoh's settings, the stick pulled
while idle, and nothing new on the printer afterward.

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
- A/B system partitions for updates.

## Where each model can be tested

| Model | Can run here | State |
|---|---|---|
| 1X | yes (owner's unit; set its hook to a stock boot first) | the old one-model stick ran; the new layout has not |
| 2X | yes (owner's unit) | not run from a stick |
| DP200 family | **not on the dev DP200**: it boots our kernel from mtd0 and has no stock root left. The work printer has our system installed (stock's app removed). Needs a stock DP200; the dev unit is not reverted for this (owner, 2026-12-09), so until it is on stock for another reason the first reports come from testers | not run |
| 7X / 5X | no unit | written from the firmware, not run |
| 3DWOX 1 | no unit and no tester (Fredrik Gustafsson's, TMC2224 board, is the only one known; he has not answered since 2026-11-20) | our system printed on his, installed by hand; the stick start is not run |

## Progress

| Piece | State |
|---|---|
| This design | written 2026-12-08 |
| Pack tool: all five folders | done (`install/x1/usb/pack_usb.py --model all`) |
| 6270 start script: 2X, four-partition layout, printer folders | written (`install/x1/usb/unmistakable_klipper_usb.sh`, `x1_boot.sh` takes the 2X from a stick) |
| Image builder: four partitions, two systems | written (`install/x1/usb/build_stick_image.sh`) |
| 6170 start script | written for the DP200 family and the 3DWOX 1 (`install/usb/unmistakable_klipper_portable.sh`; our scripts' run files to RAM by `DP200_RUN`) |
| README on the stick | written (`install/x1/usb/README_stick_all.txt`) |
| Firmware pair per board | done (`x1_stage4.sh`; the builder wants all six files) |
| Image built | 2026-12-08, port `025326d` (fourth build: the 3DWOX 1 start and its config files): 3.4 GB (234 MB packed), from the 1X archive of that day and the v0.1.2 test payload; `klipper_usb_all_20261208.img.xz` with its md5 in the build folder on the dev PC. One script there runs pack, build, the checker, both start tests and the packing (`all.sh`) |
| Offline checks of the image | pass (`install/x1/usb/verify_stick_image.sh`) |
| The start scripts' logic on a PC (stand-ins for the printer's files) | pass: `install/x1/usb/test_usb_start.sh OUT.img` (19 checks: a 1X on a stick 1 GB larger than the image, where the table entry is rewritten and the file system grown and checked; a 2X; a 7X with and without `KLIPPER_FULL.txt`; an unknown board; a second call) and `install/usb/test_portable_start.sh` (37 checks: DP200, the same printer again with a newer system, DP201, a 3DWOX 1 on each driver board and with readings that disagree, and every refusal) |
| First run on the 1X and 2X | waits for a stick |
