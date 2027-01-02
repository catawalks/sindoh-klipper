# Sindoh Klipper port - open items

**Open items only**, a few lines each. When an item is done: delete it
here and add a line to [docs/history/CHANGELOG.md](docs/history/CHANGELOG.md),
in the same commit as the work. No results, no test logs, no "installed
on" notes: those are changelog lines. Rules and the documentation map:
[docs/README.md](docs/README.md). State of the printers:
[docs/STATUS.md](docs/STATUS.md). Larger projects: [PROJECTS.md](PROJECTS.md).

The numbers are stable (other documents say "TODO 49"); a number that is
gone is done or dropped. Background for every item, with the results so
far, is in the list as it stood before the last cleanup:
[docs/history/TODO_archive_2026-12-05.md](docs/history/TODO_archive_2026-12-05.md)
(the one before: [TODO_archive_2026-11-12.md](docs/history/TODO_archive_2026-11-12.md)).

## Owner at a printer

Motion and heat need the owner at the printer and a fresh "bed empty".

### The all-models stick (needs a stick of 4 GB or more)

- **2X: started from the stick at power-on, 2027-01-01** (results:
  docs/usb_stick_all_models.md, "First run on the 2X"). Open there:
  a small print with each head (the stick is
  very slow at small writes: watch for pauses), pull the stick while idle
  and see the stop message, the update test (item 80). After it: put the
  remote shell stick back as it was (backup:
  `usb_stick_backups\1x_test_stick_20270101`).
- **Then the 1X:** set its hook to a stock boot first (POWER -> SINDOH on
  our screen), power on with the stick in: our screen, Mainsail, the
  printer's folder on partition 4, homing and a small print; pull the
  stick while idle; afterward nothing new on the printer.
  The stick's firmware is the fork pin build (`e3034b25d`, one pair
  for all 6270 models). Both printers run it since 2026-12-08 (Klipper
  ready, sensors and engine registers right), **but neither has moved
  or heated with it: the first homing and print on each is also this
  firmware's motion test.** Back to the old files if needed:
  `stage/fw/*.bin.c9887565` (1X), `*.bin.ad46d90c` (2X).
- A stock DP200 is needed for the DP200 side: the dev DP200 boots our
  kernel and has no stock root, the work printer has our system
  installed. Decided 2026-12-09 (owner): the dev DP200 is not reverted
  for this. The DP200 side (and the 3DWOX 1's register read under a
  stock program) is tested if the dev DP200 is ever back on stock for
  another reason; until then it is up to testers' reports.

### 2X

- **Print tests.** Done: a two-color collar from the SD card (2026-12-03,
  72 tool changes, head placement fine with no offset stored, but each
  leaving head left a blob); four small spacers from the stick
  (2027-01-01, two per head, 27 changes with a prime tower): the machine
  ran without a fault, **the parts are a failure** (owner's photos). Head
  1's (green) have gaps between the layers, thick strings and blobs; head
  2's (yellow) are closed, with hairs and seam spikes; both brims are
  rough on top.
  **Cause found 2027-01-01: the parts are far too tall** (the owner
  measured the next four, all yellow: 7.7 to 7.8 mm instead of 4.80; the
  photos show the first four the same). The Z motor slips one electrical
  cycle on the way up of every 0.2 mm lift, because corner speed 14
  (since 2026-12-11) lets Z start at speed out of the sideways move. See
  the table in [hardware_notes.md](docs/hardware_notes.md), "Z slips on
  lifts". The gaps are explained by it; moisture was never shown.
  **Fixed the same day, owner's OK:** corner speed 5, `max_z_accel` 50,
  lifts at 2 mm/s in the slicer profiles. On the 2X the same 112 lifts
  lose nothing now, also at accel 300 and 800. **Confirmed on
  a part:** four yellow ones printed again the same evening, about 4.8 mm
  (owner). Then two per head again with the prime tower
  (`spacers_2x2_both_heads_v2.gcode`, 27 changes, no error): green is
  **much better than before, a bit of stringing is left**, yellow comes
  out much better than green (owner). The owner is fairly certain the
  rest is the green filament (damp, or the maker's), not the machine; a
  dried or another spool in head 1 would show it. The stick's other
  slot and every image up to 2027.01.04 still carry 14 and 100, so
  GO BACK or an update to one of them brings the fault back. 2027.01.05
  has the fix (built 2027-01-02, checked on the PC; to be installed on
  the 2X with the owner. GO BACK then leads to 2027.01.03, which the 2X
  runs now with the fix put in by hand).
  **First layer:** both brims are rough on top, and the collar's first
  layer was "probably a little too close" too (owner), at the same
  `position_endstop` 1.345. Judge it again once the height is right.
- **Exhaust fans after a print:** they should stop about 10 s after the
  bed has gone down (fix of 2026-12-04; only the run-on was checked).
- **Head 1: the first load stalls** (silk PLA, 2026-11-30): try regular
  PLA, maybe open the feeder. Then change the unload's "until the bay
  switch releases" stretch, which cannot work on this head (use the bay
  encoder going quiet); check the 1X's unload the same way first.
- **Pressure release cams:** read each cam sensor, then one `CAM_HOME`
  per head with a hot nozzle, watching whether the filament moves too.
  Then decide where stock's call goes in our load (stock: load, unload,
  print start, manual cleaning). Not installed on the 1X yet.
