# Changelog

Newest first. One or two lines per item, with the commit where there is
one. The detail for everything up to 2026-11-12 is in
[TODO_archive_2026-11-12.md](TODO_archive_2026-11-12.md) and the other
files in this folder; `git log` has the rest.

## 2027-01-01

- **2X: no tilt measurement before a print by default** (owner):
  `variable_at_start: 0`. The touch runs through the removable bed plate
  and failed at two of three print starts (TODO 82).
- **2X: parts 60 % too tall, cause measured:** the Z motor slips one
  cycle per lift since the corner speed went to 14 (`c345e0d`); table in
  hardware_notes.md, "Z slips on lifts"; new `tools/z_lift_test.py`.
  Fixed the same day (corner speed 5, `max_z_accel` 50, slicer lifts at
  2 mm/s; owner) and measured on the 2X; the 1X has the values, untested.
- **First run of the all-models stick on a printer: the 2X starts from
  it** (version 2027.01.01; docs/usb_stick_all_models.md, "First run on
  the 2X"). At power-on, without typing; Klipper, screen, Mainsail and
  camera run; the fixed Wi-Fi address came over; no file on the NAND
  changed after the takeover and the SD card was not written. Found and
  fixed: the 2X's stock system has no `wpa_cli` (`x1_web.sh` now uses
  ours from RAM; tried on the 2X with a reconnect), and stretching the
  data partition wrote 200 MB (now about 14 MB). Homed on all axes with
  both heads (owner at the printer): the first motion of this firmware
  build on the 2X. No heat yet.
- **First print from the USB stick, on the 2X** (its first prints under
  Klipper were from the SD card: `blender_collar_draft`, two colors, 72
  tool changes, 4.5 hours, completed 2026-12-03; corrected by the owner,
  this entry first said otherwise). The owner's
  parts: four screw post spacers, OD 5.10, ID 3.40, 4.80 mm, PLA; two per
  head, prime tower. 14 minutes of printing, 27 tool changes of about 10
  s, no pause, no error, nothing written to the printer. The
  parts are a failure all the same: strings, and gaps between the layers
  on head 1's (owner's photos; TODO, 2X print tests). New in
  it: the stick, the tilt measurement in a print start, the prime tower,
  and the firmware build of 2026-12-08 (not moved or heated with before).
- **Stick version 2027.01.05 built** (2027-01-02): the Z fix, no touch
  before a print on the 2X, the hot wipe and the idle time fix. All PC
  tests pass; the configs in the update file compared with the repo. Not
  on a printer yet.
- **Two-color spacers printed again on the 2X with the Z fix** (two per
  head, 27 changes, prime tower, no error): green much better, with a bit
  of stringing that the owner puts down to the filament; yellow better
  still.
- **Print start, 1X and 2X: the nozzle is wiped hot before the tilt
  measurement** (at print temperature, then cooled to 150 C and wiped
  again): a touch failed on the 2X with plastic on the tip (TODO 82).
  Rendered and linted, not run yet.
- **Screen: the idle time counts from the end of a print** (or of
  heating): the lamp and the screen went off one second after that print.
  Heating nozzle 2 alone counts as busy too.
- **2X profile for PrusaSlicer:** its own priming lines are off
  (`single_extruder_multi_material_priming = 0`): with a wipe tower on
  they lie on our prime line.
- **The 2X updated itself from a file on the stick, 2027.01.01 to
  2027.01.03, and came up by itself** (second try): partition 3, start 1
  of 3, Klipper ready 2.5 minutes after power-on, marked good a minute
  later; settings and the calibrated Z kept. One promise was wrong: the
  page said the version brings Mainsail, and it carried the payload's old
  v2.19.0 (owner noticed). The build now puts in the newest Mainsail
  (`MAINSAIL=`), and the page names its version.
- **First update install on a printer: refused, and the installer
  improved.** On the 2X it wrote 2027.01.02 in 5 minutes, then said the
  stick had not kept the data; 2027.01.01 went on untouched. Every byte
  was on the stick: a read now and then comes back wrong without an error
  (twice in about 12 GB; memory and processor tested clean). A piece that
  differs is now read again, up to five times. From version 2027.01.03.
- **A real Mainsail update, v2.19 to v2.20.0, on the dev DP200 and the
  1X** (owner; TODO 7 done): both report v2.20.0, valid, and serve it.
- **The UPDATE page says what to press** (owner, trying it on the 2X: two
  green buttons and no order; "web interface" under UPDATE told nothing).
  One green button at most, first in the row, and the line at the top
  names it; Mainsail is not offered beside a whole new version, which
  brings its own. From version 2027.01.03.
- **The all-models stick can be updated** (owner: build it): a second
  place for the system on partition 3 (the printers' folders are partition
  4 now), `install/display/stick_update.py`, buttons on the UPDATE page, a
  fallback to the older version after three failed starts, and each
  version brings its own start scripts. From a download or a file copied
  onto the stick. PC-tested; the file check ran on the dev DP200. Two
  reviews by separate agents found 20 or so faults, all fixed with a test
  each but one that is documented (an update brings its own Mainsail). One
  was older: the 1X/2X start file could run more than once per power-on.
  Not run from a stick, nothing published.