- 66. **Control fan:** stock runs fan 13 on `pwm14` at 100 %; our config
  does not drive it. Switch `pwm14` on and listen; add it if a fan runs.
- **Stock's filament guide prints** (local `2x_files/example/`,
  Sindoh's, never published) are sliced for stock and do not run on our
  config: decide whether to offer a re-sliced guide.

### 1X

- 51. **First layer over the whole bed** (`x1_xy_scale_150mm.gcode`,
  the bed's bow), after 52.
- 52. **Z zero:** paper test at the bed center, then
  `x1_first_layer.gcode`. Z zero rests on one paper test so far.
- 56. **Runout sensor** during a print; a held-back filament for the
  jam check (its window values are estimates).
- 59. Z and the extruder at their limits (12 and 86 mm/s).
- 68b. A real print without and one with an exhaust value from the
  slicer.
- 71. Each filament sensor's pressed level against the printer (also on
  the 2X); one unload with the new macro, one with a soft material
  (50 mm run-on).
- **Power button** (44): a hold with CANCEL, and a hold during a print
  (must be the emergency stop).
- **Print settings:** Sindoh's "Normal" values (retract 6 mm, 40 mm/s,
  travel 130, `max_accel` 2500) are not printed with yet; then tune
  toward 60 mm/s. `PRIME_LINE` was never drawn (`prime_y` 1.0).
- 73. **Z lifts on the 1X:** corner speed is back to 5 and `max_z_accel`
  to 50 since 2027-01-01 (14 made the 2X's Z slip; hardware_notes.md,
  "Z slips on lifts"), in its files, active from the next Klipper
  restart. With the owner, bed empty: `tools/z_lift_test.py` once.
- 74. **Tilt correction, first run** (with the owner: it moves and
  heats). `PRINT_START` now touches the three notches before every
  print (bed at temperature, nozzle 150 C, wiped, no scrub) and
  `bed_tilt` follows the plane, zero at the bed center. Checked without
  motion only. To see: the touches from a print start (a dirty nozzle
  that does not make contact ends the start with a probe error), the
  "Bed tilt followed" line, then a first layer at the corners. Switches
  in `_LEVEL`: `tilt` 0 = off, `at_start` 0 = use the last `BED_LEVEL`.
  **2X: not before a print since 2027-01-01** (owner; see 82; stock's
  database has it off there): `variable_at_start: 1` under
  `[gcode_macro _LEVEL]` in its printer.cfg switches it on. Head 1
  measures, also when only head 2 prints (nozzle 1 is heated to 150 C
  for it, then switched off). **First run on the 2X in a print start,
  2027-01-01: works** (front left -0.03, front right -0.17 mm; one touch
  there was repeated by itself). Still to see: a first layer at the
  corners; on the 1X the first run
  with the owner.
- 82. **The touch before a print is not reliable on the 2X**
  (2027-01-01: "No trigger on probe after full movement" at the back
  notch in two of three print starts; the nozzle goes 1.3 mm past the
  expected touch). The second time nozzle 1 had just been purged and
  wiped at 200 C, so a dirty tip is not the explanation. **Owner's
  finding:** the contact runs through the removable magnetic bed plate
  to the bed under it, and the two do not always connect. The sensor
  input itself answers (open with its power on, nothing touching).
  Stock has active leveling off in the 2X database we hold, on in the
  1X's. Done, owner's OK: `at_start` 0 is the 2X's default;
  `BED_LEVEL` and the switch stay. Later, in our fork: a touch that fails
  lifts off, tries again and then lets the print start without the tilt
  (stock: clean, touch again, error 323), which a macro cannot do. The
  hot wipe (1X and 2X, not run on a printer) stays useful.
- 75. **A long pause and the layer after it** (owner's question
  2026-12-11; research in CHANGELOG). Ours already keeps the bed on,
  switches the nozzle off after 10 min, and reheats and re-primes on
  RESUME. **The bed now stays on for 8 h of pause** (owner
  2026-12-12; was 4 h; all four model configs, running on the 1X and
  2X, the dev DP200 and the 7X get it with their next config). Still
  open, owner's decision: the
  first minutes after a long pause 10 C hotter and at half speed. The
  hot pass over the old layer without extruding has no evidence for it
  and would need a pull test of two parts to justify.
- 76. **DP201 open filament: waiting for a DP201 owner's run.**
  `sindoh` repo, `DP201_Open_Filament/`: a stick file that sets a listed
  Q ID and the service switch, turns the cloud setting off and clears a
  value left by the 2017 "_open" firmware (added 2026-12-30: without it
  such a printer stays stuck), and one that undoes it. PC-tested only.
  To hear back: does OPEN MATERIAL appear in the settings, does a load
  and a print work, is the cartridge lever in the way. The work DP200's
  database (the read script on the stick) is a second sample for the
  service switch: on the dev printer it was set in a step of its own,
  neither by the Q nor by an update.
- 78. **Dev DP200's Wi-Fi loss: watch for the next one.** Since
  2026-12-30 `dp200-wifi-watch.sh` logs every loss, saves a log set with
  the kernel log and reloads the driver when that is safe; the WiFi page
  says when the printer must be switched off. If it happens again: read
  the saved set (`logs_*_wifi.tgz`, in Mainsail's log list) before
  anything else; what made the module hang is not known. Owner: the
  6-wire cable at the lower left of the mainboard (6-pin plug near the
  USB sockets): does it go to the Wi-Fi card, and where do the wires go
  that are not power or USB data? A reset wire would be the only way to
  recover a hung module without switching off.
- 77. **Model survey v1.4.** (a) Mask USB serial numbers: the kernel log
  part prints the stick's own serial number in full, against the
  survey's README (seen in the first 3DWOX 1 report). (b) Read stock's
  live motor current outputs on the 88PA6170 (PWM blocks 27, 29, 30, 31):
  the one value the 3DWOX 1's stick start needs that no report has.
  (c) An md5 of the motion program in `/` (only `/app` has them now).
- 80. **Stick updates: first run on a printer** (built 2027-01-01,
  docs/usb_stick_all_models.md, "Updating a stick"): on the 2X, installing
  a second version from a file, the restart and the good mark work
  (2027-01-01). Open: GO BACK; one that cannot start, to see the fallback
  after three starts.
  Before publishing: the owner's OK for a release and for the entry in
  `install/x1/usb/stick_latest.json`.
- 81. **The stick must work well on a cheap USB stick** (owner,
  2027-01-01: people will use what they have; the test stick is a
  giveaway). Measured on it: about 5 s per synced small write, and a
  wrong piece now and then when reading, without an error. Done: updates
  re-read, the first-start growth writes 14 MB instead of 200. Open:
  (a) Moonraker's new database took 3 minutes of the first start: ship an
  empty one or make it sync less; (b) does a print pause while something
  is saved (the first, 14 minutes: no pause; watch a long one); (c) a print file read wrong once
  would print wrong: check it when it is uploaded and read it from
  memory; (d) is it the stick or the 2X's USB side: read the same stick
  on another computer.
- 79. **3DWOX 1 owner with a working stock printer** (TMC2224 board,
  `RODUP_200730_4`; catawalks/sindoh-model-survey#1): owner to decide on
  a reply, and whether to ask for a test of the run-from-USB stick.
- 70. **Y is 0.19 mm off stock's** (trip at 5.31, rest at -0.19; ours
  5.5 and 0). Proposed: `position_endstop: 5.31` plus the unit's
  `HomeYOffset`. Owner's decision, then a homing check.

### All three (1X, 2X, DP200)

- **Filament guide option, first runs:** `FILAMENT_GUIDE FITTED=1`, one
  load, a print that runs out (or cut the filament at the port) and
  pauses, an unload; then `FITTED=0` and one unload (the fixed length
  must bring the end out of the port; 550 mm is unchecked on the 2X).
  The DP200's comes with the next payload.

### Dev DP200

- **Encoder watch in LOAD and UNLOAD:** one load and one unload that
  must pass; one unload with nothing loaded that must stop with the
  message.
- 2. Load jam, filament held back mid-load (optional).
- 3. **Screen app's load error pages** (after TRY AGAIN; the plain page
  for homing errors) have not seen a real error yet.
- 4. **Screen features never used on hardware:** the Z HEIGHT, PID TUNE
  and SAVE Z OFFSET wizards; WiFi -> SAVED (PREFER / FORGET); adding and
  running an own macro from the MACROS page.
- 5. Touch screen INPUT SHAPING page (needs the accelerometer).
- 6. Dryer leftovers: STOP DRYING, PRINT_START during drying, FORCE=1
  above the 70 C sheet limit.