- **First survey report from a 3DWOX 1** (and from a 3.2 kernel printer:
  survey v1.3 works there; TODO 77's old text). Stock US unit, TMC2224
  board. 133 of 138 comparable database settings are the values read from
  the firmware, the other five are the motor offsets at 99. Board pin low =
  TMC2224 confirmed, 128 bytes on the driver port = the four registers of
  four drivers, 60.3 MB free on the root. Facts: sindoh `docs/3dwox1.md`;
  score: docs/model_intake_results.md. Docs and comments only.

## 2026-12-30

- **Slow flash writes: cause found, fix built** (TODO 40; sindoh-kernel
  `7670206`, `73e3ba6`). Measured on the idle dev DP200: 94.6 to 94.9 pages/s,
  CPU idle, no NAND interrupts. The wait after each page slept 100 us, which
  lasts until the next 10 ms tick; a trace of November shows one page taking
  10.000 ms. Patch 0029 waits for the interrupt instead. Reviewed by separate
  agents against Sindoh's driver: no fault found in the code. Not run on a
  printer yet. New: `tools/nand_prog_speed.py`.
- **The kernel repository could not have rebuilt the running kernel:** the
  final two-CPU freeze fix (new 0012, 0024, 0025, `nandboot.config`) and the
  Wi-Fi reload patch 0028 were only on the build box. Copied in. A build from
  the repository now has the running image's sources and config, plus the
  changes made since.
- **Wi-Fi watch** (`dp200-wifi-watch.sh`, `50a01ae`; owner: build it):
  a log line per lost link, one saved log set per outage, and on our
  kernel a driver reload when two scans find no network at all. Not after
  a command timeout and not without `mlan0`: the unload would then be a
  bare USB reset, which has lost the module before. Every saved set now
  has `dmesg` and our own logs whatever their age. The WiFi page says when
  the printer has to be switched off. Simulated failures on the PC
  (`tools/test_dp200_wifi_watch.sh`); on the dev DP200 a reload took about
  10 s, a killed `wpa_supplicant` was noticed and recovered by itself, and
  the watch starts at boot.
- **No program can cut the Wi-Fi module's power:** hub ports and root
  port switched off for 10 s, module and camera kept their supply
  (sindoh-kernel `docs/wifi_88w8782.md`).
- **The work stick's payload ran on a DP200:** the Klipper, firmware and
  shipped config of `f190c61f`, started on the dev DP200 from a folder of
  its own, reached "ready" in 6 s. No motion, no heat.
- **Dev DP200 brought up to date:** Klipper `7d2202c22` (was the
  "beeper" build, same code but for `bed_tilt.py`), `dp200_printer.cfg`
  and `dp200_macros.cfg` (8 h pause, filament guide option), all
  `/dp200/*.sh`. Backups: `klippy.before_20261230`, `*.before_20261230`,
  `/root/before_78_20261230`.
- **DP201 open filament:** the stick file also clears the 2017 firmware's
  "on" value; the history in the dev printer's NAND image shows how the
  service switch gets set (`sindoh` `9c7cf4e`).
- **Wi-Fi watch, second version** (`1f07c90`, after a review): a module
  that stopped answering is never reset again until the printer was
  switched off, whatever is in the log by then. 26 simulated failures.
- **G-code uploads that do not fit are refused** (TODO 40): a Moonraker
  component of ours keeps 15 MB of the flash free, gives the reason and
  names the files longest not used; it deletes nothing. Uploads no longer
  go through the 64 MB RAM disk. On the dev DP200 a 70 MB file was stored
  in 24 s; the first try of one that does not fit ended in nginx's "504"
  after 60 s and left its partial file for minutes, because deleting on the
  slow flash held up all of Moonraker. Fixed (longer nginx times, deleting
  in a thread): refused with the reason after 58 s, Moonraker answering
  within 0.6 s all the time; a canceled upload is cleaned up.
- **Screen app tests run on the PC for every model**
  (`install/display/run_tests.sh`: 41 runs, under 20 s). App faults fixed
  on the way: SAVE lay over BED on the 2X/7X PID page, a crash on a DP201
  (no heated bed), GUIDE shown without its macro, the 7X's head sides
  swapped on two pages, NETWORK naming Sindoh's screen after a cold start.
  Running on the dev DP200 and the 2X.
- **1X installer stick** (`unmistakable_klipper_install_1x.sh`, archive from
  `make_update_1x.py --root`, `pack_usb.py --model 1x-install`): written and
  PC-tested (215 checks), not run on a 1X. The uninstall stick now deletes
  `boot.sh` first, and both halt Sindoh's file check before they delete the
  start file (it could have asked for a recovery boot). `check_stick_root.py`
  reads every text file in the settings folders; `build_root_1x.sh` copies
  the three network scripts.
- **1X uninstall and update from a USB stick**: written and PC-tested (119
  checks), not run on a 1X.
- **Firmware reads written up** (`74762d4`): Z ready height, DP200 Z
  homing, heat limits, FM commands 63 and 64, M codes. The motor current
  rule of TODO 49 was done in `19f2541` already.
- **New test payload `26c50d2c`** (port `e899f22`): Wi-Fi watch, upload
  check, screen fixes; firmware, Klipper and Debian root as in `f190c61f`.
  **All-models image rebuilt** with it (`klipper_usb_all_20261230`), so the
  1X and 2X configs' `SET_BED_TILT` has its command (TODO 74b done). The
  checker, 21 start checks and 46 portable checks pass; neither has run on a
  printer.
- **Slow flash writes found** (TODO 40): about 0.5 MB/s of G-code on the
  dev DP200 with the CPU idle.
- **Intake tools:** `--heads`, `--moves` from the program's own move
  routines, `--strings`, `--help`; two faults of the probe fixed.
- **Failure detection guide** ([docs/failure_detection.md](../failure_detection.md)):
  PrintGuard on a PC is the recommendation; nothing tried yet.
- **DP201 open filament, second version** (`sindoh` `8d91b15`): retried and
  checked writes, only on 2020 firmware or newer, one record per printer.
- **Kernel start script** refuses a stock root in mtd6 (sindoh-kernel
  `56a220e`; not built yet).
- **Accelerometer:** `/dev/klipper_adxl` (TODO 19). 28b checked:
  `rootfs_inside.sh` builds `c_helper.so` with the root's own gcc before
  the runtime image leaves gcc out.

## 2026-12-29

- **Dev DP200 Wi-Fi loss** (owner's report): looked at the two log
  sets it saved; findings and proposals in TODO 78. It is at
  10.10.0.21 again (it was not off earlier that day, as assumed from
  one address: it was up without a network). The seven screen tests
  were then run on it against the new payload's screen code: all pass.
- **Work stick prepared for the work DP200** (owner): test payload
  `f190c61f` (build `4f519f1`), repacked on the PC from `ea217a89`
  with `tools/payload_repack.py` (now also carries `printer_name.py`);
  17 files differ, firmware and Debian root unchanged, compared member
  by member; configs lint clean; installer packed from HEAD. The old
  set is kept on the stick and in `release\v0.1.2\old_ea217a89`. Also
  on the stick: a read-only script that saves the open-material
  settings of the printer's stock database. Nothing of it has run on a
  DP200.
- **Open filament on a DP201, traced in RODIN_200730_2** (owner's
  question for a DP201 owner): the motion program has no model check
  (`openCartridgeSupport` alone); the touch screen shows OPEN MATERIAL
  on a DP201 only with `3DP201Q` / `AQ` / `CMQ` / `3DP202Q`, the
  service switch `openCartridge` = 1 and the cloud off. Sindoh's
  `tliQSet` lists DP200 IDs only. Written up in `sindoh`
  `docs/dp200_family_models.md`; stick files in `DP201_Open_Filament/`
  (`67dbf98`), PC-tested, not run on a DP201 (TODO 76).
- **Model survey v1.3** (`sindoh-model-survey` `70d9d01`, released): a
  3DWOX 1 owner got no file. Cause: the stick check used
  `/sys/class/block`, absent on the 3.2 kernel of the DP200 family and
  the 3DWOX 1 (`CONFIG_SYSFS_DEPRECATED`), so every run there stopped
  at once. Fixed, plus a `survey_started.txt` note on the stick.
  PC-tested per layout; full run on the 2X by hand (TODO 77).

## 2026-12-19

- **2X tilt correction on by default** (owner), as on the 1X:
  `variable_tilt: 1` in `x2_printer.cfg`. Every 2X print start now
  measures the three notches with head 1. On the 2X; not run with
  motion (TODO 74).

## 2026-12-12

- **2X tilt correction option** (owner: the same option as the 1X):
  `[bed_tilt]`, `_LEVEL_MEASURE` and `_LEVEL_TILT` in `x2_printer.cfg`;
  with `tilt` 1 in `_LEVEL`, `PRINT_START` makes head 1 the active
  head, heats nozzle 1 to 150 C, wipes it and touches the three
  notches before the nozzles go to print temperature. Off by default
  (stock's database value for the 2X). The fork's `bed_tilt.py`
  (`7d2202c22`) and the config are on the 2X; Klipper was stopped and
  started there with the stage script. Checked without motion: lint,
  the plane from sample heights, the 0.5 mm limit, clear, the start
  sequence rendered for one head, head 2 only and both. Not run with
  motion (TODO 74).
- **Pause: the bed stays on 8 h** instead of 4 (owner), in the DP200,
  1X, 2X and 7X configs. Running on the 1X and 2X.
- 1X: a print start with `tilt` 0 now clears a tilt left from before.
- Correction to 12-11: a config with `SET_BED_TILT` on a Klipper
  without it does not stop a print start; the line is skipped with an
  "Unknown command" message (TODO 74b).

## 2026-12-11

- **1X tilt correction** (stock's "active leveling"; owner's request):
  `[bed_tilt]` in `x1_printer.cfg`; `PRINT_START` touches the three
  notches before each print and `_LEVEL_TILT` sets the plane, zero at
  the bed center, refused over 0.5 mm. Fork `7d2202c22` adds
  `SET_BED_TILT` (pin moved). Deployed on the 1X; checked there without
  motion (values set, limit, clear). First run with motion: TODO 74.
- **A restart on the 1X with `X1_PC` set cut the PC off** (found and
  undone the same hour): the start pins the PC's route to the wired
  port, which is on another network now. Started again without it.
  The old Klipper also has to be stopped first (`x1_stage4.sh stop`,
  then `start`): `start` alone left two running.
- **Long pause, weak layer: what is known** (owner's question; web
  research, mostly abstracts and forum reports). For PLA a cold layer
  by itself is not shown to weaken the bond (the new line reheats it;
  one study found no effect of layer time). The reports point at the
  bed cooling (part shrinks, lets go or sits lower), and at an empty
  or cold nozzle on the first moves. Supported fixes: bed kept hot,
  purge before resuming, the first layer hotter and slower. A hot pass
  without extruding: one untested slicer script exists, no
  measurements; heat from a pass is gone within about a second.
  Proposal in TODO 75.
- **Factory test mode has its own public page** (owner's request):
  `docs/factory_test_mode.md` in the sindoh repository: entry, serial
  protocol, every mode and command, lines, persistent writes,
  cautions. Only FTDI adapters trigger it (the stock kernel's one
  USB serial driver).
- **Corner speed 14 on the 1X and 2X** (owner's decision):
  `square_corner_velocity: 14` in `x1_printer.cfg` and `x2_printer.cfg`,
  stock's 90 degree corner speed, up from Klipper's default 5. Not
  printed with yet (TODO 73).
- **Command probe: the set-up blocks, the fan command, a read watch**
  (TODO 59): `machine_Constraints` and the filtering block are built
  from the database and loaded; the 2X's board revision word and the
  "bed not used" switch found; the model ID to model word table read;
  earlier 1X and 2X results unchanged with the blocks loaded. `--fans`
  reads the fan command from the motion program on all five programs.
  Results page, "The set-up blocks in the probe".
- **Driver select codes are not stock's motor numbers** (found while
  reading the 2X's driver set-up): the 1X and 2X select routines
  differ, and so do the boards. 1X: codes 0, 2, 3, 4, 6 = X2, Y, Z,
  E2, C2; 2X: 0 X1, 1 E1, 2 Y, 3 C1, 4 X2, 5 E2, 6 Z, 7 C2.
  `x1_tmc.py`'s table is the 1X's (header says so now); the sindoh
  pages `1x.md` and `tmc2224_setup.md` are corrected. Nothing was
  written to a 2X driver by that table.
- **Stock's move planner and factory test read** (1X program, 2X
  compared; results page). Planner: Marlin-style jerk (XY 20, Z 0.1,
  E 5 mm/s), 16-block look-ahead, a fixed speed table (about 2400
  mm/s² mid-range, top 197.7 mm/s), no advance, no arcs; stock tilts
  Z along the three-notch plane in every print move on the 1X
  ("active leveling"). Factory test: a USB serial adapter at start
  puts stock into its test mode; modes, serial commands, the lines
  each test names, and what it writes. Our limits agree except the
  corner speed (TODO 73) and the tilt (TODO 74).
- **`x1_tmc.py` has a driver table per board** (1X; 2X added): the 2X
  one is stock's own set-up (TPWMTHRS 58 and IHOLD_IRUN 0x1f00 on all
  eight, GCONF 0x105 on the two extruders at select codes 1 and 5, no
  PWMCONF) and what the other registers read back as. Picked by the
  board name; new `table` command prints it. `check` passes on the dev
  2X (read-only, all 8 as stock leaves them); the 1X's writes are the
  same list as before (compared on simulated drivers). The 2X `setup`
  has not run on a printer; it refuses on the eMMC board. A 2X start
  now runs the read-only check (`x1_stage4.sh`).
- **2X: latch solenoids switch off by themselves after 30 s** in stock
  (1X the same); the 2X program's three driver writes read.
- **Probe: `--axis-moves`**: one move per axis with each program's own
  one-axis commands (read from its `StepperMove<AXIS>Accel` routines);
  DP200 and 3DWOX 1 X, Y, Z = stepper blocks 0, 1, 2, 1X Y and Z = 1
  and 2. **3DWOX 1, both driver boards in the probe:** X/Y homing 206
  against 100 mm/s, Z 3.09 against 2.70 mm/s (results page).
- **Probe: `--heaters` reads its commands from the motion program**
  (1X 16/17 and 18/19, DP200 22/23 and 24/25, 7X 116/117 and
  122/123). **`calls.py`** prints a switch with its cases and a call
  by address with its arguments. **`pages.py`** (new): the stock
  screen app's page list, which page each button leads to (1X: 105
  pages, 2X: 108).
- **Readers** (TODO 69): `fieldtst.py` and `blk.py` stopped at the
  first literal pool in a routine; `dbcalls.py` follows a row counter
  times a constant; `paramblk.py` reads one-row tables; `blk.py` marks
  conditional stores and word 0; `xrefpc.py` also finds references
  through the GOT and by absolute address.
- **The stick has one system for every model** (`8175833`): the armel
  payload root with the 6270 start folder added started the owner's 1X
  (Klipper ready, sensors, Mainsail, camera, screen app; then back to
  its installed system) and its programs ran under the 2X's kernel.
  Image: FAT + `klip-root` + `klip-data`, 56 MB packed (was 234), md5
  `6cabb49b...` (rebuilt at `c345e0d`, with the driver tool's 2X table and corner speed 14). A printer always gets its own folder. No print or
  move from it on a 1X or 2X yet.
- **The stick grows its storage on the DP200 and 3DWOX 1 too**
  (`35675ff`): table with stock's tools, file system with ours.
- **`xrefpc.py` found almost nothing** (it matched `add pc, pc, rm`
  only): fixed; the 2X blind run's missed case now gives all six
  references.

- **Database reader for any model** (TODO 61): `tools/intake/dbread.py`
  with the 1X program's 211 engine pairs as its default list; run on
  the 1X's, the 2X's and two DP200 databases (the DP200's lack 13 of
  the pairs, all two-nozzle or 1X-only settings).

- **Screen app on the dev DP200** (the same two files as on the 1X and
  2X; it ran the 2026-11-30 version). Its macros stay as they were, so
  the GUIDE switch does not show there yet.
- **`common/upc_hw.h` is the fork's again** (`3146459`): `upctool` and
  the probe firmware count the 88PA6170's five engines themselves, so
  the 2X's sixth is never written on a DP200. `tools/fork_check.sh`
  passes.

## 2026-12-09

- **Screen app on the 1X and 2X** (`dp200_screen.py` of `167249e` with
  `dp200_wifi.py` of `7381c6e`, which it calls): the print time line
  as Mainsail computes it, and the Wi-Fi watchdog fix. Old files kept
  beside them as `*.before_times`. Both idle at the time; only the
  screen app was restarted.

## 2026-12-08

- **The all-models stick starts the 3DWOX 1 with its full config**
  (`aeb3d82`, `025326d`; owner's decision). The driver board is read
  from the board-select pin and from stock's X, Y, E current counts
  while stock still runs; both must agree or stock stays and the log
  goes onto the stick. Image rebuilt (fourth build, md5 `55a610fc...`);
  PC test 37 checks. Not run on a 3DWOX 1.
- **3DWOX 1, TMC2224 board: Z current 30 instead of 99**
  (`3dwox1_board_trinamic.cfg`, owner's decision). Read from the stock
  programs of the 3DWOX 1 and the DP200: Z is set to 0 while the bed is
  lowered outside a print and to a fixed 30 after, so stock's Z sits at
  30 from the first homing on; the board-select pin is not inverted
  (high = A4982); X, Y, E are never lowered at idle
  (docs/model_intake_results.md, "Read later"). Z speed and Z homing
  speed on that board 2 mm/s (stock's cap) instead of 3, in the same
  file. Not run on a 3DWOX 1.
- **One FM image for the whole 6270 line** (fork `e3034b25d`, pinned):
  the 7X/5X engine layout was a build option and an FM file of its
  own; now the config names it (direction pins `smot_dir_e4`,
  `smot_dir_f3`). In the emulator (`tools/kemu.py`) the new file
  writes the same engine registers as the old 1X/2X build for their
  layout and as the old 7X build for the 7X's, less one repeated
  control write per engine; the DP200 build's writes are unchanged.
  The stick carries one pair (`build_fw_6270.sh`).
- **Pin firmware on the 1X and 2X** (owner's OK): first `5fcaf77e3`,
  then `e3034b25d`, by a Klipper stop and start on the idle printers.
  Both ready, temperatures, filament sensors and endstops as before,
  engine control registers as expected. No motion, no heat yet. The
  earlier files stay beside the new ones in `stage/fw/`.
- **Screen print time made to agree with Mainsail (TODO 65):** the
  first change of the day only added units to two numbers that were
  computed differently from Mainsail's. "Left" now comes from the file
  position within the G-code body and the filament used, as Mainsail's
  "Estimate" does (`job_times`; Moonraker's file metadata, asked once
  per file), and the line reads "12%  29m printed  3h 17m left".
  `test_dp200_job_times.py`; the suite passes on the dev DP200. On no
  printer yet.
- **Stick: one firmware set instead of three pairs:**
  `install/x1/build_fw_6270.sh` builds the IO core (all 6270 models),
  the FM core (1X, 2X) and the 7X/5X FM core from the fork pin, byte
  for byte the builds of 2026-11-30; the image builder takes only that
  set and the checker compares it with its `SOURCE`. The three pairs
  were one firmware at three ages (identical commands, pin names
  added). The pin build has not run on the 1X or 2X.
- **All-models run-from-USB stick, first image** (PROJECTS #13;
  `docs/usb_stick_all_models.md`): one image with four partitions
  (start files for five model folders, the armhf system for the 1X, 2X,
  7X and 5X, the armel system for the DP200 family, a data partition
  with one folder per printer). New: the 2X in the 6270 start script
  and in `x1_boot.sh`, a portable start for the DP200 family
  (`install/usb/unmistakable_klipper_portable.sh`; our DP200 scripts
  keep their run files in RAM under `DP200_RUN`), `pack_usb.py --model
  all`, the four-partition builder, an offline checker
  (`verify_stick_image.sh`), a firmware pair per board in
  `x1_stage4.sh`. Built from a fresh archive of the 1X's root and the
  v0.1.2 test payload; passes the checker. Not run on any printer.
- **Fuse rule on the 6270 machines checked (TODO 63, done):** our
  1X/2X scripts never change the CPU count; the 1X's cold start runs
  stock's `run.sh` only up to line 35, the fuse block starts at line
  50. Written into sindoh `docs/1x.md`.
- **Stick, checked on the live 1X and 2X (read only):** both have every
  tool the start script uses, and its byte reads and the table
  write-back give the right numbers there; the 2X's stock system has no
  `nc`, so the stop when the stick is pulled now falls back to `wget`
  for the connection to Klipper's stop port. Each printer's network
  settings are kept in its folder too (`etc_dp200`).
- **One system for all models is possible:** the DP200's armel root
  runs under the 1X's stock kernel (Python, Klipper's compiled helper,
  both environments, `upctool`, nginx; a `chroot` probe in a test
  folder on the idle 1X, removed afterward).
- **Stick start scripts tested on the PC** against stand-ins for the
  printer: `test_usb_start.sh` (6270, with the built image; the growth
  of partition 4 on a larger stick is done for real on a copy) and
  `test_portable_start.sh` (DP200 family). Both pass.
- **Screen app:** the print page writes durations with units ("29m",
  "2h 49m"; TODO 65 was a reading problem, not a wrong estimate). Test
  suite brought up to the app (load/unload temperatures, the cached
  Wi-Fi keyboard); it passes on the dev DP200, run from `/tmp`.
- **Time zone (TODO 47):** stock's zone is in `karas.db`; what is left
  is one line in the stage 6 installer.
- **Read on the printers:** the 1X and 2X run the same host code
  (`9b174ab` plus local changes) and different firmware (`c98875651`,
  `ad46d90cc`), not the fork pin; STATUS corrected.
- **Wi-Fi watchdog returns to the preferred network** (TODO 26b): it
  now scans before looking for a higher saved network, and makes no
  scan while the top one is current. Code and test only; not deployed.
- **RAM log folders pruned:** `rc.dp200`'s log watcher keeps both
  below 75 % (oldest file not written for 10 minutes first; then the
  largest is emptied). Tested on the dev DP200 with filler files.
- **No antenna on the Wi-Fi card** of the DP200, 1X and 2X (owner):
  written into `docs/wifi.md`.

## 2026-12-07

- **Logs in RAM on the mainline NAND root, with saved sets:** how
  stock does it was read first (DP200 3.2: syslog to
  `/var/log/messages` on the NAND, capped at 200 KB plus one old file;
  1X/2X: `/var/log` linked to `/tmp`; the app's output in RAM through
  `stdin2log`, written out only for an error log). `init.mainline` now
  mounts tmpfs on `/var/log` and `printer_data/logs` on a NAND root, as
  `dp200-start.sh` already did on the stock side; `rc.dp200` saves a
  packed set at every stop and on Klipper shutdown or error
  (`save-logs`, `logwatch-loop`). Dev DP200: installed, rebooted,
  saved by hand, by a restart and by an emergency stop while idle.
- **Dev DP200 NAND health read** (root on mtd6, UBIFS): UBI erase
  counters max 131, mean 18 over 2350 blocks (counters kept from the
  stock life of the chip); 5 bad blocks, the same 5 as at the first
  read in November; 75 blocks in reserve; no UBI, UBIFS or ECC error in
  the kernel log. Files written to the root in a day: about 1.3 MB
  (Moonraker and Klipper logs, Moonraker's database, our init and
  screen logs). The chip is a Macronix 512 MiB SLC part.

## 2026-12-06

- **DP200 Wi-Fi drops, driver side tested:** the steering request
  decoded (target: the access point's 5 GHz radio, channel 40; kick
  after the third). Three test builds of `mwifiex.ko` reloaded at run
  time (2.4 GHz only; no copy of the access point's Extended
  Capabilities; both), with and without `disable_btm=1`: the access
  point steers and kicks all the same. The 1X and 2X are on the same
  network name and radio and are left alone. Installed module
  unchanged; no kernel image built, nothing written to mtd0.
  `docs/wifi.md`, TODO 26.
- **The steering goes by the station's address:** on a temporary,
  never-seen address the DP200 got no steering request in 400 s, with
  the 2.4 GHz-only module (twice) and with the installed one (twice);
  back on its real address it is steered again. Real address restored
  after each run.
- **Corrections and follow-up, same evening:** Sindoh's driver on the
  1X and 2X is dual-band (`bandcfg` 31, 5 GHz networks in its scans at
  -72 to -83 dBm); the "2.4 GHz only" reading was wrong. A 30-minute
  run on a fresh address with the installed module: no steering
  request. The owner removed the DP200 from the UniFi client list: the
  steering of its real address went on.
- **DP200 Wi-Fi drops gone after an access point restart** (owner):
  real address, installed driver, no steering request, 0 of 1800 pings
  lost, no disconnect after the first 131 s of uptime. The DP200's
  address is now 10.10.0.22. It had moved to its second network during
  the restart and needed a reboot (TODO 26b).

## 2026-12-05

- **Wi-Fi check after the owner's network changes:** 1X and 2X at
  -35 and -18 dBm (the 2X was at -71), 72 Mb/s, 0 of 600 pings lost,
  no disconnect in 30 h, cameras at their full 15 fps. The dev DP200
  (our kernel), on the same access point and channel at -35 dBm, is
  still dropped about every 91 s (reason code 6, sometimes 34; 31 of
  600 pings lost). TODO 26 rewritten: no longer put down to the
  network alone.
  The 2X's earlier -71 dBm was the 5 GHz network (owner): it is on
  2.4 GHz now.
- **Cause of the DP200's 91 s Wi-Fi drops found:** the access point
  sends a BSS transition request every 30 s for a target the DP200
  cannot use and disconnects it after the third (docs/wifi.md, "The
  91 s drops"). Power save and the 0x23f command error are not the
  cause; `disable_btm=1` does not stop it. Not fixed yet (TODO 26).
- **1X and 2X web side restarted** on the `x1_web.sh` of 12-04. On the
  2X it needs `X1_ROOT=/tmp/k2x/root` (a start without it refused).
- **Documents trimmed:** `TODO.md` 944 -> about 320 lines (open items
  only), `PROJECTS.md` 513 -> 370 (sections 6, 13 and 14 cut to status,
  decisions and next), `STATUS.md` rewritten as one current page; the
  three as they stood are in `docs/history/*_archive_2026-12-05.md`.
  Status lines of the 1X and 2X plan pages brought up to date.
- **Removed from TODO as done** (the results are in the archive): the
  screen STOP hold (9, work printer 11-25); load and unload leaving the
  nozzle off (on all three printers 11-30); the 1X cold start and the
  install on its internal storage (57, 58; 11-27); 1X reboot, shutdown
  and POWER page (54, 55; 11-27); 1X X direction (Benchy 11-23); the 2X
  print macros calling the exhaust rule (68c; 12-02); the 2X Y factor
  read at start (64; 11-30); payload firmware behind the fork (28d;
  `ea217a89` carries the pin).
- **PC folders regrouped** (`D:\DP200\backup`, local only; nothing
  deleted): card images into `sd_card_backups\` (`spare_sd_20261021`,
  `prime_sd_20261120`, `2x_sd_20261128`), stick copies into
  `usb_stick_backups\usb_stick_<date>`, the ten blind-run folders into
  `intake_runs\`, the two datasheets into `datasheets\`. One naming
  rule for backups, `<what>_<YYYYMMDD>`, and a `README.md` index there.

## 2026-12-04

- **1X and 2X `x1_web.sh` brought to the repo's version** (they ran a
  copy from before `a4a25b2`..`ed31219`). Board checked first (1X_r1,
  TOC); on these two the change is the firmware version on the INFO page
  (the 2X's read empty) and the new `net` command. Backups
  `stage/x1_web.sh.before_update`; takes effect at the next start.
- **Exhaust fans stayed on after a print** (2X): the 10 s run-on timer
  fired while the end moves (bed down at 10 mm/s) were still running, so
  the print still counted as printing and the fans were left on. The
  timer now looks again every 5 s until the print has ended. Same fix
  in the 1X and 7X macros; installed on the 1X and the 2X.

- **Mainsail printer name from the model** (`printer_name.py`, run at
  each start by `x1_web.sh` and `rc.dp200`; only when no name was ever
  set). Installed and set on the 1X, 2X and dev DP200 ("Sindoh 3DWOX
  1X/2X/DP200"); the DP200 installer now keeps the model ID in
  `/etc/dp200/model` for the mainline kernel.

## 2026-12-03

- **2X profile: retract before a tool change** (`retract_length_toolchange
  = 10`): the first two-color print left a blob where each head left
  the part.

## 2026-12-02

- **Filament guide option** for the 1X, 2X and DP200 configs:
  `FILAMENT_GUIDE FITTED=1|0` (kept across restarts, off by default).
  With Sindoh's clip-on guide fitted the bay switch (DP200: the inlet
  lever) pauses a print when the filament runs out and LOAD checks for
  filament at the port; the 1X/2X UNLOAD follows the switch as stock,
  and without the guide pulls back a fixed length instead (before, the
  "until the bay switch releases" stretch ended at once without the
  guide). Batch-checked, not run on a printer.
- **2X print macros and PrusaSlicer profile**: PRINT_START for one or
  two heads, PRIME_LINE, PRINT_END, PAUSE/RESUME/CANCEL_PRINT, a
  pause-aware idle timeout (`x2_printer.cfg`); `install/slicer/
  2X_Klipper_PrusaSlicer.ini` (two extruders, T0 = right head).
  Batch-checked and loaded on the 2X, not printed with yet.
- **Fixes after the owner's first tries:** the 2X PrusaSlicer start G-code
  failed to parse (`[...]` placeholders inside `{if}`): now all `{...}`
  expressions, sliced with PrusaSlicer 2.9.7's command line for head 1,
  head 2 and both heads. The screen's question box cut long questions
  after 4 lines (the GUIDE one among them): it now shrinks the font until
  the whole question fits; the GUIDE question is reworded.
- **Screen app: GUIDE switch** on the Filament page (where the config has
  `FILAMENT_GUIDE`): on asks first, off is one tap. Installed on the 1X
  and the 2X.
- **2X print macros rebuilt on stock's 2X print flow** (the first version
  had copied the 7X's start): the first head cleaned at the start, pause
  with both heads over their bins, resume always cleans, end/cancel with
  stock's 15 mm retract, Y 0 and bed-down rule. Loaded on the 2X.
- **Filament guide option installed** on the 1X and the 2X (setting off).
  The 3DWOX 1 has it too: its config includes the DP200 macros, whose
  inlet lever (`xena46`) both 3DWOX 1 intake runs had found.
- **Next project set:** one run-from-USB stick for every model
  (PROJECTS #13), to start after the weekly usage reset on a Fable
  model. The 30X, the Myron boards and the F1 ECO are listed as blocked
  (no firmware).

## 2026-11-30

- **7X and 5X config draft** (`klipper/config/x7/`): printer file,
  thermistor tables generated from the 7X program, model files for
  the 7X and the 5X. Not run on a printer; both load in Klipper's
  batch mode and run a test file. Fork firmware for it (`fbe030ff9`,
  `5fcaf77e3`): `CONFIG_UPC_X7_ENGINES` (extruder on engine 4, feed
  on 3) with `config/x7_fm.config`, and ADC inputs `adc8`..`adc15`
  for the chamber. The probes' servo lines run as Klipper's software
  PWM.
- **Screen app: landscape layout for the 7X/5X** (1024x600): the pages
  scaled to the right, a status panel on the left; portrait panels
  unchanged. New `test_dp200_landscape.py`. From the stock 7X
  package: board `H_r1`, RGB565 panel, Goodix GT928 touch with stock's
  tslib calibration (`/app/pointercal_h`), all used by the app.
- **7X filament lengths and sensors** (runs b and a): stock's load and
  unload limits in the macros (unload: no bay stage, fixed 430 mm, at
  65 C); the optical sensors' I2C spec written down for a later
  firmware module.
- **7X macros part 2** from stock's routines (run c, local
  `intake_7x_c`): stations, cleaning, tool change prime, load and
  unload, print start/end, pause/resume/cancel, bin; tramming, exhaust
  groups and the door corrected; RIZE 7XC limits refuted (only its
  motor current, cartridges and nozzle checks differ).
- **3DWOX 1 taken in by two runs and scored against a real unit**
  (results page, "The 3DWOX 1"): board files for its two driver boards
  (Trinamic: currents forced to 99; Allegro: database), Z max 198.4, the
  FAN_EX fan. The board-select mapping in sindoh docs was reversed
  (sindoh 9374fa8).
- **Model variants** (owner 2026-12-01; [model_variants.md](../model_variants.md)):
  every ID and board with what picks its config. The 2X got
  `x2_machine_cfg.sh` (the Prime_r2 pin overlay by board name, the Y
  steps by stock's serial rule; tested read-only on the owner's 2X:
  80.402, as known). `x1_stage4.sh` runs the 2X and 7X machine
  scripts. The RIZE 7XC's and the 3DWOX 1's variant paths are being read.
- **7X run-from-USB stick (scripts):** the 1X stick starts on board
  `H_r1` too (folder `_update_rodin_h`, label `klipper7x`); look-only
  `x7_stage4.cfg` unless `KLIPPER_FULL.txt` is on the stick; stock's
  watchers frozen first; the power button left to stock. Image not
  built.
- **Fork pin moved to `5fcaf77e3`** (firmware only since `b3b8d837`):
  the dev DP200 runs its firmware and homed X, Y and Z, kernel log
  clean.
- **Model intake: the filament sequences inside the FM program run on
  the PC** (1X `636bfce`, 2X `31d0fd6`, DP200 `01011d9`): new readers
  `paramblk.py` (the parameter blocks and the shared memory map),
  `runfn.py` (the ramp tables the motion program computes),
  `sites.py` (every call of a function with its condition). The
  command probe got `--pre --mem --seq --after --countup --toggle
  --memreads` and reads its block's place from the program.
- **The readers read the 88PA6170 programs** (`e8dda1a`): the older
  models address data absolutely; `elfabs.py` tells the styles apart.
  DP200: memory map, filament commands, sensor, fan rules, ADC
  inputs, status map, motor currents, all agreeing with its config.
- **Fan rules of the 1X and 2X read from the motion program**
  (`369fa8b`, `31d0fd6`). Owner's decisions: the power supply fan rule
  stays ours; the exhaust follows stock unless the slicer sets it
  (`a8329e9`, on the 1X and the 2X).
- **Unload run-on after the bay switch:** stock's 240 mm, and 50 mm
  for FLEX, PVA, PVA+ (`952cb5a`; 1X and 2X macros, the screen passes
  the material). Material numbers from `getMaterialString`.
- **DP200 load and unload watch the filament encoder** (`7bb9247`;
  installed on the dev printer, not run with filament).
- **1X run-from-USB stick released as pre-release `1x-usb-test-1`**
  (`10ee8d6`): one image, two partitions, grows on first start.
- **Corrected on the way:** the 1X is wired as head 2 (enable mask
  0x200117); the DP200's "filament sensor" is the cartridge lever.

## 2026-11-29

- **Model intake procedure** (`docs/model_intake.md`) with two blind
  runs on the 1X, the command probe (`tools/x1_cmd_probe.py`) and the
  readers in `tools/intake/`; the 2X and the DP200's FM program
  through the probe. Results: `docs/model_intake_results.md`.
- **1X run-from-USB stick built and tested on the owner's 1X** (takeover,
  paper test, network, a pull during a print, storage growth).
- **Screen:** SYSTEM, INFO shows where the system runs; Z HEIGHT paper
  test works on the 1X.

## 2026-11-25

- **First print on the v0.1.2 test build** (work printer, `0be1aace`):
  finished successfully (owner).

- **STOP held during a CANCEL works on hardware** (work printer, owner,
  `0be1aace`): the case that failed on the dev printer on 11-24. A hold
  while idle works too.

- **"Cancelled" box flashing after a cancel** (work printer): the stock
  message window redraws itself until it is ended. The screen app now
  marks its first frame, and the installer and remover end the message
  then and request a full repaint (`6239434`; payload `9b781a1f`).

- **Work printer upgraded to the v0.1.2 test payload `0be1aace`** (build
  `0e557d4`) with the SD storage card in: the new release step stopped
  `dp200-powerkey.sh`, the only thing holding `/klipper` (its log is in
  `/klipper/var/log`), and the install finished; the card's G-code shows
  in Mainsail and on the screen.

- **Upgrade refused with a storage card in** (work printer, v0.1.2 test
  stick: "Storage card busy", nothing changed). The installer and remover
  now free the Klipper root themselves: stop what still uses it, unmount
  everything inside it from `/proc/mounts` (lazily if refused) and log
  each step to the stick. Tested in WSL; new `.she` files packed
  (`3c6f5cd`, which went out with the previous commit's message).
- **Installer's message left on the panel after a cancel** (work
  printer): the screen app redraws only what it changed itself. It now
  repaints the whole panel at every touch, every 5 s in its first minute
  and every 60 s after that (`0e557d4`). Test payload `0be1aace`; the
  repack tool no longer writes replaced files twice.

## 2026-11-24

- **Night (owner asleep, no printer motion):** content audit of the
  v0.1.2 test payload `e5a4dd83` (clean); release notes drafted on the PC
  (not published); sindoh-kernel `522c6c9` stops the hang watchdog on
  halt and power-off (compiled only); STATUS, touch screen and dev
  testing docs brought up to date; 1X scripts set their own PATH
  (`a626a73`); the 1X runs our stack again, started over SSH.
- **STOP failed during a cancel** (dev DP200, owner; stopped with the
  power button): the panel reports short lifts during a long hold, and
  the new bounce check dropped each resumed hold, so the 1 s never
  completed. Now a finger back on STOP within 0.3 s continues the same
  hold, and the emergency stop is sent from its own thread with retries.
  Simulated holds (steady, lifts every 0.25 s and 0.4 s) stop at 1 s; a
  tap or two short holds do not.
- **Dev DP200 tests (owner present)** on fork `b3b8d837`'s firmware and
  v0.1.2's configs: G28 with the 2 mm drop, `BED_FORWARD`, probe offset
  2.618 from the screen (a run with filament under the nozzle gave 0.85),
  `PROBE_ACCURACY` range 0.042 mm, and reboot through our `reboot` and
  through Moonraker's API; `init` naming fixed Moonraker's "container"
  refusal. Screen paper test: ± pairs with 1.0, the height shown at once,
  touch bounces ignored (they ran buttons twice).
- **Screen stuck on "waiting for Klipper"** (dev DP200, owner): Klipper
  was ready, but the time sync set the clock back 95 min after the
  screen started and its poll timer ran on the wall clock. Now on the
  monotonic clock; a backward jump also resets the other timers.
- **Dev DP200 back on the bench** (11-24 evening): SSH set up (Debian
  13's dropbear-bin and its two libraries copied in: the NAND root has
  no apt), `rc.dp200 restart` over SSH keeps the session. Firmware from
  fork `b3b8d837` built in WSL (fm `76a5dc0b`, io `86e3328e`) runs:
  Klipper ready, temperatures and end stops read. v0.1.2's configs,
  macros and the reboot helper installed (backups in `/root/pre_v012`).
  The SD card's "invalid bus width" flood was a card not fully seated.
- **v0.1.2 test payload `cfc1205f`** (build `19f2541`) on the USB stick
  with its installer and remover; v0.1.1 (`32ec81c0`) kept on the PC in
  `kernel/out/release/v0.1.1`. Repacked on the PC from v0.1.1
  (`tools/payload_repack.py`): v0.1.0's firmware, new host files (fork
  `b3b8d837`, screen app, configs and model files, start scripts, the
  remote reboot helper and sudo rule). Not installed yet.
- **DP200 motor currents on the stock counts**: the installer's
  `dp200_machine.cfg` and the `dp200_printer.cfg` defaults now use the
  1X rule (ceil(high·255/200)+0.25)/255 (checked for every offset
  -99..99 on the PC). Before, some values landed one count low (0.425
  gave 84, not 85). INSTALL.md: the probe offset steps for the new
  `LV_PROBE_CALIBRATE_SAVE` (no number to type).
- **DP201 is not a DP200** (owner): PLA only, no heated bed. Taken out
  of the supported list (README, INSTALL); the installer refuses a
  model ID containing "201". The DP102 is identical to the DP200.
  Then from Sindoh's own model table (RODIN_200730_2 motion program,
  sindoh `docs/dp200_family_models.md`): the installer accepts only the
  DP200-family ("Rodin P") IDs and refuses DP201-family and unknown IDs.
- **DP201 config** (untested): the heated bed moved from `dp200_printer.cfg`
  to the model files `dp200_model_dp200.cfg` / `dp200_model_dp201.cfg`;
  the installer copies the right one to `dp200_model.cfg` by the model ID
  (DP201 accepted again, unknown IDs still refused) and gives a new DP201
  `printer_dp201.cfg`. The screen app hides the bed when Klipper has none;
  the text check has a `--nobed` run (0 problems).
- Model IDs of every firmware line read from the motion programs (sindoh
  `docs/model_ids.md`): a 3DWOX 5X on the 7X line, OEM 2X IDs, and the
  3DWOX 1's Trinamic board check (all offsets 99), noted in TODO.
- [3dwox1_install_plan.md](../3dwox1_install_plan.md): what installing on
  the 3DWOX 1 line takes (plan only). The DP203 read from the stock
  program: DP201 head and Z, DP200 bed and leveling.
- DP203 model file `dp200_model_dp203.cfg` (Z 188, the DP200's bed;
  untested), installer `FAMILY=dp203`. The stock TMC2224 set-up read from
  the 3DWOX 1, 1X, 2X and 7X programs (sindoh `docs/tmc2224_setup.md`);
  the 3DWOX 1 plan has the registers and the room on its NAND root.
- Screen INFO: a "G-code" row (free space and where: stick or SD card)
  when G-code storage is on a stick or card; "Storage" says internal.
  The work printer's v0.1.1 test (11-24) showed only the internal flash there.
- 1X speed test at 2500 mm/s2 (TODO 53): X and Y, 5 trips each at
  197 mm/s, both within 0.5 mm at their home sensors (bed empty, owner).
- **1X speaker**: `sindoh_sound` in the fork (`bb71f595`: PLAY_TONE,
  PLAY_TUNE, PLAY_SOUND) and `x1_web.sh`'s `soundd` (stock mplayer, the
  amplifier on GPIO 180 only while playing). Ran on the 1X.
- **Time zone**: SYSTEM -> TIME ZONE on the touch screen (region, city),
  kept in `/etc/dp200/timezone`; the 1X and DP200 start scripts use it,
  else stock's zone. Text check 0 problems on three models.
- 1X: Moonraker's reboot request rebooted it again; BED FORWARD works
  (owner). v0.1.1 is not released on its own: it goes into v0.1.2.
- Fork: upstream Klipper v0.14.0 merged into `sindoh-dp200` (`e6beabb6`,
  tag `v0.14.0-sindoh-1`; upstream since 11-11 was docs and one removed
  include in `i2c_software.c`), pinned in `klipper/FORK`. Builds now
  report `v0.14.0-sindoh-1-...`. `common/upc_hw.h` synced with the
  fork's copy (its 11-21 1X offsets; the fork check had drifted).
- **v0.1.1 storage on the work printer** (build `75734d4`, 11-24, owner):
  USB stick and SD card each work (upload, print, delete, emergency stop,
  firmware restart); with both in the card is used; with neither the
  internal flash and its files come back. Not yet: the remover with storage in.
- DP200 homing: the bed goes down 2 mm before X or Y homes
  (`_SINDOH_Z_CLEARANCE`, TODO 16; untested). TODO: the 1X items are
  numbered 51-60.
- **Dev DP200 SSH** (not run yet): `rc.dp200` starts dropbear on port
  2222, key login only, only when `/root/.ssh/authorized_keys` exists;
  `dropbear-bin` in both root builds; `tools/dev_ssh_setup.sh`; the
  payload builder refuses any SSH key, `runtime.exclude` drops them.
- GitHub release v0.1.0's notes corrected: the DP201 is not supported
  there (no heated bed; that installer checks the firmware, not the
  model). The next release's notes must list the model handling.
- Installer: Sindoh's sample prints (`/examples*`) go to the stick with
  the Sindoh app (`EXAMPLES.tar`) and are removed from the NAND; undo and
  the remover put them back (owner's OK; tested on the PC, not on a
  printer). Survey stick v1.2 released (folder sizes).
- **1X power button, one hold** (owner: no second press): the pulse shows
  "Powering off in 3 s" with CANCEL, then powers off; a running print or
  move gets the emergency stop at once, as the button is the e-stop on
  stock. On the printer; text check 0 problems on both models.
- **1X motor currents on the stock counts:** read back with `devmem`,
  0.7525 gave E 149 (Klipper cuts the 8-bit count at start-up). New rule
  `(ceil(high * 255 / 200) + 0.25) / 255` in `x1_printer.cfg` and
  `x1_machine_cfg.sh`; read back 100, 140, 140, 150, 109 = stock.
- 1X boot hook written, not installed: `install/x1/S99klipper` (the one
  file for `/etc/init.d`) and `install/x1/x1_boot.sh` (waits for stock's
  motion program, then starts ours; skips on `BOOT_STOCK`, an
  unfinished Sindoh update, a Sindoh update stick or a missing root).
  Dry runs on the printer. `x1_stage4.sh` and `x1_web.sh` take the root
  from `X1_ROOT` (default the SD card, so nothing changes today); the
  power-off path unmounts the root only when it is a mount of its own.

- **1X install plan** ([1x_install_plan.md](../1x_install_plan.md)), from
  the owner's 1X boot scripts (copied, read only): the boot chain
  (`/etc/profile` -> `/run.sh` -> `UIManager`), what asks for a recovery
  boot (root read-only 10 s, unreadable system files, fsck), that
  Sindoh's updates borrow `/userdata` as scratch space, and that stock
  homes nothing at boot. Plan: our root in `/userdata/klipper/`, a new
  `/etc/init.d/S99klipper` that takes over after stock has started
  (stock keeps running if ours is missing), escape flags, a stick
  installer as on the DP200; the cold start later.
- `x1_web.sh`: the power-off path freezes Sindoh's
  `recovery_watchdog.sh` before remounting the root read-only (it
  would ask for a recovery boot after 10 s if the power stayed on).
- `install/x1/x1_machine_cfg.sh`: the 1X's motor currents from the
  stock database, for the installer.

## 2026-11-23

- **1X power button, second design** (owner tested the first: the
  countdown stopped at 1 and nothing happened; the page's text ran off
  the screen). The power circuit's signal is a single ~3 s pulse, not
  "held": so the first hold opens the POWER page and a second hold on
  that page shuts down (during a print it asks). The helper shuts down
  on a hold when the screen app is not running. The POWER page's text
  is wrapped. New `install/display/check_text_fit.py`: renders every
  page and lists text past the panel's edges; it found three more
  lines (a filament error hint, two on the DP200's POWER page), now
  shortened; 0 left on either model. On the printer; no hold tried.

- **1X: first complete print in the corrected X frame and first sliced
  print:** 3DBenchy, sliced by the owner in PrusaSlicer with
  `1X_Klipper_PrusaSlicer.ini` (first version, with skirt), started
  from Mainsail. Completed: 96 min printing, 4.19 m of filament. Z zero
  was still the old paper test (first layer tight at the center).
- Then on the 1X (printer idle): the power button handling, the
  step-listing print start page and `PRIME_LINE`. Klipper lists the new
  macros and `PRINT_START`'s steps; Sindoh's `powerkeyd` is frozen
  while our programs run. No button press and no print with them yet.

- **DP200 `PRINT_START` lists its steps too** (owner: the DP200 should
  follow the macro as well): `steps` / `step`, an `M117` line per step,
  and the nozzle now heats over the bin before `CLEAN_NOZZLE` (which
  then only purges and wipes), so "Heating the nozzle" and "Purging
  and wiping" are separate steps. The app's built-in list stays as the
  fallback for an older macro file.
- **1X `PRIME_LINE`** (owner): 120 mm along the front edge of the bed
  (X 54 to 174, `prime_y` 1.0 behind Y 0) and 40 mm back beside it, as
  on the DP200. The PrusaSlicer bundle calls it and has no skirt any
  more; the test prints use it.
  Both compiled and linted only; nothing has run on a printer.

- **1X power button handling written** (owner: held 3 s opens the POWER
  page, 3 s more shuts down): the screen app reads GPIO 116, opens the
  page, counts down and asks the power helper to power off, except
  during a print; `x1_web.sh` freezes Sindoh's `powerkeyd` while we
  run, with an 8 s fallback in the helper. **"Starting print" page:**
  a model's `PRINT_START` can list its steps (`steps`, `step`); the 1X
  now does (bed question, homing, bed, nozzle, purge and wipe), and
  heats the nozzle over the bin. Compiled and linted; not on the
  printer yet (a Benchy was printing).
- 1X PrusaSlicer bundle `install/slicer/1X_Klipper_PrusaSlicer.ini`;
  the owner's first sliced print (3DBenchy) started from Mainsail.

- 1X power button measured (owner pressing, the line logged): a tap
  and a 1 s press are invisible to Linux; on a long hold GPIO 116 goes
  low after about 3 s and stays low until release. Design notes in
  TODO 44; facts in sindoh `docs/1x.md`.

- **1X: reboot from Moonraker works** (`POST /machine/reboot`, what
  Mainsail's power menu sends; owner present, bed clear). Console
  log: the helper went through web page, Moonraker, Klipper, heater
  check, saving files, then `reboot`; stock came up with "Boot reason
  0". Klipper started again from the card with the corrected X
  config. After that warm reboot stock had no Ethernet address ("No
  lease, failing"; WiFi worked): `x1_web.sh start` now asks again when
  a cable is in and there is no address. Power off from the same path
  and the screen's POWER buttons are not tried yet.

- **1X: X was backwards; fixed.** The big L printed as a mirror image
  (owner: corner at the front right, thin arm along the front). Cause,
  found in the stock program: the 1X's head is the "X2" carriage, whose
  range is -38.2 to 232.5 with home on the left at the low end
  (`StepperAbsoluteMoveX2`, `StepperHomeX2FindHome`); the range the
  program prints at start-up, -3.1 to 262.7, which the config was
  built on since 11-21, belongs to the 2X's other carriage. So stock X
  is 0 at the bed's left edge and grows to the right, and nothing in
  Sindoh's chain ever needed a mirror. Config converted (new X =
  224.5 - old): direction pin inverted, homing toward negative, sensor
  edge -17.85, limits -38.2 and 232.5, all macro positions, the scrub
  path, test prints centered at X 114, the speed test. On the printer
  with the owner: direction check, homing X and Y, park, wipe, bed
  center, and a full `BED_LEVEL` with scrub (front corners -0.05 and
  +0.06 mm against the back), then the L again: its outline lay the
  right way round, corner at the front left (owner; cancelled after
  2 min, the question was answered). Stock facts: sindoh
  `docs/1x_stock_routines.md`, "The stock X frame".
- Screen: BED FORWARD without a caption; a caption can no longer leave
  its button (smaller type, then cut); the print start page shows the
  model's own step message when it gives one, not the DP200's list
  (the 1X showed a mesh step it does not have).

- 1X restarted under Klipper (console back on PC_DEBUG1) with the day's
  files: the MOVE page with BED FORWARD, the remote reboot commands
  (stand-in sudo on the card; the request folder is writable for
  Moonraker's user). Nothing pressed yet.
- Dev printer found on WiFi at 10.10.0.21 (kernel 6.18.59): its
  Moonraker reports a container ("lxc"), which blocks Mainsail's
  reboot there; `init.mainline` now names process 1 `init` (not
  deployed).

- **1X: PC_DEBUG2 identified** (owner restarted the printer with the
  cable on it; listen only): it is the debug port of the SoC's
  low-power processor (Cortex-R4 firmware inside `uboot_r4.bin`). One
  version line 6 s after power-on, nothing else, also not on a button
  press. It takes dangerous commands: never type on it. Of no use to
  the port. The power button has to be held about 3 s (owner). Facts:
  sindoh `docs/1x.md` (4f5b123).

- **Work printer: the v0.1.1 test payload installed from the stick**
  (owner). His notes from using it led to:
  - **BED FORWARD** on the screen's MOVE page (macro `BED_FORWARD` in
    both models' macro files: only Y moves, Y is homed first if needed,
    never Z). The MOVE page now has five rows; MOTORS OFF is last.
  - **`LV_PROBE_CALIBRATE_SAVE` needs no typed number:** run when the
    paper drags, it accepts the paper test itself and reads the
    height; after an `ACCEPT` it takes the nozzle's height (only right
    after `LV_PROBE_CALIBRATE`, and only a plausible paper-test
    height). `Z=` still overrides; the screen's PROBE OFFSET wizard,
    which already did this, is unchanged.
  - **Z on a fresh install** (owner, work printer): the paper test
    needed Z below -2, and after it `G28 Z` failed because the bed sat
    in the Z switch and the back-off did not free it. Now: Z
    `position_min` -5; Z homing lowers the bed 10 mm first when the
    switch is already pressed (as X and Y do); `homing_retract_dist`
    stays 2 (owner: it only has to undo the fast approach, and the
    macro now handles a bed that starts inside the switch; still to
    check on a DP200); the probe save macro accepts heights below
    Z 0.
  Templates compile and each case was run against stand-in printer
  states on the PC; nothing has run on a printer.

- Research repository (sindoh cd691c5 and after): `1x.md` no longer
  says nothing was tested with Klipper; it marks what the port
  confirmed (UPC cores, motor current rule, driver UART, thermistor
  tables) and its closing section is "What the Klipper port found".
  `other_models.md`: the 1X has one board name, `1X_r1`, and the
  owner's firmware is newer than the Drive's newest.

- **1X: PC Debug 2 listened to** (owner moved the console cable there):
  no byte at 115200 in 52 s, through a lamp switch, a beep and a
  firmware restart, and none at 9600 to 921600. Linux uses only the
  console port and the motor driver port; the SoC's other two UARTs are
  disabled in Sindoh's device tree. A boot and a button press are still
  to be heard (TODO, "Owner at a printer"). Nothing was sent.
- **Reboot and power off from Mainsail, for every model** (owner): the
  stand-in commands `dp200-power-request` (as `reboot`, `poweroff`,
  `halt`), a sudo rule, and a sudo stand-in for roots without sudo;
  wired into `x1_web.sh` and the DP200 root builds. Tried on the PC
  only; not on a printer (TODO 48). `x1_web.sh powerd` no longer
  drops a request it reads while the file is still empty.

- **Housekeeping (owner's request, night of 11-22).** `TODO.md`: the 1X
  items rewritten as open items only, with a 1X list under "Owner at a
  printer"; item 44 is now the screen app's open points. `STATUS.md`:
  a 1X section, the stale lines removed. `1x_port_plan.md`: status
  line, a current "Stage 6 as it stands", open questions pruned.
  `1x_slicer_profiles.md` rewritten as one reference page (it was the
  day's running notes). `PROJECTS.md` 6 and the top README name the 1X
  port. `tools/README.md` lists the 1X tools. Stock facts moved to
  their home in the sindoh repository (how stock reads a print file,
  the power key program). The POWER page and the docs no longer say
  the 1X's power button acts at once: its signal comes from the power
  circuit and the owner has to hold it (time not measured). No link in
  a live document is broken (the two archived lists keep old paths).
  The eight 1X bring-up test configs moved from `klipper/config/x1/`
  to `klipper/config/x1/bringup/` (with an index), so the folder holds
  the three files a printer uses.

## 2026-11-22

- 1X `max_accel: 2500` (owner: the value Sindoh's own slicer profiles
  use). On the printer; the speed test at 2500 waits for the owner.

- Sindoh's own slicer profiles (3DWOX Desktop, 23 models) and a cube
  sliced for the 1X read: speeds per profile (Fast 60 mm/s, Normal 40),
  machine values, and the cube's engraved Z is not mirrored in the
  file. Added to [1x_slicer_profiles.md](../1x_slicer_profiles.md).

- **1X screen: NETWORK, POWER and UPDATE work, INFO filled in, lamp
  timeout fixed** (owner: the three buttons were grayed out, the lamp
  did not time out with the screen, INFO was mostly empty).
  - **Lamp:** `SCREEN_TIMEOUT` ran once when the screen went dark; a
    Klipper restart after that (a config deploy) switched the lamp back
    on and nothing switched it off again. The app now runs
    `SCREEN_TIMEOUT` again after a restart (told by Klipper's print
    clock starting over: the restart is shorter than one idle poll) and
    `SCREEN_WAKE` once when the app itself starts. Tried on the 1X: lamp
    off again 8 s after a firmware restart. Both models.
  - **NETWORK:** the page shows both ports; WiFi set-up and IP settings
    stay off while Sindoh's system owns the network.
  - **UPDATE:** Moonraker's updater for Mainsail in
    `x1_moonraker.conf`; `x1_web.sh` pins Klipper and Moonraker to the
    commits on the card. Reads v2.19.0, up to date.
  - **INFO:** `x1_web.sh` writes `stock_info` (kernel, Sindoh firmware,
    model ID, serial); it was missing because only the DP200's start
    script wrote it. New row "Board".
  - **POWER:** helper `x1_web.sh powerd` on the stock side does SHUT
    DOWN and REBOOT: stops our programs, holds the cores, checks the
    heater outputs, unmounts the card, then `reboot`, or for power off
    the steps of Sindoh's `/app/powerkeyd` (read by disassembly: sync,
    remount read-only, 1 s, GPIO 158 to 1). Dry run on the printer
    (everything but the last step) went through and the stack came back
    with the normal start. **The reboot and the power off themselves
    have not been tried.** Found on the way: Sindoh's power key program
    keeps running under Klipper and powers the printer off from the
    front button, also during a print (the program reacts within
    20 ms of its input; the owner has to hold the button, so the hold
    time is in the power circuit before that input).

- **1X: how stock treats X in a print file** (owner's question before
  any X mirror change). Disassembled the stock G0/G1 handler and read
  Sindoh's own line test file from the printer: X is passed straight
  through in the frame we use (0 to 228 on the bed, 262.7 = home at the
  left wall, -38.2 = the 2X's other park position), bed center X 114,
  and neither the firmware nor Sindoh's Cura or Simplify3D files mirror
  (the earlier reading of Simplify3D's flip setting was wrong). Whether
  prints come out mirrored is left to an asymmetric print. Write-up:
  [1x_slicer_profiles.md](../1x_slicer_profiles.md).

- 1X speed test at the new acceleration (owner's go, bed empty):
  `tools/x1_speed_test.py 197 2000 5`, X and Y both kept their position
  within 0.5 mm at the home sensors.

- **1X: Sindoh's Cura values taken over** (owner): test prints with
  retract 6 mm (at our 35 mm/s), 40 mm/s printing and 130 mm/s travel
  (`gen_test_prints.py --model x1`; the DP200 files are unchanged), and
  `max_accel: 2000` in `x1_printer.cfg`. The first layer stays
  0.25 mm high and 0.45 wide at 20 mm/s. On the printer and the card;
  nothing printed or moved with the new values yet.

- **1X: Sindoh's slicer profiles read and compared** with our test
  print settings: [1x_slicer_profiles.md](../1x_slicer_profiles.md).
  Close on layer height, speeds, walls, skirt and bed temperature;
  Sindoh retracts 6 mm (ours 5), prints PLA at 200 C with the fan at
  50%, and uses a raft by default in Cura. Their machine limits match
  what we found in the stock program. Their Cura definition has no X
  mirror, so G-code sliced the normal way would print mirrored on our
  left-growing X: open decision in TODO 41. No settings changed.

- **1X: first print under Klipper.** `x1_box_20mm.gcode` (20 x 20 x
  10 mm open box, PLA, bed 60 C, nozzle 210 C), started from Moonraker
  and released by the owner's YES to the bed question. `PRINT_START`
  and `PRINT_END` ran for the first time, start to finish: 15 min in
  all, 6.4 min printing, 350 mm of filament. Owner: came out fine;
  measured 19.9 x 20.0 x 9.8 mm. The first layer was a bit close to the
  bed (owner: the bed center is bowed up, and the short height comes
  from the squashed first layers). Z zero is from one paper test;
  follow-ups in TODO 41.

- `tools/gen_test_prints.py --model x1`: the three test prints for the
  1X (bed centre 110, 100; no prime line, two skirt loops instead; 5 mm
  retract for the long tube). The DP200 files are unchanged apart from
  their names being built from the model. Sindoh's own slicer profiles
  are on the owner's PC (`D:\DP200\CURA`, `D:\DP200\Simpified3D`), to
  compare later.

- 1X speed test at stock's top speed (owner's go, bed empty):
  `tools/x1_speed_test.py 197 1500 5`. X five 210 mm trips, Y five
  170 mm trips at 197 mm/s and 1500 mm/s2; afterwards both axes switched
  their home sensors within 0.5 mm of where homing had put them.

- **1X: stock's speed and temperature limits, and the print routines.**
  From the ramp tables compiled into the stock program: X/Y up to
  197.7 mm/s in 8 mm (0.13 s, about 1460 mm/s2 on average), Z up to
  12.0 mm/s (about 110 mm/s2), extruder 20 to 86.7 mm/s (about
  1100 mm/s2); database jerk XY 20, Z 0.1, E 5 mm/s. Config:
  `max_velocity` 197, `max_accel` 1500, Z 12 and 100, extruder-only 86
  and 1100. NOT TESTED above 100 mm/s under Klipper (a sensor-checked
  speed test is written, `1x_files/serial/speedtest.py`, not run).
  Temperatures: the stock tables go to 250 C at the nozzle (260 in jog
  mode; the microcode cuts out at 270): nozzle `max_temp` 265 stays. No
  bed limit exists in the database or program text (stock preheats to
  50 C, print temperatures come from the slicer, the sensor table ends
  at 125 C): bed `max_temp` 100, marked CHECK.
  New: `PRINT_START` (bed question, heat, home, purge and wipe at the
  bin, no mesh), `PRINT_END`, `PAUSE`, `RESUME`, `CANCEL_PRINT`, the
  idle timeout that keeps a paused print, `[exclude_object]`,
  `[gcode_arcs]`: the DP200's, with the 1X's dump station. They load
  and pass the lint; NOT RUN.

- 1X bed level page run by touch (owner): the whole routine from MOVE,
  BED LEVEL, to the result page. Result of that run: front left 0.06 mm
  below the back, front right 0.02 mm above ("level"). The screen app
  was restarted afterwards and shows local time.

- 1X clock: the card's Debian had no time zone, so the screen showed
  UTC. `x1_web.sh` now copies the stock system's zone file (the stock
  firmware links `/etc/localtime` at every boot to the zone chosen on
  its screen, one of 144 in its database) into the Debian root at
  start. Takes effect when the screen app next starts.

- **Screen app: bed level page for the 1X** (MOVE, BED LEVEL; no longer
  greyed out). Start: MEASURE with or without the scrub, after the
  bed-empty question. Running: the macro's step line and the nozzle
  temperature. Result: the bed from above with the two front points'
  differences, the advice in clicks and direction per wheel, MEASURE
  again. The app takes the result and the click size from the macro
  `_LEVEL`, nothing model-specific is coded. Checked as rendered
  pictures on the printer; not yet run by touch. A page can now be
  served by either of two commands (`BED_MESH_CALIBRATE|BED_LEVEL`).

- 1X leveling closed the loop: the owner turned the front left wheel
  one click counter-clockwise as advised, and a second `BED_LEVEL
  SCRUB=0` read front left -0.04 and front right +0.07 mm against the
  back ("level"). The click moved that corner 0.16 mm (0.19 expected).

- **1X: the whole `BED_LEVEL` ran** (owner at the printer): homing,
  150 C, wipe, the scrub at 1.3 mm past the surface, nine touches, bed
  forward, report. Back -1.293, front left -1.173 (0.12 mm higher: one
  click counter-clockwise), front right -1.208 (0.09 mm higher: within
  half a click). The same picture as without the scrub (0.12 and 0.06).

- 1X scrub (owner): the sheet covers the places where stock scrubs, so
  stock really presses the sheet about 1.7 mm past the nozzle tip, on
  the bed's springs. `NOZZLE_SCRUB` uses `scrub_depth` 1.3 mm past the
  print surface instead, a little less by the owner's choice.

- **1X Z zero by paper test** (owner, JOG page, bed center, 150 C): the
  paper dragged at Z 1.1 with `position_endstop` 3.1, so the endstop is
  2.100 (paper taken as 0.1 mm). By that the notch touches lie about
  1.2 mm below the print surface (the sheet's thickness), and stock's
  scrub height about 1.7 mm below it. Z minimum -2.0.

- **Correction (owner): Z zero must not come from the leveling touches.**
  The notches are cut-outs in the sheet; the nozzle touches the metal
  plate below the print surface there. `position_endstop` 3.340 (Z 0 at
  the touch, entry below) was on the printer for a few minutes with
  nothing moved under it, and is back at the uncalibrated 3.1. Z zero
  needs a paper test on the sheet. `BED_LEVEL` no longer suggests an
  endstop value, and the scrub height is now given from the Z sensor's
  trip point (stock: 3.83 mm above it), not from Z 0.

- **1X: first nozzle touches under Klipper** (owner at the printer, bed
  empty, 150 C, wipe, no scrub). `BED_LEVEL SCRUB=0`: back -0.240,
  front left -0.123, front right -0.177 mm; the three touches at a
  point agree to 0.003 mm. Stock's own second round an hour earlier had
  the front left 0.07 and the front right 0.03 mm above the back; ours
  0.12 and 0.06. `position_endstop` 3.340 puts Z 0 at the back touch
  (was the stock 3.1). The report now gives wheel clicks: one click
  (45 degrees) is 0.19 mm at the notch and clockwise seen from above
  raises the corner (owner, and the stock recording).

- **1X bed leveling built from the stock recording** (config and
  macros; no touch has run yet). `[probe]` on the nozzle contact input
  (`!gpio81`, enable `gpio153` switched by the probe's activate and
  deactivate lines): checked without motion, it reads "triggered" with
  the sensor off and "open" with it on, so a missing enable refuses to
  probe. `BED_LEVEL`: 150 C, wipe, `NOZZLE_SCRUB` (a shortened copy of
  stock's scrub; `SCRUB=0` skips it), three touches at each of the
  three notches at 1.2 mm/s, a report in millimeters against the back
  point and the `position_endstop` that would put Z 0 at the touch.
  Limits widened for it: X down to -8, Y to 200.5, Z down to -1.5.
  Not stock: no wheel-click advice yet (pitch unknown), no re-homing
  between points.

- **1X: which current reference drives which motor.** With one output
  at 0 a short hard move (7 mm at 8000 mm/s2 for the head, 6 mm at
  3000 for the bed) leaves that motor on its home sensor; every other
  output, and no output, lets it come off. X is PWM block 29, Y is 30;
  Z is 31 by elimination, E 32 and C 21 by value. The config's outputs
  are named `motor_current_x/y/z/e/c` now (13 and 23 stay as spares).
  A plain move does not show it: a motor with its reference at 0 still
  turns without load. The installer can now write a 1X's currents from
  its database as it does for the DP200 (not done yet).

- **1X heaters at stock's full power, PID tuned** (owner at the
  printer). The database allows 1000 of 1000 for nozzle and bed, so
  `max_power` is 1.0 for both (was 0.6, which barely held 220 C);
  nozzle `max_temp` 265 (stock loads ABS at 250 and cuts out at 270).
  `PID_CALIBRATE`: nozzle at 210 C Kp 17.415 Ki 1.470 Kd 51.593, bed at
  60 C Kp 57.420 Ki 4.557 Kd 180.874, saved on the printer and written
  into `x1/printer.cfg` as the first unit's values. Check: cold to
  230 C in about 75 s, then 230 +2/-0.3 C at half power with the part
  fan at 50 %. The bed's `max_temp` is still the cautious 75.

- **1X: first Z homing under the real config** (owner at the printer,
  bed empty): a 10 mm move down first (sensor stayed open), `BED_CLEAR`,
  `G28 Z` at 7.4 mm/s with the 3 mm back-off and 2 mm/s second approach,
  then `G28` for all three axes. `EMPTY_BIN` ran: bed to Z 90, head to
  X 132.4.

- **1X stock homing from mid-travel and the stock bed leveling, recorded
  move by move** (sindoh repo: docs/1x_stock_routines.md and
  `1x_recordings/`). Y seeks at about 100 mm/s like X, and runs on
  3.6 mm after its sensor; under Klipper's dead stop 100 was too harsh
  for the bed (owner), so the 1X config homes Y at 75 (run once, owner
  watching; X stays at 100). Leveling: a wipe, an 85 s scrub of the
  nozzle on the bed, then three touches at each of (111.5, 200.2),
  (228.5, 0.2) and (-7.5, 0.2), the bed rising at 1.2 mm/s until GPIO
  81 goes low, about 3.3 to 3.5 mm above where Z homing stops. Not yet
  built into our config.

- **Homing speeds (owner).** DP200: X and Y seek at 100 mm/s instead of
  stock's 208 (Klipper stops dead at the switch where stock ramps down);
  Z back-off 2 mm instead of 5 (CHECK on a DP200). 3DWOX 1: keeps its
  50 mm/s and gets its slow second Z approach (0.5 mm/s, 2 mm) in the
  model file. 1X: stock's own speeds, read from the move-by-move
  recording: X seeks at about 102 mm/s (ramps about 223 mm/s2) and
  searches the edge at 10.2 mm/s; the bed moves at 7.42 mm/s and stock
  takes the first Z trip with no second approach. Config: X and Y
  100 / 10, Z 7.4 with our own second approach at 2 mm/s, `max_z_velocity`
  7.5. The 1X's long Y moves were not in the recording (Y as X). None
  of these values has run yet. The ramp-down idea is shelved until our
  board support is upstream (TODO 46).

- 3DWOX 1 config re-laid into our file layout (owner): the one file
  became `3dwox1_printer.cfg` (the model: includes `dp200_printer.cfg`,
  then acceleration, Z speeds, homing speeds) and `printer.cfg` (the
  printer: Z endstop height, probe offsets, PID). The four motor
  current values were dropped: the installer writes them per machine
  from the stock database (`dp200_machine.cfg`; his unit's +99 gives
  the same 0.995), and a fixed value in printer.cfg would override that
  on every other 3DWOX 1. No other value changed.

- **3DWOX 1 config folder** (owner): `klipper/config/3dwox1/printer.cfg`,
  Fredrik Gustafsson's per-model file from his klipper-sindoh repository
  (commit a04b2bfa), unchanged under a provenance header. It includes
  the DP200's two files and overrides motor current (0.995 from that
  unit's database), acceleration, Z speeds, his offsets and nozzle PID.
  Compared the same day: his macro file is our 11-12 version unchanged;
  his copy of the hardware file differs in a few settings (listed in
  the header), not taken over. Not tried by us: we have no 3DWOX 1.

- **The macro side of the screen is written down** (docs/touchscreen.md,
  "What a model's macros provide"): the commands a model must define and
  the `M117` step rule, for the next models. The screen now passes the
  filament temperature as `TEMP=` on every model (it sent `MATERIAL=` for
  PLA and ABS on the DP200; the result is the same there, 230 / 250 C
  with the feed starting 20 C below). The DP200's heating line names
  its temperature.

- The DP200's LOAD and UNLOAD announce their steps with `M117` too
  (homing, moving to the bin, heating, feeding, purging, wiping), so the
  screen's running page shows the real step there as well. The 3DWOX 1
  port (the klipper-sindoh repository, see the sindoh repo's 3dwox1.md)
  includes this same `dp200_macros.cfg`, so it gets them when that copy
  is updated. Lint passes; not run on a DP200.

- **Load and unload say what they are doing (owner):** the 1X macros
  announce each step with `M117` ("Feeding on while the nozzle heats",
  "Waiting for the nozzle to reach 220 C", "Purging into the bin", ...),
  and the screen's running page shows that line with the nozzle
  temperature. The DP200's macros do not do this yet: there the page
  still guesses the step from homing and temperature. Not yet watched
  on the panel (the routines so far were started over the network,
  which does not open that page).

- 1X: the rewritten load ran end to end (owner at the printer): feed,
  purge, retract and the stock wipe, head back at the bin's center
  (247.8), fan off, purge count 1 of 15. About 3.5 minutes, nearly all
  of it heating from cold at the 60 % power cap with the part fan on.

- 1X: the rewritten unload ran (50 mm slow, 842 mm to the extruder
  sensor, 509 mm to the bay switch; fan on and off; no runout pause).
  Bin reminder on the 1X back to 15 purges (owner; may go higher).

- **1X load, unload, wipe and bin routines rewritten from a stock
  recording** (`host/movewatch.c`, new: one line per motor move; the
  sequences are in the sindoh repo's 1x_stock_routines.md). Our X frame
  equals stock's (home 20.35 mm past the sensor's edge). Copied: purge
  position 247.8 reached from the left via 252.8, part fan at 50 %,
  purge 60 mm at 1.98 mm/s, 0.5 s, retract 20 mm, 3 s, then the wipe
  (left to the wall, two passes 226.8 ... 252.8, back to 247.8); unload
  with stock's slow first 50 mm; homing moves off the sensor by stock's
  35 / 10 mm. Owner's choices: the head waits over the bin (stock: at
  X 192 for the load, 212.7 for the unload, where it has the filament
  cut at the head), our temperatures, no latch solenoid in the unload
  (`CARTRIDGE_RELEASE` does it, PWM block 8). New: `EMPTY_BIN` (head to
  132.4 as stock, bed to Z 90 by the owner; stock 121), the purge count
  with `bin_threshold` 5 (owner; stock never asks on the 1X; the DP200's
  15 is Sindoh's own number), labelled as the LEFT head's for the 2X.
  Loads on the printer and passes the lint; NOT RUN yet.

- **1X unload and load under the real config (owner at the printer),**
  at the measured positions: unload 897 mm to the extruder sensor and
  506 mm to the bay switch; load 454 mm by the feed motor alone, 707 mm
  by both while the nozzle was still heating (the "feed ahead" change,
  first run), the last 150 mm at 220 C, purge at the bin's center,
  then onto the cleaning flap. 2 min 48 s for the load, no jam error.
  The unload ended in a runout pause (the bay sensor took it for a
  print running out): the sensor is now switched off during load and
  unload. Owner: the bin's center is to be approached from the left, so
  the cleaning flap has sprung back (`park_via_x`, not run yet).

- Correction to the two 1X entries below (owner): 262.7 is the stock
  program's X MAXIMUM, not a recorded home position, and the head cannot
  be "1 mm further left" than the wall: 19.3 and 20.3 mm are the same
  distance within the method's error. The load and cleaning positions
  come from the stock database, not from a recording of the carriage
  (yesterday's pin recording covered the feed motors only), and they
  are in a frame about 6.5 mm above ours.

- **1X numbers tied to stock's (reboot to stock, owner at the
  printer):** stock homed all axes, Klipper took over without moving
  them, then each axis was stepped away until its sensor released: X
  20.3 mm, Y 5.5 mm. So the X edge is 242.4 with stock's home at 262.7
  (ours had 243.4: the earlier "about 6 mm off" was wrong, it is 1 mm),
  and the Y edge is 5.5 from where stock parks the bed. Config and the
  dump station numbers moved by that 1 mm (park 246.5, wipe 250 ... 225).
- **Stock camera (owner's suspicion, confirmed):** Sindoh's camera
  server only captures while the stock web page is open (details in the
  sindoh repo's 1x.md).
- Lesson: no key on the 1X console during the boot loader's countdown;
  a probe stopped it at its prompt (`boot` continued, nothing saved).
  `1x_files/serial/listen1x.py` only listens.

- **1X dump station measured by the owner with the JOG page** (our X
  numbers): bin center 247.5; the cleaning flap (right) at 238.5,
  released at 251 moving left and at 226.5 moving right; the tall left
  flap at 254.5 is not a cleaning flap: the nozzle never passes it and
  it lies bent over the nozzle tip when the head rests at the left end.
  Stock's load position 256.4 is under that flap. Macros now park at
  247.5 for load, unload and purge and wipe between 251 and 226 (not
  run). MOVE page order (owner): HOME, JOG / LOWER BED, MOTORS OFF /
  CLEAN, EMPTY BIN / BED LEVEL, CALIBRATE. The JOG page works by touch.

- **Screen app: MOVE -> JOG page (owner), all models.** Step sizes 0.1,
  1, 10, 50 mm and minus/plus buttons for X, Y and Z, with the live
  position. The moving is a config macro, `JOG AXIS= D=` (both macro
  files): it refuses an axis that is not homed and stops at the axis
  limits. On the 1X: macro tried over the network (X -1 mm, Y to its
  200 mm limit, Z refused as not homed); the page checked as a rendered
  picture, not yet by touch.

- **1X: X and Y home under the real config** (first axes moved under
  it). After one more failure (the macro read the sensor as `x`; this
  Klipper names it `stepper_x`, so the move-off step never ran), both
  home from outside the sensor stretch and from deep inside it, ending
  at 243.4 / 5.3. X then parked at 256.4, stock's load position. Z has
  not been homed under this config.

- **Idle timeout through config macros (owner; replaces the lamp code
  in the screen app of earlier today):** the screen program runs
  `SCREEN_TIMEOUT` when its timeout ends and `SCREEN_WAKE` when it
  wakes; both are in `dp200_macros.cfg` and `x1_macros.cfg`.
  `variable_lamp` and `variable_display` choose what goes dark; the
  program reads `display` to know whether to black the screen. Macros
  tried on the 1X by hand (lamp off and back); the app's own timeout
  path not watched yet. SCREEN OFF is off the DISPLAY page again.
- **1X home sensors measured (owner at the printer):** X releases
  19.3 mm from the left end, Y 5.8 mm from the back end. So the X
  sensor's edge is stock's 243.4 (its "after the purge" position) and
  262.7 is the left end; Y's edge is stock's 5.3. `position_endstop` is
  now 243.4 / 5.3, and `_SINDOH_HOME_AXIS` moves an axis off its sensor
  (25 / 11 mm) before homing. The X positions used on 11-21 under
  `x1_stage5g.cfg` were 19.3 mm further right than named (its "park
  over the dump station" was not over it).
- Macro names: `_X1_HOME_AXIS`, `_X1_PARK` and `_X1_AFTER_LOAD` could not
  be called (Klipper cuts a command name at a digit: "Malformed
  command"); renamed `_SINDOH_*`. `tools/cfglint.py` checks this; it now
  passes on all config files (run with the card's Klipper Python).

- 1X homing, first tries with the owner: X and Y failed with "still
  triggered after retract". The home sensors stay on from their edge to
  the end of travel (X: the edge is before the dump station). Now, as
  stock does it, an axis that is on its sensor first moves off it
  (`_X1_HOME_AXIS`, `home_off_x` / `home_off_y`), then homes. Not run
  yet; the edge positions are not measured. The lamp-with-the-screen
  change was confirmed on the 1X (owner), and the DISPLAY page got a
  SCREEN OFF button (on the DP200 it was only on the power-key page).

- **Screen app, all models: the case lamp follows the screen timeout**
  (owner). When the screen goes black (idle, no touch for the TIMEOUT
  setting, or SCREEN OFF) a lamp that is on is switched off; it comes
  back at the same brightness when the screen wakes. Running on the 1X;
  not yet watched through a timeout.

- **1X config in the DP200's layout:** `klipper/config/x1/printer.cfg`
  (the owner's file: includes, Z endstop height, heater control),
  `x1_printer.cfg` (hardware) and `x1_macros.cfg` (macros) replace
  `x1_stage6.cfg` and the draft. `x1_stage4.sh start printer.cfg` copies
  the two includes at every start and keeps a `printer.cfg` that is
  already there. Loaded on the printer; nothing moved.
- **1X motor drivers, prepared for a start without the stock program:**
  `tools/x1_tmc.py` got `check` (read-only; passes on the live printer)
  and `setup` (writes the stock register values; not run). The motor
  current references are now Klipper outputs (`motor_current_*`, seven
  PWM blocks) set to the stock counts 100, 109, 140, 150 of 200; the
  database offsets explain them (X2 0, C +9, Y and Z +40, E +50).
- Thermistor tables: they are compiled into the stock program, not
  stored in the database (no temperature calibration column in any
  karas.db we have: dev DP200, 2017 firmware package, Prime card), and
  the 1X's tables equal the DP200's value for value. So they are per
  firmware, not per printer, and the installer has nothing to read.

- **1X camera: ustreamer instead of Sindoh's server.** The 1X has the
  DP200's camera (Sonix 0c45:6341; MJPEG up to 1280x720 at 30 fps).
  Sindoh's `mjpg_streamer` reads YUYV at 5 fps and re-encodes it, and it
  delivers no frames once Sindoh's engine is stopped before the camera
  was started (found after a restart of that server, and again after a
  power cycle). `x1_web.sh start` now stops it and runs `ustreamer` with
  the DP200's time32 shim (built on the card; kernel 4.2.8 needs it too):
  1280x720 MJPEG pass-through, about 0 % CPU with one viewer, 20 fps
  captured in room light. Moonraker's `target_fps` is 30.
- 1X notes: Mainsail's reboot does nothing (Moonraker has no root in the
  card's Debian; `sudo` missing). Any connection to port 7126 is the
  network stop, a port check included: it shut Klipper down once today
  (`FIRMWARE_RESTART` brought it back).
- **Fork tag `sindoh-upc-1`** (owner: the cores should not be named after
  the DP200): firmware and Klipper builds report `sindoh-upc-...` from
  the next build on. Build menu text names all 3DWOX models (f97fa268).
- **1X:** Mainsail on port 80 (`x1_web.sh` stops Sindoh's web server);
  the screen greys a button only when its macro is missing ("not set up
  yet", not by model); 1X macros written, none run: `CLEAN_NOZZLE`,
  the dryer, `_SINDOH_ENSURE_HOMED`, `M300`.

## 2026-11-21
- **1X night work (owner asleep, no motion, no heat):** stage 6 config
  `x1_stage6.cfg` loads (axes with homing, bed heater, print job
  objects; Z homing asks `BED_CLEAR`); Moonraker and Mainsail run on the
  1X (`install/x1/x1_web.sh`, page on port 8081); our touch screen app
  runs on the 1X panel (24-bit output, model read from the board name,
  DP200-only buttons greyed out; Sindoh's screen program is frozen, not
  killed). Plans written in docs/1x_port_plan.md: leveling with
  `[screws_tilt_adjust]`, install onto `/userdata` (3.9 GB free, unused
  by stock).
- **1X load: feed ahead while heating, and park over the dump station**
  (owner 11-21; fork 4f383aaa `FEED_UNTIL COLD=1`, FORK pin moved). The
  load now starts the heater, feeds to 150 mm short of the nozzle, waits
  for temperature, then feeds the rest and purges. X goes to the stock
  load position (256.4; home is 262.7, under the cleaning flap) before
  and to 243.4 after. Loads on the printer; not run yet.
- **1X: first full Klipper `LOAD_FILAMENT`** (PLA, 220 °C, config 5g, with
  the jam check on): feed alone to the entry sensor, both motors 857 mm,
  purge and retract, no errors. Pick-ups counted 1436 (bay) and 860
  (head) changes; head started counting right after the entry sensor.
  Not yet checked: what came out of the nozzle (owner), a real jam.
- **1X: jam check in load and unload** (owner's idea; fork 08eabc46, FORK
  pin moved): `[feed_encoder]` reads the two filament pick-ups (GPIO 65
  near the head side of the extruder, 67 after the bay), and
  `FEED_UNTIL ENCODER=` stops with "Filament not moving" when one
  stands still for 30 mm. The stretch to the nozzle now runs through
  `FEED_UNTIL` too. Loads on the printer; not run with a move yet.
- **1X: the first Klipper load jammed; cause found and fixed** (fork
  980bec78, FORK pin moved). After the unload had borrowed the extruder's
  own stepper, `feed_until` did not put it back on its queue, so in the
  load only the feed motor ran and pushed into a standing gear (owner
  cut the power). Found by step counts with no filament; the same
  counts are right after the fix. `LOAD_FILAMENT` not yet rerun.
- **1X: Klipper unloaded PLA, stopping on the sensors** (stage 5g
  config, fork 00e6b950, FORK pin moved; Python only, same firmware).
  New fork module `feed_until`: a homing-style move for the extruder
  and the initial feed motor. Both pulled back 903.6 mm until GPIO 120
  released (stock: 914), then the feed motor alone 474.3 mm until the
  bay switch released, plus 240 mm. The power supply fan is now
  switched by Klipper with the heaters (owner: it must run whenever a
  heater is on). A good stock PLA load and unload were recorded first
  (sindoh docs/1x_stock_routines.md).
- **1X: a stock PLA load jammed after our feed test** (recorded;
  probably our doing through the press mechanism, not proven). The
  filament was retracted under Klipper, 1057 mm, cold. GPIO 120 low =
  filament at the extruder entry.
- **1X: first extrusion under Klipper** (TPU, 240 °C, owner watching).
  Fork b58960c9 (FORK pin moved): the stock control values for the
  extruder and cartridge engines, found by recording stock feeds.
  458.8 steps/mm; `x1_stage5f.cfg` moves both feed motors together.
- **1X: heaters confirmed under Klipper** (PWM 5 nozzle, PWM 28 bed;
  nozzle to 240 °C), `x1_stage5c.cfg`. **Extruder not working yet**
  (`x1_stage5d.cfg`, `x1_stage5e.cfg`): its driver steps, nothing
  feeds; stock has a motor-operated press and clutch to decode first.
  `tools/x1_tmc.py` reads each driver's step counter (MSCNT).
- **Docs cleanup** (owner: `touchscreen_options.md` was badly out of
  date): new [touchscreen.md](../touchscreen.md) describes the screen
  app as it is, page by page. Moved to history under their old names:
  `touchscreen_options.md` (the option study), `test_print_plan.md`
  (done), `mainline_userspace.md` (done); the dropped mtd5 target cut
  out of `usb_installer.md` into
  `history/usb_installer_2026-10-20_mtd5_target.md`. STATUS.md brought
  up to date (release, repository split, the 1X, the fork pin).
- **1X: Z homed on its sensor** (GPIO 83, high at home) in 2 mm
  sections, bed empty, owner watching.
- **1X: stuck-direction fix verified; X and Y homed on their sensors**
  under Klipper (fork 0938457c, FORK pin moved). `tools/x1_home_sections.sh`
  homes a manual stepper in 20 mm sections with a sensor check between.
- **1X: homing attempt stopped after the head hit the left wall.** A
  firmware restart left the engines' "disable" bit set, which on the 1X
  pins the direction line high. Fork 0938457c (not yet on the printer,
  FORK pin unchanged) never sets that bit on 88PA6270 boards. Motion
  rules added to docs/1x_port_plan.md.
- **1X port, stage 5b: first motion under Klipper** (owner at the
  printer): X, Y and Z each moved 5 mm and back through the stock
  stepper engines. Fork e3e1b356 (FORK pin moved): 1X stepper register
  offsets; `x1_stage5b.cfg`. A stock cartridge load was recorded first:
  extruder = engine 3 (GPIO 42/43), cartridge feeder = engine 4
  (GPIO 48/49), filament encoder on GPIO 65/67.
- **1X: motor drivers read over their UART** (`tools/x1_tmc.py`,
  read-only, from the printer's Linux): five TMC222x at motor numbers
  0, 2, 3, 4, 6 (X, Y, Z, extruder, cartridge), 16 microsteps, stock
  settings intact after the engine is stopped.
- **1X port, stage 5a** (owner at the printer): Klipper switched the
  case lights, the beeper and every fan on the 1X, one at a time. Fork
  8ceef800 (FORK pin moved): the 1X's PWM block map, writable `gpioN`
  pins, 32-bit pin arguments. Part cooling = PWM 2, PSU fan = PWM 10,
  back right exhaust = PWM 20, extruder fan = GPIO 188, back left
  exhaust = GPIO 112, lights = PWM 7, beeper = PWM 19.
  `x1_stage4.sh start` takes a config name; `tools/x1_gcode.py`.
- **1X: motors and sensors recorded under stock** with the new
  read-only `host/regwatch.c` while the owner homed, jogged and ran bed
  leveling: X, Y, Z are stepper engines 0 to 2 (step, dir, enable and
  home pins in sindoh docs/1x_stock_routines.md), Z home is GPIO 83,
  the nozzle contact is GPIO 81, the beeper is PWM block 19.
  `tools/x1_fbshot.py` turns a copy of the stock framebuffer into a
  screenshot; `tools/x1_gpiolog.sh` is the first, slower input logger.
- **1X port, stage 4** (owner at the printer): Klipper connected to our
  firmware on both UPC cores of the 1X, look-only. Fork 3dcad7d8 adds
  input pins on the SoC GPIO block (`CONFIG_UPC_GPIO_BLOCK`,
  `config/x1_*.config`); FORK pin moved to it (the DP200 builds are
  unchanged by it). New: `install/x1/x1_stop.sh` (safe stop with heater
  outputs off), `install/x1/x1_stage4.sh`, `klipper/config/x1/x1_stage4.cfg`,
  `tools/x1_query.py`; `upctool` is passive by itself on 88PA6270
  boards. Thermistors read through the DP200's ADC code and tables;
  X home is GPIO 99 and Y home GPIO 82, both high at home.
- **1X port, stage 3** (owner at the printer): Sindoh's engine stopped,
  the UPC cores held, a look-only probe (`make X1=1`,
  `prebuilt/probe_x1_*.bin`) loaded with the new `upctool --passive`,
  report read, printer rebooted to stock. Both cores run our code; timer
  1 runs at 398.04 MHz; the XENA inputs are unused on the 1X. Found on
  the way: the stock 1X holds nozzle 80 °C and bed 50 °C at idle, the
  microcode keeps heating after the engine dies, and a hold freezes the
  PWM outputs, so the heater blocks are stopped by hand after the hold.
  The 1X's PWM control register differs from the DP200's. Details in
  docs/1x_port_plan.md.
- **1X port, stages 1 and 2** (owner asleep; no motion, no heat): a
  Debian armhf root with Klipper, Moonraker and Mainsail on an SD card in
  the 1X's slot (`install/x1/`), nothing started, the eMMC not written;
  `upctool --ro` reads the live shared memory, which matches the
  emulation. The 1X's UPC microcode start-up emulated on the PC
  (`tools/x1_ucode_probe.py`); thermistor tables equal the DP200's;
  axes, limits, homing and nozzle-contact bed leveling written up
  (sindoh docs/1x_stock_routines.md). The spare SD card's old contents
  are backed up on the PC.

## 2026-11-20
- **1X port started** (owner): plan in docs/1x_port_plan.md, seven
  stages from paper work to the installer; the 1X has the DP200's design
  (UPC cores, same PWM/ADC/sensor addresses) with TMC2224 drivers, six
  stepper blocks and an eMMC. Serial console and U-Boot prompt reached
  the same day (sindoh docs/1x.md). Nothing of ours has run on it.
- **Storage tier for the stick install, first build** (TODO 40, for
  v0.1.1): G-code on a card or stick that has a `dp200_storage` folder.
  PC-tested with stand-in commands; not on a printer, not released.
  Installer and remover now refuse to delete `/klipper` with a mount
  inside it. v0.1.0's release notes list internal-only storage as a known
  issue. **Test payload `32ec81c0`** (build `75734d4`) built on the dev
  printer, audited, and written to the USB stick for the work printer;
  v0.1.0 kept beside it. Not public.
- **Repositories split** (owner): this repository is now
  catawalks/sindoh-klipper (installer, configs, screen app, tools, docs).
  The kernel work (`kernel/m1`, `docs/kernel`, the kernel history, the SD
  boot, JTAG and no-GPL plans) moved to catawalks/sindoh-kernel; the model
  research (`other_models.md`, `1x.md`, `3dwox1.md`, `prime_sd.md`) stays
  in catawalks/sindoh. v0.1.0 was re-released here; the short-lived
  release on catawalks/sindoh was deleted. New README, `tools/README.md`.
- **v0.1.0 released as a beta pre-release** (owner): payload `0ee46f50`
  (build `3940525`, fork 9b174ab) on catawalks/sindoh Releases, with the
  install and remove folders and SHA256SUMS. Not yet installed on a
  printer in this exact build; the work printer tests it on 11-23.
- **1X stock binaries studied offline** (docs/1x.md "Offline study"):
  motion runs on the UPCs as on the DP200 (engine embeds `io`/`fm`
  microcode, FM drives all six stepper blocks); stepper-mod register
  names and offsets from Marvell's driver (DP200 layout + 0x28); 26 GPIOs
  mapped (fans, filament sensors, TMC select, power key); nozzle and bed
  thermistor tables found. Read-only; binaries kept on the PC.
- **1X mapped live over SSH** (docs/1x.md "Live map"): two UPC cores
  (ITCM 0xF9800000/0xF9810000, shared DTCM 0xF9880000) running small
  helper firmware; stepping on six Marvell `stepper-mod` blocks; TMC2224
  drivers on one single-wire UART (ttyS2) with a 3-bit motor select.
  Read-only.
- **Remote shell stick for the 1X** (`tools/remote_shell/`): starts the
  stock dropbear on port 2222, key login only, everything in RAM; writes
  the address to the stick. **Works on the owner's 1X** (11-20): key
  login as root over Wi-Fi, host key matched the stick's fingerprint;
  the stock watchdog left dropbear running and the stock app untouched.
  Key pair kept outside the repositories.
- **Beeper stock pitch left as is** (owner): the work printer's beeper is
  faulty, so it can't give the stock pitch (TODO 13). The owner measured
  a stock 1X's beep at 4 kHz: the same as our pick (1250 ticks).
- **2X ("Prime") recovery SD card read** (docs/prime_sd.md), on the dev
  printer, read-only: a factory NAND recovery card for the 2X r1 (boot
  header + MiniLoader + U-Boot + recovery Linux; LUKS partition opened
  with the board-derived key from its own script) with `PRIME_190726_2`,
  the 2X r1 mtd layout and a factory karas.db. Factory motor row NO=4 =
  -15/+20/+30/+50, the dev printer's values; the 1X's row 4 is
  -15/+40/+40/+50. Image and contents kept on the PC only. The Prime
  board has DIP switch pads but no switch. Dev printer's 4GB card back in.
  Board photos (prime_sd.md "The board"): the DP200's NAND chip, a fitted
  microSD socket, an unfitted 8-way "sLoR SET" switch, PC_DEBUG1/2
  headers, a JTAG footprint and TMC2224 motor drivers.
- **SD boot: a new lead documented** (sd_boot_plan.md): Sindoh's card has
  the boot table in sector 0, sharing it with the MBR; our DIP test 3 used
  sector 1. A five-step test for later, on a spare card. On the DP200
  the two can't share the sector (mtd0 0x1BE-0x1FF is U-Boot data), so
  the test card has no partition table.
- **Model survey v1.1 released** (catawalks/sindoh-model-survey): runs in
  the background with no screen messages. On the owner's 1X, taking over
  the stock screen left it stuck at "Booting" after the hand-back (power
  cycle needed). Four 1X runs; reports in `survey_reports/` on the PC
  (not published: they come from the owner's printer).
- **1X findings** written up in docs/1x.md: 88PA6270 with 4 x Cortex-A53,
  1 GB, 8 GB eMMC (ext4 root, 413 MB free; recovery system in p5), UPC
  loaded and started by the stock engine, Marvell stepper/dcmotor drivers,
  `ttyS2` held by the engine, motor offsets -15/+15/+30/+50.
- **v0.1.0 payload, first candidate** (`c04476d0`, build `12b9481`): fork
  9b174ab, fm `d7e9e872` and io `2982dfc1` from the build box (the
  printer's own build failed: Windows line endings in the fork tarball,
  now noted in dev_printer_testing.md), `c_helper.so` `7380efa1`. Saved
  on the PC in `kernel/out/payload_20261120_v0.1.0`. The content audit
  withdrew it: Marvell's 8782 Wi-Fi firmware was inside (through Debian's
  merged `/lib`; the boot scripts copy it from the stock root anyway),
  plus the build printer's `recovery_info` and two `init.mainline.bak*`.
  `runtime.exclude` drops all three. Installer and remover `.she` packed
  and verified.
- **v0.1.0 payload, second candidate** `0ee46f50` (build `3940525`; also
  without `opt/dp200/*.prev`): content audit clean. Release folders and
  `SHA256SUMS` in `kernel/out/release/v0.1.0`; on the USB stick
  (`_update_rodin_KlipperInstall`, `_KlipperRemove`), checked by SHA-256.
  The work printer's 11-16 install log saved to
  `kernel/out/payload_20261115/`. Not installed yet.
- **Model survey stick**
  ([catawalks/sindoh-model-survey](https://github.com/catawalks/sindoh-model-survey),
  owner-approved for publishing 11-20): a read-only stick for every Sindoh
  model that saves a masked hardware report to the stick. Commit `bbdebc4`
  adds a lock and stick-mount checks, because the 1X's `media.connect` runs
  `auto_update.sh` twice per stick. Tested on the PC only; the first run on
  hardware is to be a 1X. Linked from other_models.md.
- `release_check.sh`'s dry run can no longer run on the dev printer (our
  kernel in mtd0; the installer needs stock 3.2): the work printer's
  install covers it (release_checklist.md).
- **A second 3DWOX 1 source:** the top-level dumps of catawalks/sindoh are
  Sebastian Schmidt's 3DWOX 1 (yath/sindoh, 2021, the repo it was forked
  from): the DP200's partition table exactly, gluebi for mtd7/8, 57 MB free
  then; credited in docs/3dwox1.md. `Model_1_Converter/` is the owner's
  (usb_installer.md said "community"). The top level of catawalks/sindoh
  is GPLv3 too, except Sebastian's files (no license, his).
- **Release 1 decisions** (owner): v0.1.0; DP200 family only (RODIN_200730_2);
  pre-packed `.she` files; GPL-3.0-or-later (`LICENSE`, README "License";
  `kernel/` stays GPL-2.0). The installer now refuses a non-RODIN firmware
  line by name (a 3DWOX 1 passed every earlier check); syntax-checked and
  the version parsing tested on both update files, not run on a printer.
- **Release 1 started** (owner): [release_checklist.md](../release_checklist.md)
  written (decisions, build, content audit, hardware tests, documents,
  publish). TODO 26 is no longer a release blocker: the drops are put down
  to the dev printer's home network (owner); only the watchdog's cached
  scan is left. Home network names taken out of the current docs.
- **3DWOX 1 partitions from the update files:** the update script is the
  DP200's, byte for byte; the kernel is a rebuild of the same source; the
  extra mtd7/8 are most likely gluebi. What only a real unit can tell is
  listed in TODO 38.
- **Each firmware line is its own target** (owner): other_models.md,
  3dwox1.md and TODO 38 no longer assume the 3DWOX 1 (RODUP_) shares the
  DP200's (RODIN_) mainboard.
- **INSTALL.md brought up to date:** no public release yet (decided
  11-03); Klipper goes to `/klipper` on the stock root, the Sindoh app and
  WebKit are backed up to the stick, mtd5 is untouched (it still described
  the old mtd5 install); the remover deletes `printer.cfg` with `/klipper`.
- **3DWOX 1 notes credited and extended** (docs/3dwox1.md): a source section
  (Fredrik Gustafsson's PR #1 and his klipper-sindoh repo; nothing measured
  by us), his later findings (the 2x travel was his firmware build, per-unit
  motor offsets of 99, a TMC2224 driver board, stock homing values, model
  tag, Wi-Fi start timing), and "no microSD seen" no longer read as "no slot".
- **Installer reads each printer's motor currents** from its karas.db
  (CONF_ENGINE_PWM NO=4) into `dp200_machine.cfg`, which dp200_printer.cfg
  includes (wildcard: no file, no error). Not yet run on a printer (TODO 38).
  The config comment had the dev printer's Y offset as +15; it is +20.
- **`MESH_ADAPTIVE`** (opt-in, idea from klipper-sindoh): adaptive mesh from
  the slicer's first-layer G-code; `PRINT_START MESH=0` skips the start mesh.
  The default (4x4 mesh, bed-empty question) is unchanged.

## 2026-11-18
- **Beeper in Klipper** (TODO 13): fork sindoh-dp200 9b174ab (klipper/FORK),
  `[output_pin beeper]` (io:pwm10), M300 at 36 % (owner: sounds like
  stock), the dryer's end signal on the beeper; rc.dp200 gives the pad
  its stock function before loading the firmware. Deployed on the dev
  printer.
- **Beeper pad from the kernel:** m1-nandboot-beeper (md5 232c743a, build
  box 75743ea: bank3 7eae8600 + `5 15 0x000c1001`) RAM-booted from the
  card's gap: "UPC pads: 63 set", pad 0x000C1001, M300 heard (owner).
  rc.dp200's devmem step removed again.
- **Beeper kernel in mtd0** (owner's OK): mtd0_kernel_update.sh from the
  RAM-booted kernel, KUPDATE OK (232c743a, U-Boot unchanged, ecc_failures
  0). Booted from NAND: 63 pads set, beeper pad 0x000C1001, 2 CPUs, ubi0
  root, Wi-Fi up, Klipper ready, M300 heard (owner).
- **Bank 3 pad fix in main** (TODO 20 closed): 7dd0f21 from the build box
  applied as c72b89e (mv61x0-upc.c + the DTS), so the next kernel build
  has what mtd0 runs.
- **Closed (owner):** cold-boot Wi-Fi (TODO 1: up after every boot and
  manual reset); work-printer Wi-Fi stability (TODO 11: the stock driver
  it runs held the AP on the dev printer, 67 min, no drop).
- **Camera streamer closed** (TODO 26a): no exit since 11-14 over several
  boots. rc.dp200 now logs only an exit (not ustreamer's output); deployed
  on the dev printer (md5 22ea55e4).
- **Wi-Fi drops are back** (TODO 26, still open): power save on held
  the AP for 2 h only; reason 7 drops every ~95 s since 11-18 00:59 UTC.
- **Beeper mapped** from the stock app (TODO 13, docs/hardware_notes.md):
  passive piezo, block 10, 4 kHz, volume 3/6/36 %. `tools/beep_test.sh`
  for a listening test; fork branch `upc-beeper` (8ae38c1), untested.
- **Beeper heard** (owner at the dev printer): silent until GPIO bank 5
  pin 15 got its stock pad function (0x000C1001), which our kernel never
  sets; beep_test.sh now sets it and follows the stock pwm_on order. The
  stock 250-tick period only ticks. Measured with the owner's spectrum
  analyzer: the timebase ticks at 5 MHz, not the 1 MHz stock assumes;
  1250 ticks = 4 kHz at 36 % sounds like stock (owner). Fork
  `upc-beeper` 9b174ab uses that period; beep_test.sh takes real Hz.
- **3DWOX 1 hardware notes** from catawalks/sindoh#1 (Fredrik Gustafsson,
  11-11) added as docs/3dwox1.md, linked from other_models.md and the
  docs index.
- **TODO 20 checked** by the build-box sessions: the bank 3 fix is
  7dd0f21 on `upc-bank3-pads` in the motor clone, not pushed, not in main.
- **Benchy corner damage is not the seam** (TODO 18): the seam was on the
  other stern corner; the G-code is the same at both corners.
- **TODO:** the accelerometer setup leftovers are their own item (19);
  the screen's INPUT SHAPING page test is owner item 5.

## 2026-11-17
- **First fast Benchy** (12 mm3/s, accel 2500, 1h 16m): shape and bottom
  good; stringing hairs, illegible stern text, a rough stern corner
  where the aligned Z seam sits (TODO 12a, 18).
- **TODO has a Printer tuning section** (owner, 11-18): speed, pressure
  advance, retraction, seam, mesh and probe items moved there.
- **Max flow measured** (dev printer, PLA 205 C): clean to 14 mm3/s,
  duller at 16-18, extruder clicks at 20; slicer limit about 12 (TODO 12a).
- **Dev printer max_accel 2500** (owner; its printer.cfg; shipped config
  stays 1500).
- **Wi-Fi power save is on by default** (owner):
  on every printer and both kernels (init.mainline,
  dp200-wifi-action.sh, the USB stick's dp200-start.sh);
  /etc/dp200/wifi_power_save overrides. Deployed on the dev printer;
  the work printer gets it with the next payload.
- **X shaper set to `2hump_ei` 87.4** on the dev printer, the fastest
  band (max_accel 8094); the X ripple (about 20 Hz) comes from play in
  the magnet/dovetail head mount and stays with any shaper.
- **Dev printer back on our system** (mtd0 7eae8600 and the saved root in
  mtd6, both verified, 0 ECC failures; booted from NAND, Klipper ready).
- **Wi-Fi power save on stops the 91 s drops** on our kernel: no
  disconnect in 1 h 45 min (before: every 91-95 s). Opt-in flag
  /etc/dp200/wifi_power_save in `dp200-wifi-action.sh` (TODO 26).
- **X shaper comparison print:** six shapers, no visible difference; the
  X ripple is not the measured 38 Hz peak (docs/input_shaping.md).
- **Stock holds the preferred network** (dev printer, Sindoh update
  200730_2 applied by the owner, /app only; U-Boot and env checked
  unchanged): 67 min on the AP that drops our kernel every 91-95 s, no
  state change, 0 of 3600 pings lost. The Wi-Fi drops are on our side
  (TODO 26). The factory version before the update could not join
  (handshake timeout, reason 15).
- **Dev printer reverted to stock for the Wi-Fi comparison** (owner's
  OK for the four writes): root saved to the PC as tar and raw image,
  card root booted, `dp200-revert.sh` root then kernel, stock boots.
  Wi-Fi watcher started; stock has no saved network, the owner joins.
  State and the way back: docs/STATUS.md, first section.

## 2026-11-16
- **Ringing test read by the owner:** Y clean to 2750; X rings after
  sharp corners in every band, after soft turns above 2500. An X shaper
  comparison print is prepared (docs/input_shaping.md).
- **Ringing test print started** on the dev printer with the shapers
  on: Klipper's ringing tower, acceleration 1500 to 4250 in 5 mm bands.
  Recipe in docs/input_shaping.md. Result open.
- **Input shaper saved on the dev printer** (owner's OK): X `3hump_ei`
  82.6 Hz, Y `2hump_ei` 39.0 Hz in printer.cfg. `max_accel` unchanged
  (1500). Sensor config off again. No print with it yet.
- **Head mount version 4 printed and proven:** X homes with the board
  and cable on. Third X run: `3hump_ei` 82.6 Hz, max_accel <= 4500, in
  line with the first two. Unplugging the board with Klipper running
  shuts Klipper down; recovery is in docs/input_shaping.md.
- **Input shaping, Y axis measured** on the dev printer with the printed
  bed bar (it fits): `2hump_ei` 39.0 Hz recommended, max_accel <= 1500;
  wide Y peak at 27-40 Hz. Z was homed with the head at the back center,
  away from the sensor. Not saved. docs/input_shaping.md.
- **Screen: custom MACROS page** opens and lists the macros (owner).
- **The screen's OBJECTS page works on a real print:** owner printed both
  ADXL mounts together and canceled the head mount from the touch screen;
  the bed mount went on.
- **ADXL bed mount** (`adxl_bed_bar.py` writes the STL): a bar in place
  of one front grip of the build plate, by the owner's caliper readings.
  Replaces the `adxl_bed_clamp.scad` draft. Not printed yet.
- **Input shaping, X axis measured** on the dev printer (FLY-ADXL345 on
  the version 3 mount): `3hump_ei` 80.8 Hz recommended, max_accel <=
  4300; X peak at 44-47 Hz. Needed: numpy by hand, `rate: 800`, port
  permissions. Not saved. docs/input_shaping.md.
- **Mesh with the front row at Y 5 ran clean** on the dev printer (30
  points). First-layer test at the front still open (TODO 15).
- **ADXL head mount version 4:** version 3 blocked X homing (hit the
  Bowden tube at the right end; "No trigger on stepper_x"). Front 10 mm
  removed, posts moved to the left end, posts 5 mm high. Not printed.
- **Mesh front limit Y 30 -> Y 5, six rows** in dp200_macros.cfg (repo
  and dev printer). Not tested yet (TODO 15).
- **TODO cleanup with the owner:**
  - 24 (initramfs), Ethernet MAC part: done since 11-07. init.mainline
    sets it from the U-Boot env in mtd1; the dev printer's boot log shows
    the same MAC (..:10:13) on every boot. The log and write-window parts
    stay open.
  - 25: `iw` is in the root build's package list; Wi-Fi power save stays
    off (owner).
  - 30 (prebuilt zig UPC images untested with motion): dropped, owner;
    the printers run the gcc builds.
  - 31 (bed took 9 min to 60 C once, 11-12): dropped; not seen again.
  - 32 (`map_front.py` rework): dropped; the front was mapped on 11-12
    and the script is not in the repo.
  - 33 (why a long LOAD request's reply never came): dropped; the screen
    releases the busy state by itself and LOAD watches the encoder
    (d2565c7). The cause was never seen.
- **Work printer on the 11-15 payload confirmed** (TODO 9): build line
  `a112379 2026-11-15`, first print good, prime line in the new place.
  First run of the rebased Klipper on the stock 3.2 kernel.
- **UPC load in Mainsail's MCU panel** (TODO 5): owner watched it live
  during that print. Done.
- **ADXL head mount version 3 printed** (PLA) and test fitted on the
  work printer's head: snaps on tightly. Board not screwed on yet.
- **Bank3 kernel soak done** (TODO 21): mtd0 image 7eae8600 up 3 days
  12 h 44 min on 11-16 15:18 UTC, through the 11-14/15 test prints; no
  freeze, no reboot.
- **TODO 22 dropped** (the one-CPU kernel's reboot of 11-11): owner, that
  kernel is no longer needed.
- **Camera** (TODO 26a): no streamer exit in 57 h since the restart loop
  went in; the loop has not had to act.
- **Work printer updated to the 11-15 payload** (`3e5e43ce`, build
  `a112379`) from the stick by the owner; a print started on it.
- **FLY-ADXL345 head mount, version 3** (`71d8a6b`): head width 55.8,
  posts 15.5 apart, M3 screws (board holes 3.2), all by calipers; slots
  by calipers since version 2. Not printed yet.

## 2026-11-15
- **FLY-ADXL345 head mount, version 1** (`adxl_head_clip.py` writes the
  STL; replaces the placeholder `.scad`). Dimensions from the owner's
  ruler photos. Not printed yet.
- **Fork: three stepping commits merged into `sindoh-dp200`**
  (fast-forward 8203a7d7 -> ee0c7f8e; `upc-fast-step` deleted): no timer
  read after a step, fewer timer reads in the dispatch path, and
  `UPC_STEP_ARM` (default off). 193 -> 138 instructions per stepped step
  in the emulator (119 with the ARM option). Dev printer, owner present:
  default build and ARM build each passed homing, the drift test (shifts
  0.000 to 0.040 mm, the usual switch scatter) and the 20 mm box (420 s
  and 419 s; box 20.0 x 19.80 x 10.0 mm); clock estimate steady.
  `klipper/FORK` pins ee0c7f8e; the dev printer runs the default build.
- One mesh was discarded by the reference check during these tests
  (-0.112 mm): probe settling plus a bed still warming, not the firmware
  (40-touch runs on both builds level off). TODO 28a.
- **Dev printer on the fork's branch tip** 8203a7d7: fm `9834d57f`, io
  `90441e04`, `c_helper.so` `7380efa1`, built on the printer with the
  card's toolchain (`tools/fork_build_on_printer.sh`). Ready; not
  motion-tested.
- **Stick payload built and written to the USB stick** (userspace only):
  `3e5e43ce`, build `a112379 2026-11-15`, verified (key files match the
  repo, no Wi-Fi networks, no kernel). Not installed yet. The old payload
  `5f3336e1` is saved on the PC. How: docs/dev_printer_testing.md.
- **Fork: `sindoh-dp200` replaced by the clean history** (owner's OK):
  force-pushed 289952f9 -> 8203a7d7 (= tested tag `dp200-clean-c` plus
  two line-wrap commits). The old tip is kept as tag
  `sindoh-dp200-before-clean`; the `dp200-clean` branch is deleted, its
  tags `dp200-clean-a/b/c` stay. `klipper/FORK` pins 8203a7d7,
  `common/upc_hw.h` synced, `tools/fork_check.sh` passes.
- **Probe's false left-right slope found and compensated** (dev printer).
  With a mesh the first layer was too high on the left and squashed on
  the right. Paper test, mesh off, bed X 25/100/175 at Y 30: nozzle
  -0.175/-0.175/-0.150; settled probe 2.437/2.418/2.299. Added
  `[axis_twist_compensation]` (`z_compensations: -0.061, -0.042, 0.103`)
  to the dev printer's printer.cfg; afterwards the probe read
  2.375/2.340/2.421.
- First-layer check with both fixes (150 mm L, owner): "much better";
  still slightly more squish on the right. The owner needed -0.05 mm on
  the whole layer, so the dev printer's probe `z_offset` went from 2.580
  to 2.630 (Z_OFFSET_APPLY_PROBE, SAVE_CONFIG).
- **Five warm-up touches before every mesh** (`_SINDOH_MESH_WARMUP`): ten
  touches after a deploy read 2.464 2.449 2.444 2.438 2.437 2.435 ...
- **X/Y scale is right:** `dp200_xy_scale_150mm.gcode` (new in
  `gen_test_prints.py`) measured X 149.60, Y 149.40, widths 14.90 and
  9.90: PLA shrinkage, not a step error.
- New: `docs/dev_printer_testing.md` and the scripts it uses
  (`tools/drift_test.py`, `print_watch.py`, `probe_settle.py`,
  `klippy_switch.sh`, `klippy_build_chelper.sh`).

## 2026-11-14
- **`dp200-clean` tested on the dev printer** (owner present). Stage B
  (f01effd8) and stage C (0607ba28), each: Z/X/Y homing; drift test, 100
  zig-zags per speed (X: B -0.040 mm once at 30 mm/s then 0.000, C 0.000;
  Y: B 0.000, C -0.020 at 100 and 10 mm/s; no-move repeatability up to
  0.020); the 20 mm box with mesh and prime line, completed (421 s and
  417 s). Box B measured about 20.0 x 19.8 x 10 mm. klippy's
  `c_helper.so` was built on the printer for each stage.
- **Camera streamer: log and auto-restart** (`rc.dp200 webcam-loop`),
  after it died on the dev printer with no trace. Deployed there (rc.dp200
  9a605e09, old one kept as rc.dp200.bak-1114); a test kill was logged as
  exit 139 and the stream was back in 5 s. Temporary, until the cause is
  found (TODO 26a).
- **Wi-Fi: 2.4 GHz only** (`dp200_wifi.py` FREQS_24): every saved
  network gets `freq_list`/`scan_freq` for channels 1-14 and 5 GHz is left
  out of the scan list. The module (LG Innotek TWFM-M311D) has no usable
  5 GHz antenna. Deployed on the dev printer (1143a67e; .bak-1114 kept):
  no more 5 GHz attempts. It does not stop the AP's 91 s drops.
- **Wi-Fi fallback traced** (TODO 26): the main home access point
  drops the printer 91 s after each association (reason 34); the
  switch-back watchdog reads stale scan results. Not fixed.

## 2026-11-13
- **Fork branch `dp200-clean` built** (stepping session; emulator-tested
  only). A: 25 commits reshaped into 9, diff against 289952f9 empty. B:
  rebased onto upstream 29d4ec2d, no conflicts, kemu regression passes.
  C: 8 commits; `stepper.c`/`sched.c` carry generic hooks
  (HAVE_STEPPER_HW_PULSE, HAVE_STEPPER_HW_BURST, HAVE_IRQ_WAIT_TIMERS)
  instead of UPC `#if`s, test configs and reference docs added; step
  timing identical to B on 11 inputs. No sign-off lines.
- **Klipper fork tidied, one home per file.** Fork: `fast-stepping`
  deleted (fully contained in `sindoh-dp200`), `master` synced to upstream
  29d4ec2d, the printer configs removed from it (da0660ea, 289952f9). Port
  repo: the copies of `src/upc`, the host modules, the build configs,
  `install_port.sh`, `make_fork.sh` and `patches/` removed; builds check
  out the pinned fork (`klipper/FORK`, `get_fork.sh`); `tools/fork_check.sh`
  guards against drift; rules in `klipper/README.md`. The UPC load change's
  sched.c half was already in the fork (5194e292).
- **PROJECTS.md cut to status + decisions** (287 -> ~200 lines with a
  status table); the long version is PROJECTS_archive_2026-11-13.md.

## 2026-11-12
- **Docs reorganised:** TODO.md is open items only; STATUS.md, this
  changelog, docs/README.md (map + rules), nand_layout.md; history moved
  to docs/history/.
- **Motor fix in mtd0 (dev printer).** No holding torque on nandboot since
  11-09: GPIO bank 3 was left as U-Boot sets it. The mv61x0-upc driver now
  sets it at probe (motor repo 7dd0f21). Image `m1-nandboot-bank3`
  7eae8600: RAM-boot pass, written to mtd0 with the owner's OK, boots from
  NAND, X/Y hold and home (c2eb875).
- **Prime line moved to the front edge, Y 0** (61d219b). Probe map: the
  plate is flat to Y -2, edge at Y ~-3. Full test print passed.
- **Paused-print safety:** LOAD/UNLOAD/CLEAN never raise the bed while
  paused (d2565c7), home only X/Y and never Z (4e85d0a); Y homing moves off
  a pressed switch first (54a8e5b).
- **LOAD jam check** (encoder must keep moving), nozzle target restored
  after load/unload, new `EMPTY_BIN` (d2565c7). Empty-inlet test passed.
- **RESUME re-primes** after a load or a cooled nozzle; the idle timeout no
  longer drops the motors during a pause (ee7896e). Pause test passed:
  pause, unload, load, empty bin, resume, print finished.
- **PRINT_START "starting" state** (ad60eaa) so the screen shows
  "Starting print", not PRINT PAUSED.
- **Screen app** (6247365, f5113d1, 2831970, 494918a, bb965a6, 72bfe38,
  0cc6a77): HOME while paused, load running/error pages, EMPTY BIN page,
  custom MACROS page, starting-print checklist.
- **Wi-Fi 6 h soak passed** on C3 + 0028: 513 cycles, 103/103 downloads,
  3.2 % ping loss, no disconnect (c595cc1). Upstream submission of the 8782
  fix tabled by the owner (0b86b42).

## 2026-11-11
- **Two-CPU freeze FIXED by candidate 3** (every barrier `dsb sy`, patch
  0025, on top of the erratum-6011 IRQ window and clrex): first clean 10 h
  two-CPU NAND-root soak. C3 `a4e0cb33` written to mtd0 (b0c3a8c);
  maxcpus=1 gone.
- **Wi-Fi reload fixed:** unbind = FUNC_SHUTDOWN then USB reset (0027/0028,
  5d3d2c1, f8d890f); 0028 installed, 10/10 warm boots (e0e003b). Part C:
  the unread INIT_DONE was the boot failure; the probe is optional
  (6352e4c). Rule: never reset an 8782 whose last load failed.

## 2026-11-08 to 11-10
- The freeze hunt: hang tests nandps3/4, nanddrv, nanddrv2, nandupw;
  one-CPU default in mtd0 as a stopgap (1fd266d); candidate 1 alone fails
  (eb67b78). UPC load now visible in Mainsail's MCU panel (0b9e4d2).
- 11-09: no motion on nandboot found while mapping the front edge (23efdc9).

## 2026-11-06 to 11-07
- **End-goal stages 1-5 done on the dev printer:** mtd0 kernel area
  rewritten from our kernel, mtd6 revert from mtd5, then our kernel
  (errata build) in mtd0 and our UBIFS root in mtd6; NAND-only boot works.
- Back-to-stock popup and hold prompt in the screen app (e288896, 3433ac5).
- Work printer's failed print diagnosed: UPC_STEP_BATCH bug, fixed in fork
  8d4fb4d8. Payload 5f3336e1 built (no Wi-Fi networks in it).
- Hard hangs 1-11 on the NAND root recorded (kernel/nandboot_hang_analysis.md).

## 2026-11-01 to 11-04
- **USB installer:** Klipper on the stock root (mtd6) under the stock 3.2
  kernel; install, upgrade, cancel, remove tested (f20fcce, f5991c3).
- **Faster stepping:** UPC_STEP_BATCH is the default (050e233); cube
  20.0 / 19.9 / 20.3 mm.
- Plans reconciled 11-03: end-goal sequence approved, update and storage
  decisions (31d9916). Homing at stock speeds. Shutdown screen (851c330).

## 2026-10-29 to 10-31
- **Mainline 6.18 milestone:** Klipper, Moonraker, Mainsail and the webcam
  run from the Debian root (9ee9b8d); touch, RTC, Wi-Fi, Ethernet work.
- **NAND write path** in the mainline driver with the write guard
  (c156adf, 9d81790, bb876e5). Correction: mtd5 is the factory recovery
  set (8b20df2). Fast RAM boot from raw SD sectors (7a6217f).

## 2026-10-18 to 10-28
- First bring-up on the stock 3.2 kernel: UPC probe, Klipper firmware on
  both UPC cores, Debian chroot on microSD, first motion, heating and
  prints. Initial import 10-20 (ded3471).
- Touch screen app, Wi-Fi setup, bed level page, filament dryer, stock
  load/unload/clean routines as macros, levelling probe.
- 10-28: a part was crushed by Z homing; BED_CLEAR before every Z homing
  since (a762802).
- JTAG (no TAP found on CN3), SD boot and rescue card investigations.