- 8. Ethernet recovery after a switch outage (`dp200-netd.sh`; pull the
  cable or power the switch off).
- 10. **PRINT_START to the end and a short print** on the current
  firmware (`pause_test_box_20mm.gcode`); then that firmware can go
  into the release payload (49).
- 11. Phantom presses: watch `/var/log/dp200_screen.log` for a
  `button:` line with "held 0.00 s" and no "touch bounce ignored".
- 16. **Homing clearance:** G28 with Z homed, and with the bed at the
  bottom. DP200 only so far; the 1X not yet.
- 68a. Stock sets `pwm3` (FAN_EX), which our config does not define:
  switch it on and listen.

### Work printer (another site; the owner carries the stick)

- **Upgrade to test payload `f190c61f`** (on the stick since
  2026-12-29, in `_update_rodin`; repacked on the PC from `ea217a89`
  at port `4f519f1`: screen, Wi-Fi and start scripts, macros with the
  filament guide option and the 8 h pause, Mainsail's printer name;
  same firmware and Debian root). Its Klipper, firmware and shipped
  config reached "ready" on the dev DP200 (2026-12-30, no motion) and
  its screen code passed all seven screen tests there; its start scripts
  run only on the stock kernel, so they are new on the work printer. The
  stick keeps
  `ea217a89` in `_update_rodin_KlipperInstall_ea217a89` as the way
  back. After the upgrade: home it, a load and an unload, Wi-Fi, the
  screen pages. Check `dp200_machine.cfg` (motor currents from its own
  database).
- The same plug first runs `unmistakable_a_read_open_material.she`
  (`tools/`): it saves `open_material_flags_<date>.txt` at the top of
  the stick, read only (TODO 76).
- A cancelled install with the current installer (the "Cancelled" box
  must not come back).
- The remover with a storage card or stick in (its G-code must survive).
- Shutdown from Mainsail on stock 3.2, and the menu click itself (48).
- 9. **No `[axis_twist_compensation]`:** if wide first layers are uneven
  left to right, do the comparison in docs/dev_printer_testing.md there
  (29).

## Printer tuning (DP200, test prints with the owner)

- **Resume quality:** straggler lines at the resume layer after a
  load. Tune `reprime_len` (30 mm) if needed.
- 12. **Print speed** (facts so far: docs/input_shaping.md; max flow
  14 mm3/s, slicer 12; `max_accel` 2500 on the dev printer, 1500
  shipped). Left: prints at the higher speeds; re-tune pressure advance
  and check part cooling (12c); a slicer profile with the result, then
  the payload (12d). The X ripple comes from the loose head mount, not
  a resonance: a new carriage mount is a future project.
- 14. **Retraction test** (two towers; the fast Benchy strung at 4 mm /
  35 mm/s), maybe a temperature tower; recheck pressure advance (0.30)
  with dry filament.
- 15. **Mesh front limit at Y 5:** a first layer printed at the front
  of the bed, before the next payload carries it to the work printer.
- 17. Optional: a 6-7 mm/s Z lift test.
- 18. **Benchy: damaged port stern corner** (not the seam, not the
  G-code). Note the part fan's direction; print four towers in the bed
  corners or the Benchy turned 180 degrees to see whether the damage
  follows the bed side or the model side.
- 28a. **Mesh reference drift** (mesh discarded once in five prints):
  measure which helps, more warm-up touches (`variable_warmup`, now 5)
  or a soak after the bed reaches temperature.
- 29. **Probe's false left-right slope** (fixed on the dev printer with
  `[axis_twist_compensation]`). Left: the right value may need +0.02;
  redo the uncertain center value; check a second row (Y 150); the work
  printer needs its own values or ships without; a screen wizard.

## Agent (no owner needed)

### Current project: the all-models stick

- **One run-from-USB stick for all models** (PROJECTS #13, started
  2026-12-08; [docs/usb_stick_all_models.md](docs/usb_stick_all_models.md)).
  The image of 2026-12-30 is built and passes its offline checks. Agent, open:
  The two start scripts pass their PC tests against stand-ins for the
  printer (`install/x1/usb/test_usb_start.sh` with the image, growth
  of partition 4 included; `install/usb/test_portable_start.sh`).
  (b) the 3DWOX 1: written 2026-12-08 with its full config (owner's
  decision), in the image, PC-tested, not run on a 3DWOX 1. The board
  is told two ways that must agree, both read from the stock program
  only (docs/model_intake_results.md, "Read later"): the board-select
  pin (high = A4982, low = TMC2224) and stock's live X, Y, E current
  counts (all at 99 = TMC2224). The pin is confirmed low on a TMC2224
  printer (2026-12-30). Still to try: the register read under
  a stock program (a stock DP200 will do), and the whole start on a
  3DWOX 1 (possible tester: item 79; Fredrik Gustafsson has not
  answered since 2026-11-20, so nothing may depend on telling him).
  What a 3DWOX 1 owner must
  know is in the config files and the stick's README. Stock's Z
  current switching (0 while the bed is lowered outside a print, a
  fixed 30 after; the DP200's stock program does the same): the
  TMC2224 file holds Z at 30 (was 99) with Z speeds at stock's 2 mm/s
  cap for that board, not run on a 3DWOX 1; the drop to 0 is in none
  of our configs, and the DP200 and A4982 configs hold the stored Z
  value where stock holds 30 (the same on every database we hold;
  docs/model_intake_results.md, "Read later");
  (c) growing partition 4 on a DP200 or 3DWOX 1: written 2026-12-11
  (table step with stock's `fdisk`, file system step with our armel
  system's tools through `chroot`), PC-tested, not run on a printer;
  (e) "install to this printer" from the running stick;
  (f) one system for every model: done 2026-12-11 (the armel root
  started the 1X and its programs ran on the 2X; image rebuilt with
  three partitions). Not done: a print or a move from that system on
  a 1X or 2X; that comes with the first stick runs.
  With the owner and a stick (4 GB or more): see "Owner at a printer".

### Models and intake (PROJECTS #6 and #14)

- **Blocked, no firmware to read** (off the list until that changes):
  the **30X** (encrypted; needs a unit's `/app/crypto_key.dat`), the
  **"Myron" boards** (`M_P_r1`, `M_H_r1`; device trees only), the
  **F1 ECO** (`3DF1ECOKQ`; nothing of its own in any package).
- 64. **7X/5X:** its stick is the all-models image now (look-only start unless
  `KLIPPER_FULL.txt`): find a tester. (The intake tool feedback is done,
  2026-12-30.)
- 59. **Command probe:** the bit-to-pad rule of the UPC input register
  stays fitted (five lines; the device tree does not name it and we
  hold no 88PA6270 documentation). Left on the 7X: its filtering block
  (two parts) and its axis factors (eight doubles in
  `machine_Constraints`, FM command 54) are not loaded in the probe:
  they need a 7X's database, which we do not have.
- 62. **1X Z against stock: one owner decision left.** Stock's database is not
  a safe source for the Z switch height: `HomeZOffset` is the result of the
  last stock leveling and is wrong once the bed height changes (0.43 mm on the
  2X, which would put Z 0 inside the bed). Numbers:
  docs/model_intake_results.md, "Stock's ready height and print surface".
  Proposed: the paper test stays and `x1_machine_cfg.sh` does not write
  `position_endstop`. Owner to agree, then delete this item.
- 67. **2X outputs found by the probe and not defined:** latch
  solenoids `pwm18` and `pwm8`. Read 2026-12-11: stock switches both
  together, on for a cartridge lock release and off for a lock, sleep
  and clean-up, and off by itself after 30 s
  (docs/model_intake_results.md). Left: a `[output_pin]` pair and a
  release macro in the 2X config, which energize hardware: with the
  owner.
- 67b. **2X driver set-up, first run:** `x1_tmc.py` has the 2X table
  (2026-12-11; `check` passes on the dev 2X). `setup` has never run
  on a 2X: first run with a 2X cold start, with the owner. Whether
  the microstep pins float there without stock is not known (the tool
  sets microsteps by register either way). The eMMC board
  (`Prime_r2`): its select lines are untried and `setup` refuses.
- 69. **Readers:** the factory test, FM commands 63 and 64, the move planner
  and the M codes are read (results page). Not read: FM commands 18, 23, 24 and
  37 of the factory test; the 2X's own M104, M106, M107, M109 and M135
  handlers; when the DP200's bed cut at 110 C acts. Left in the command probe:
  fixed command numbers in `--enable-table`, `--currents` and `--adc` (wrong on
  the 7X, whose enable command is IO 200); per-head filament runs on the 7X,
  which need both core programs in one emulator.
- 45. **3DWOX 1: Fredrik's changes to `dp200_printer.cfg`**, gone
  through 2026-12-11 (his repository `klipper-sindoh`, commit
  `80445b1`, the only one that changes the shared file):
  - `max_accel` 1500 to 3000, his reason "stock ramps its X/Y homing
    seek at about 4500 mm/s2". Not taken: that is a homing ramp, not a
    print setting; on the dev DP200 the measured shapers allow 1500
    (`2hump_ei`) to 2900 at most (docs/input_shaping.md), and his own
    3DWOX 1 file runs 500.
  - Z `second_homing_speed` 2 to 0.5 ("stock backs off at 0.39 mm/s") with
    `homing_retract_dist` 2. The retract is in ours already. Read in the
    DP200's own program (2026-12-29): stock has no second approach, but it sets
    Z where the switch releases, backing off at 0.39 mm/s, so 0.5 is close to
    stock's measuring speed. Ours at 2 mm/s is faster by about 3 s, and in use.
    Owner's call, then a homing check. Also open: a noted check that the 2 mm
    retract frees the switch (`homing_retract_dist` CHECK in
    `dp200_printer.cfg`; the reason for 5 was the work printer's switch).
  - The step pulse comment: wording only (how to check with
    `UPC_STEP_STATS`); ours says the same in two lines. Nothing to do.
  His repository has no license file, and he does not answer, so the
  values taken from it stay credited as they are
  (`3dwox1_printer.cfg` header). Install plan:
  [docs/3dwox1_install_plan.md](docs/3dwox1_install_plan.md).
- **DP201 / DP203** model files and installer paths are built and
  untested: need an owner of one. A dev printer that gets a new
  `dp200_macros.cfg` needs `dp200_model.cfg` beside it.
- 38. **One installer for every model** (the installer writes a
  printer's NAND, the run-from-USB stick does not). Done for the stick
  (2026-12-08/11): `RODUP_` with AES packing, the driver board told
  from the pin and stock's currents, the motor currents per printer.
  Left for an install to NAND, and not to be shipped untried: accept
  `RODUP_` in `unmistakable_klipper_install.sh` (it refuses it by
  name today); set a TMC2224 up as stock does at a boot without stock
  (`/dev/ttyS2`, the 1X's `x1_tmc.py` adapted: the plan is in
  docs/3dwox1_install_plan.md); more
  stock values per printer (PID gains, leveling positions). Waits for
  a 3DWOX 1 tester (item 79).
  `MESH_ADAPTIVE` and `PRINT_START MESH=0` never ran on a printer.
- 1X paper work: the stepper engine clock against the timer; the drivers'
  microstep pins. Bed `max_temp` 100 (1X and 2X) is below what stock allows:
  its slicer goes to 110 C, its error comes above 120 C while heating. 115
  would fit; owner's decision, needed only for bed targets of 101 to 110 C.
- **1X install leftovers**
  ([docs/1x_install_plan.md](docs/1x_install_plan.md)): the install,
  uninstall and update sticks are written and PC-tested, none has run on a
  1X. First runs with the owner at the printer, serial cable connected, bed
  empty: (1) update, go back with the same stick; (2) uninstall with the
  stick taken out at the second question, then the install stick, which
  only puts the start file back; (3) copy the root and
  `/userdata/klipper/ssh` to the PC, uninstall everything, install from the
  stick, put the SSH key back (the archive holds none), compare
  `x1_machine.cfg`, home, heat. Look at in (1): is a stick noticed while our
  system runs from a cold start? It is one of the ways back to Sindoh.
  The stick folders and the firmware set of fork `7d2202c22` are on the PC
  (`1x_usb_build\sticks_20261230`, not in git). An archive for other people:
  build it with `--stock` and `--private`. `build_root_1x.sh` now copies the
  three network scripts; not run since that change. Owner's decisions: may a
  stick install turn on the cold start at once (as now), and may the archive
  go to others (it is made from a cleaned copy of the owner's root).
- **2X:** what starts our system at power-on (it runs from the card's
  partition 4 by a takeover until the next power cycle); the serial
  boot capture. Plan and open points:
  [docs/2x_port_plan.md](docs/2x_port_plan.md).

### Screen app (44; [docs/touchscreen.md](docs/touchscreen.md))

- **Test suite:** runs on the PC for every model (`sh
  install/display/run_tests.sh` in WSL, under 20 s). Open: put the new screen
  app on the 1X when it is on, and look at the changed pages: PID TUNE on the
  2X (SAVE below BED), NETWORK after a cold start, GUIDE on FILAMENT.
- 65. **Print time on the screen:** fixed in the code 2026-12-08; on
  the 1X and 2X since 2026-12-09 and the dev DP200 since 2026-12-11
  (the test passes against the deployed file on each; no print has
  run with it). The screen's "left" was time printed over a raw
  progress (the slicer's whole-percent M73, or the file position with
  the header and thumbnails counted in), so it jumped and stood half
  an hour under Mainsail's 3:17 to 3:22. It is now Mainsail's own
  arithmetic (position within the G-code body and filament used, from
  Moonraker's file metadata; `job_times`, `test_dp200_job_times.py`),
  and the line names both numbers: "12%  29m printed  3h 17m left".
  **Open: the owner compares the screen with Mainsail's "Estimate"
  during a print** on the 1X or 2X.
- Still coded in the app instead of config macros: filament presets
  and temperatures, the 1X sensor names, the cool-down list, which
  pages are off on the 1X. Move them when those pages are next touched.
- **Lamp wake waits behind the G-code queue.** Idea: a small fork
  module that switches an output at once. To decide with the owner.
- The lamp fix (run `SCREEN_TIMEOUT` again after a Klipper restart) is
  tested on the 1X only.
- 1X updater: Mainsail lists the Klipper checkout as invalid; never use
  its "recover" there.
- 47. **Time zone on our kernel:** stock keeps one (`karas.db`
  `CONF_SYSTEM.TimeZone`, row 4, mapped to a zone file name by
  `RECD_TIMEZONE.ZoneInfo`; its `/etc/date_check.sh` links
  `/etc/localtime` from it). A root that ever ran under the stock
  kernel has it: `dp200-start.sh` copies stock's `/etc/localtime` in
  at every start. Open: the end-goal installer (stage 6) writes the
  root from the payload and must do the same once (zone name into
  `etc/dp200/timezone`, link `/etc/localtime`).
- 42. **Speaker (1X/2X):** use it (print done, errors, runout), set
  the volume. The owner to say how the tune and voice sound.
- 13. **Beeper (DP200):** a stock DP200's pitch is unmeasured; M300 on
  the vendor kernel is unchecked (the work printer's beeper is
  faulty). Optional: tones (`M300 S<Hz>`) need the firmware to take
  the period from Klipper's cycle time.

### Release and payload

- 49. **Next stick release, v0.1.2.** Test payloads are in the release folder
  on the PC (`kernel/out/release/v0.1.2`; newest
  `26c50d2c`, build `e899f22`, not run anywhere yet; on the owner's stick:
  `f190c61f`).
  Before a release: the work-printer checks above, item 10, final release notes
  (the draft's build, md5 and open issues are placeholders). Checklist:
  [docs/release_checklist.md](docs/release_checklist.md).
- 40. **Room for G-code:** uploads that do not fit are refused with a reason
  (`install/moonraker/dp200_storage.py`,
  [docs/usb_installer.md](docs/usb_installer.md) "Room for G-code"); tried on
  the dev DP200 2026-12-30: 70 MB stored, one that does not fit refused, a
  canceled one cleaned up. Open:
  - at the printer: an upload during a print; Mainsail's pop-up on the files
    page; saving `printer.cfg` and uploading with a card pulled (stick install
    only);
  - **the flash writes slowly under our kernel**: cause found and fix built
    2026-12-30 (sindoh-kernel patch 0029), not run yet. The driver's wait
    after each 2 KB page slept until the next 10 ms timer tick, so at most
    100 pages/s (0.18 MB/s of random data, about 0.5 MB/s of G-code). It now
    waits for the controller's interrupt, as Sindoh's driver does. The
    test image `m1-nandboot-nandprog.uimg` (`1124276b`) is in the dev
    DP200's card gap. Next, with the serial cable on the DP200:
    `sd_raw_boot.sh` with that image, then `nand_prog_speed.py` on the
    printer (old and new wait in turn: speed, md5, missed interrupts), a
    remount check and a soak; mtd0 only with the owner's OK. Until then, do
    not delete big files during a print (the screen's STOP goes through
    Moonraker);
  - our mainline root does not mount a card or stick for G-code;
  - optional: a screen page to delete the files longest not used, with a
    confirmation; the component on the 1X and 2X. Owner: is a 15 MB reserve
    right?
- 48. **Power off on our kernel:** the fix that stops the hang watchdog
  on halt (sindoh-kernel `522c6c9`) is in the test image of item 40
  (`1124276b`): RAM-boot it, test Shutdown, before any mtd0 write
  (owner's OK).
- 28. First real root or payload build that takes Klipper from the
  fork (`klipper/get_fork.sh`); 50: a
  `make_payload.sh` build on the card root, with its SSH key refusal.
- 28c. `UPC_STEP_ARM` (fork, default off): turn on only if the speed
  work (12) shows the step firmware is the limit.
- 43. **Rename the fork branch** `sindoh-dp200` to `sindoh-upc`
  (touches `klipper/FORK`, `tools/fork_*.sh`, `klippy_*.sh`,
  `payload_prep.sh`, the READMEs, the release checklist; keep the old
  name on GitHub until no released installer needs it).
- 39. Optional: move the kernel/NAND/U-Boot test scripts from `tools/`
  to sindoh-kernel ([tools/README.md](tools/README.md) lists them).

- 72. **Logs in RAM, leftovers** (done 2026-12-07 for the mainline
  root: `init.mainline` mounts a 16 MB tmpfs on `/var/log` and on
  `printer_data/logs` when the root is the NAND; the stock-kernel stick
  install already did that. `rc.dp200` now packs a set to
  `/var/lib/dp200/saved_logs` at every stop and when Klipper goes to
  shutdown or error, newest 5 kept, copied back into the logs folder at
  start so the web UI lists them; tested on the dev DP200.) Open:
  (a) a power cut or a freeze loses the logs since the last saved set:
  accepted by the owner (2026-12-08) while no mainline crash is being
  chased; to get logs on the flash again for a crash hunt, take the
  tmpfs block out of `init.mainline` (or restore
  `/etc/dp200/init.mainline.before_ramlog` on the dev DP200) and reboot;
  (c) the work printer gets the saving and the pruning (above 75 %
  full the oldest idle file goes, 2026-12-08) with the next payload;
  (d) the old log files on the dev DP200's flash under the two mounts
  (about 5 MB) are still there;
  (e) the 1X and 2X (internal storage, SD card) log to their storage:
  not changed.

### End-goal install ([docs/end_goal_install_plan.md](docs/end_goal_install_plan.md); stages 1-5 done)

- 34. **Stage 6:** installer v2 (USB stick under stock 3.2 writes mtd6,
  then mtd0). Needs the owner's OK per stage.
- 35. **Stage 7:** the full Sindoh-stick revert cycle and the
  broken-root prompt on hardware.
- 36. **Stage 8:** the work printer. 37. **Stage 9:** release checklist.
- 24. **Initramfs:** its own log, the closed mtd6 write window and the refusal
  of a stock root are written and tested on the PC (sindoh-kernel `56a220e`).
  Open: it is in the test image of item 40 (`1124276b`); RAM-boot it,
  before stage 6.

### Wi-Fi and network

- 26. **Band steering can lock onto a printer** (dev DP200, drops every
  91 s; gone since the access point's restart on 2026-12-06:
  [docs/wifi.md](docs/wifi.md), "The 91 s drops"). The access point
  kept a record of the DP200's address as a 5 GHz station and kicked
  it for not moving; no driver or wpa_supplicant setting changed that,
  a never-seen address was left alone, and stock on the 1X/2X is
  dual-band too. Open: (a) watch whether it comes back on the dev
  DP200 (disconnects in `dmesg`); (b) what creates the record is not
  known, so users can hit it (a troubleshooting line is in the draft
  release notes since 2026-12-30), and,
  untested, a "reject" answer to the steering request instead of
  wpa_supplicant's "accept" (needs a patched wpa_supplicant).
- 26b. **Watchdog's return to the preferred network:** fixed in the
  code 2026-12-08 (it scans before looking, only while a higher saved
  network exists; `test_dp200_wifi_watchdog.py`). On the 1X and 2X since 2026-12-09
  and the dev DP200 since 2026-12-11 (deployed with the screen app,
  which calls it); its return from a back-up network has not been seen
  on a printer.
- 27. Upstream submission of the 8782 fix: tabled by the owner
  (2026-11-12); patch and cover letter are on the build box.
- **2X can join 5 GHz** (owner 2026-12-05: it was on the 5 GHz network,
  hence -71 dBm; on 2.4 GHz it reads -18). No antenna is attached to
  the Wi-Fi card on the DP200, 1X or 2X (owner, 12-08), so 5 GHz is
  weak on all of them. Its Wi-Fi is joined by Sindoh's program before our
  takeover, so our 2.4 GHz limit (`dp200_wifi.py`) does not apply
  when it is started by hand. Started from the stick, our network side
  runs on the 2X as on the 1X (it takes the saved networks from
  Sindoh's database: 3 usable ones on the owner's 2X, 1 on the 1X,
  counted 12-08) and applies the limit: check on the first stick start.
- The 2X's Ethernet port shows no link (seen 2026-12-03): cable or
  port, not looked at.

### Input shaper sensor

- 19. **Sensor setup as part of the install:** the board's fixed name
  (`/dev/klipper_adxl`, `dp200-netd.sh`) is written and PC-tested
  (2026-12-30): check it once with the sensor plugged in, also after a
  replug. Left: numpy for the NAND root (`setup_numpy.sh` needs apt and
  about 25 MB); the stock-kernel path is untested with a sensor.

### Shelved (owner's decision; not to be picked up unasked)

- 46. Ramp down after a home sensor trips, as stock does (2026-11-22:
  too far from upstream Klipper to carry alone).
- The R4 core cannot give a real power-button press signal without a
  hardware change (sindoh `docs/1x_r4.md`).
