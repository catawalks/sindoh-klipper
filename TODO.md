# DP200 Klipper port - open items

**Open items only.** When an item is done: delete it here and add a line to
[docs/history/CHANGELOG.md](docs/history/CHANGELOG.md), in the same commit
as the work. No test logs here. Rules and the documentation map:
[docs/README.md](docs/README.md). Current state of the printers:
[docs/STATUS.md](docs/STATUS.md). Larger projects: [PROJECTS.md](PROJECTS.md).
The list as it stood before 2026-11-12, with all results:
[docs/history/TODO_archive_2026-11-12.md](docs/history/TODO_archive_2026-11-12.md).

## Owner at a printer

- **2X: first prints with the print macros and the slicer profile**
  (owner 2026-12-02 asked for 2X slicer profiles; the 2X had no
  PRINT_START until then). `x2_printer.cfg` now has PRINT_START (both
  heads or one: each head in use is heated, purged and wiped at its own
  bin, the first one is primed), PRIME_LINE, PRINT_END, PAUSE, RESUME
  (re-primes the active head), CANCEL_PRINT, a pause-aware idle timeout,
  and BED_CLEAR starting a waiting print. Rebuilt the same day on
  stock's 2X print flow (the 2X intake runs' "Print flow" and "Pause,
  resume, cancel"; the first version had copied the 7X's start): only
  the first head is cleaned at the start, the other is primed at its
  first tool change; pause = retract, bed down 5 mm, both heads over
  their bins, part fans off; resume always purges and wipes the active
  head first; end and cancel = retract 15 mm, both heads to their walls,
  Y 0, the bed down by stock's rule (Z <= 110 -> 130, <= 280 -> +15,
  else the bottom). PRIME_LINE is ours (stock has none, as on the 1X).
  Batch-checked (two-head start, tool changes both ways, pause/resume,
  end, cancel, head 2 alone) and **loaded on the 2X 2026-12-02** (file
  before the first version: `x2_printer.cfg.before_print`); **not run**. Profile: `install/slicer/2X_Klipper_PrusaSlicer.ini`.
  With the owner: a one-head print on each head, then a two-color one
  (watch the first tool change: prime, wipe, offsets); PRIME_LINE's
  `prime_y` on the sheet. **First two-color print 2026-12-03:** tool
  changes and head placement fine; each leaving head left a blob (no
  retraction before the change). The profile now retracts 10 mm before
  a change: re-import it and check the blobs are gone and the returning
  head starts its line cleanly (adjust the 10 mm). After a print the
  exhaust fans should stop about 10 s after the bed has gone down (fixed
  2026-12-04; the run-on alone was checked, not at the end of a print).

- **Filament guide option, first runs** (owner 2026-12-02): with Sindoh's
  clip-on filament guide fitted the bay switch holds and is a runout
  sensor. `FILAMENT_GUIDE FITTED=1|0` (kept in the variables file, off
  by default) switches the runout pause of the bay switch(es) on or off;
  with it on, LOAD stops at once if nothing is at the port, and the 1X
  and 2X UNLOAD pull back until the switch releases as stock does;
  without it they pull back a fixed 550 mm before the run-on (the 1X's
  recorded 789 mm less its 240 mm run-on; CHECK on the 2X). The DP200
  uses its inlet lever (`cartridge_lever`) the same way; its UNLOAD keeps
  its measured length. Batch-checked for the 1X, 2X and DP200 (both
  settings, and a guided LOAD with nothing at the port; the 3DWOX 1
  gets it through the DP200 macros, checked too). **Installed on the 1X
  and the 2X 2026-12-02** (files before: `*.before_guide`; Klipper
  restarted, setting off); the DP200's comes with the next payload.
  With the owner, per printer: `FILAMENT_GUIDE FITTED=1`, one load, a print that
  runs out (or the filament cut at the port) and pauses, an unload;
  then `FITTED=0` and one unload (the fixed length must bring the end
  out of the port).

- **Work printer: test payload `ea217a89` on the stick** (2026-11-30,
  build `35db222`, made with `tools/payload_repack.py` from v0.1.1's
  audited payload; the previous ones kept in the release folder's
  `old_58373f1b/`, `old_6a7832cf/` and `old_9b781a1f/`). New against
  `9b781a1f`: the DP200 macros' encoder watch in LOAD and UNLOAD and
  the nozzle off after them, the screen app of 2026-11-30 (its
  landscape, touch and 7X changes leave the DP200 as it was), and the
  **DP200 firmware of the fork pin `5fcaf77e3`** (fm `88257ce7`, io
  `7532ca0d`; owner 2026-11-30: the work printer is a test printer;
  replaces v0.1.0's). The dev DP200 runs the same firmware (homed
  11-30). Host code unchanged. Installer and remover unchanged. Owner:
  upgrade the work printer with it, home it, then a load and an
  unload.

- **Load and unload leave the nozzle off** (owner 2026-11-30, 2X: the
  target stayed at 230 after a load; a load stopped on an error had
  left 230, and every later load and unload put it back). Now off
  afterwards unless a paused print waits for it. Installed on the 2X
  (`x2_printer.cfg.before_noheat`) and the dev DP200
  (`dp200_macros.cfg.before_noheat`) and the 1X (`x1_macros.cfg.before_1130b`,
  with CAM_HOME and the load without the bay-switch condition)
  2026-11-30; the work printer's stick payload `ea217a89` carries it.

- **Pressure release cams, 1X and 2X** (owner 2026-11-30). Read from
  stock on the PC: each head has a cam setting the idler pressure, a
  press clutch output (head 1 GPIO 148, head 2 GPIO 191) and a cam home
  sensor (head 1 GPIO 94, head 2 GPIO 68; high at home). For every
  material but Flex stock keeps the cam at home: if the sensor is off
  it heats the nozzle, clutch on, extruder and feed forward at 5 mm/s
  until the sensor comes on (44.6 mm at most), clutch off. The 1X's
  program does this for its head (head 2: GPIO 191 and 68). Written:
  `CAM_HOME` in `x2_printer.cfg` and `x1_macros.cfg` (compiles; a
  timer switches the clutch off 20 s later even after an error).
  Installed on the 2X 2026-11-30 (file before: `x2_printer.cfg.before_cam`;
  with it the tool change's 2 mm push): both cam sensors read "at home"
  with nothing moved (a zero-distance FEED_UNTIL). **CAM_HOME not run;
  not on the 1X** (it was printing); not yet called from LOAD. With the owner:
  (1) the 1X has the cam: stock's
  load on the owner's 1X (2026-11-21, recorded, docs/1x_port_plan.md)
  printed "PressToOnMovedStep, E:10495, C:5038" (usual about 5075 and
  2436), the cam homing ending on its sensor; and the 2X recording of
  11-28 shows GPIO 94 changing with the feed's direction and GPIO 148
  switching at the start and end of a feed. (2) on the 2X, read each cam
  sensor, then one CAM_HOME per head with a hot nozzle, watching
  whether the filament moves too; then decide where stock's call goes
  in our load (stock: at load, unload, print start, manual cleaning).

- **2X: the stock filament guide prints** (owner 2026-11-30). Stock
  asks to print a filament guide when a load starts in open filament
  mode. The files are in `/example/PLA` and `/example/ABS` on the 2X
  ("Nozzle1/Nozzle2 Left/Right Guide.gcode", plus line tests), copied
  to the PC (local `2x_files/example/`, Sindoh's, never published).
  They are sliced for stock (3DWOX Desktop 1.4) and do not run on our
  config as they are.
  The DP200's dump has one, `examples_P/{PLA,ABS}/Right Guide.gcode`:
  its outer walls equal the 2X right guide's to within 0.06 mm on all
  203 layers (same model, placed 9 mm further left; compared on the
  PC 2026-11-30). The 2X's left guide is a different, shorter model
  (35.8 mm against 41.6 mm), not a mirror of the right one; the
  Nozzle1 and Nozzle2 files of each side are identical prints.

- **2X head 1: the first load stalls** (owner 2026-11-30, silk PLA).
  Stepped feed with the feed motor alone: the filament moves cleanly,
  stands still for a step, moves again and stops for good after about
  320 mm of motor travel, short of the extruder entry (GPIO 135 never
  trips). Gears slipping on the smooth filament, or the feed teeth:
  the owner tries a roll of regular PLA and may open the feeder.
  Found on the way: the bay switch (GPIO 76) reads "filament" only
  while the tip is pushed in and drops the moment the filament moves
  on. The start condition on it is out of the 1X and 2X load macros:
  installed on the 2X 2026-11-30 (file before: `x2_printer.cfg.before_nobay`),
  **not on the 1X yet** (it was printing). Still to change: the 2X
  unload's "until the bay switch releases" stretch cannot work on
  this head; use the bay encoder going quiet. Check the same on the
  1X before touching its unload (it ran there on 11-21).

- **DP200: encoder watch in LOAD and UNLOAD** (owner 2026-11-30).
  `dp200_macros.cfg` counts the filament encoder's pulses itself
  (`[feed_encoder filament]` on the same pin as the runout sensor)
  and stops a load or an unload when the filament has not moved for
  100 mm of feed; in the unload the watch covers the first 380 mm.
  Checked in a Klipper batch run on the dev DP200's own Klipper (the
  config loads, the check raises its error after 120 mm with no
  pulses). Installed on the dev DP200 2026-11-30 (the file before
  it: `dp200_macros.cfg.before_encwatch`): Klipper is ready, so the
  firmware takes the pin twice, and the counter reports. **Not run
  with filament.** With the owner: one load and one unload that must
  pass; one unload with nothing loaded that must stop with the
  message.

Dev printer:
2. **Load jam, filament held back mid-load** (optional; the empty-inlet
   case passed 11-12).
3. **Screen app's load error pages on hardware:** the running page after
   TRY AGAIN and the plain page for homing errors (0cc6a77) are deployed
   but have not seen an error yet. Also run `test_dp200_screen.py` on the
   printer. It is behind the app: on the 1X (2026-11-30) 6 checks fail
   (Z HEIGHT, load/unload MATERIAL, mesh YES, two fb checks), the same
   before and after the landscape change; on the 2X it stops at NOZZLE
   (two nozzles).
4. **Screen features never used on hardware:** the calibration wizards
   Z HEIGHT, PID TUNE and SAVE Z OFFSET (PROBE OFFSET works: 11-24, saved
   2.618), WiFi ->
   SAVED (PREFER / FORGET). The custom MACROS page opens and lists the
   macros (owner, 11-16); adding an own macro and running one from it
   is not tried.
5. **Touch screen INPUT SHAPING page:** never tried on hardware (needs
   the accelerometer plugged in).
6. **Dryer leftovers:** STOP DRYING, PRINT_START during drying, FORCE=1
   above the 70 C sheet limit.
7. **A real Mainsail update** from SYSTEM -> UPDATE (only CHECK NOW tried).
8. **Ethernet recovery after a switch outage:** `dp200-netd.sh` restarts
   udhcpc after 30 s without an address; never exercised (pull the cable
   or power the switch off).
9. **STOP on the screen, held for real** (fixed 11-24 in `8c4245c`,
   simulated only): once while idle (then FIRMWARE RESTART), once during
   a move or a CANCEL ("Running: ..."). It should fire after 1 s every
   time; the screen log shows "EMERGENCY STOP (screen)".
   **Work printer 11-25 (`0be1aace`): a real hold during a CANCEL
   ("Running: ...") stopped it** (owner), the exact case that failed on
   the dev printer on 11-24, and a hold while idle. **Done**: move to
   the changelog at the next cleanup.
10. **PRINT_START to the end and a short print** on the new firmware
   (`pause_test_box_20mm.gcode`; 11-24 cancelled at the bed heat for the
   late hour). Then the new firmware can go into the payload (item 49).
11. **Phantom presses:** watch `/var/log/dp200_screen.log` for a
   `button:` line with "held 0.00 s" that has no "touch bounce ignored"
   next to it (11-24: one -0.5 the owner may or may not have pressed
   twice). If one turns up, filter instant touches far from a lift too.

Either printer:
13. **Beeper:** mapped 11-18 from the stock app (docs/hardware_notes.md
    "Beeper"): passive piezo on dec_pwm block 10, control 0x18, volume by
    duty. **Heard 11-18 (dev printer)** once GPIO bank 5 pin 15 had its
    stock pad function (0x000C1001); our kernel leaves it a GPIO.
    Measured with the owner's spectrum analyzer: the timebase ticks at
    5 MHz, so stock's 250 ticks is 20 kHz (only a tick); **1250 ticks =
    4 kHz at 36 % duty sounds like stock** (owner's pick). Done 11-18:
    fork 9b174ab, `[output_pin beeper]`, M300 (36 %, owner: sounds like
    stock), the dryer's end signal. The kernel sets the pad (DTS
    `5 15 0x000c1001`): m1-nandboot-beeper 232c743a (= bank3 + this pad)
    RAM-booted (beep heard, no devmem step) and in mtd0 since 11-18. Left:
    - Stock pitch: **left as is** (owner, 11-20). The work printer's
      beeper is faulty (barely audible at the highest stock setting).
      **The owner measured a stock 1X's beep at 4 kHz** (11-20), the same
      as our 1250 ticks; a stock DP200 is still unmeasured (check if one
      turns up). Our M300 on the vendor kernel (stick install) is
      unchecked, since the work printer's beeper is faulty.
    - Optional: tones (M300 S<Hz>) need the firmware to take the period
      from Klipper's cycle_time for this block.
16. **Homing clearance:** built 11-24 (owner: 2 mm):
    `_SINDOH_Z_CLEARANCE` lowers the bed 2 mm before X or Y homes (a
    blind FORCE_MOVE when Z is not homed). **Dev DP200 11-24 (owner):
    the bed drops 2 mm before X homes** (G28 with Z not homed). Left:
    G28 with Z homed and with the bed at the bottom (the motor stalls
    briefly). DP200 only; the 1X not yet.

1X, items 51 and up (get a fresh "bed empty" first; background in items 41 and 44):
51. **First layer over the whole bed** (`x1_xy_scale_150mm.gcode`, the
   bed's bow) after the Z paper test. The Benchy of 11-23 completed in
   the corrected X frame; its quality is the owner's to judge.
52. **Z zero:** paper test at the bed center, then a first layer print
   (`x1_first_layer.gcode`).
54. **SYSTEM -> POWER:** SHUT DOWN (never run), and REBOOT from the
   screen (the same helper rebooted fine from Mainsail's side 11-23).
55. **Remote reboot** (item 48): through Moonraker's reboot request
   (what Mainsail's power menu sends) it rebooted the 1X again 11-24
   and the stack came back by hand. BED FORWARD works (owner 11-24).
   Left: the menu click in Mainsail itself, and Shutdown.
56. **Runout sensor** during a print; a held-back filament for the jam
   check.
57. **Cold start** without Sindoh's program (port plan, stage 7 item 4).
58. **Boot takeover by hand** (no writes): after a stock boot, run the
   boot hook's script from the card instead of the two start commands
   ([docs/1x_install_plan.md](docs/1x_install_plan.md), "Order of work"
   1). Then the owner's OK for the first eMMC writes (root to
   `/userdata/klipper/`, then `S99klipper`).
59. Z and the extruder at their limits (12 and 86 mm/s).

## Printer tuning

Print quality and speed settings, found with test prints (owner at the
printer for each print). Results go into the printer's printer.cfg, the
shipped config or the slicer profiles.

9. **Work printer has no `[axis_twist_compensation]`:** if wide first
   layers are uneven left to right there, do the comparison in
   docs/dev_printer_testing.md on that printer (see also #29).
10. **Resume quality on real prints:** some straggler lines at the resume
    layer after a load (11-12). Tune `reprime_len` (30 mm) if needed.
12. **Print speed** (owner asked 11-15; goal: faster prints at the same
    quality, no mechanical changes). Today: test prints at 30 mm/s,
    `max_accel` 1500, no input shaping. X/Y are proven to 208 mm/s. In
    this order:
    a. **Max flow:** measured 11-17 (dev printer, PLA at 205 C, into the
       air): normal to 14 mm3/s; 16 and 18 came out thicker (the owner
       sees no other difference on matte gray PLA); extruder clicks at
       20. Slicer max volumetric speed 12 for now (the owner's profile
       has 8), 16 probably safe to try later. 12 is about 145 mm/s at
       0.45 x 0.2 mm. Test file `dp200_max_flow.gcode`. First fast
       Benchy started 11-17 (`dp200_benchy_fast.gcode`: 12 mm3/s, outer
       walls 60, inner 100, infill 130, travel 180, accel 2500).
       Result 11-17 (1h 16m printing, owner's photos): hull, bow, chimney,
       door arch, roof top and the bottom text good; fine hairs all over
       (stringing; retraction 4 mm at 35, 205-210 C; the PLA is dry: it
       sat on the bed through the dryer test); stern text illegible; a
       rough patch at a stern corner about 5 mm up (#18). Next: #14 and
       12c.
    b. **Input shaping:** X measured on the dev printer 11-16
       (docs/input_shaping.md "Dev printer, 2026-11-16"): Klipper
       recommends `3hump_ei` 80-83 Hz, max_accel <= 4300 (three runs,
       the last with head mount version 4, which homes X fine); the X
       peak is at 38-47 Hz. Y measured 11-16 with the bed bar: `2hump_ei`
       39.0 Hz, max_accel <= 1500; wide Y peak at 27-40 Hz. Y is the
       limiting axis. Both picks are in the dev printer's printer.cfg
       since 11-16; no print with them yet. Left:
       - Ringing test print with the saved shapers: started 11-16
         (`dp200_ringing_tower.gcode`, 1500 to 4250 in 5 mm bands);
         Y clean to 2750, X rings at sharp corners in every band.
         `dp200_x_shaper_compare.gcode` (six X shapers in 10 mm
         bands at 2500, 11-17): no band differs, so the visible X
         ripple is not the measured 38 Hz peak (docs/input_shaping.md).
         Cause: the head sits on magnets and a loose dovetail
         (owner); ripple about 4 mm = about 20 Hz. X set to the
         fastest band, `2hump_ei` 87.4 (max_accel 8094). A new
         carriage mount is a future project. Earlier plan, kept for
         reference: keep
         them, or a lighter one (X: ei ~42; Y: ei 40 or mzv 29.4,
         which allow 2500-2900), and put the result in the shipped
         config.
       `max_accel` 2500 on the dev printer since 11-17 (owner; its printer.cfg,
       the shipped dp200_printer.cfg stays 1500 for printers without shapers).
       Next: prints at the higher speeds (12c, 12d).
    c. Re-tune pressure advance at the new speeds; check part cooling.
    d. Slicer profile with the result (expected: walls and infill
       80-120 mm/s, travel 150-200), then the payload.
14. **Retraction test** (two towers; the 11-17 Benchy strung at 4 mm /
    35 mm/s with dry PLA), maybe a temperature tower, then the slicer
    profiles; recheck pressure advance (0.30, set 10-28 on damp PLA at
    slow speeds) with the dry filament (12c).
15. **Mesh front limit at Y 5** (was 30; six rows): a mesh ran clean
    on the dev printer 11-16 (30 points, reference check -0.019 mm;
    front row about 0.1 mm lower than the row behind it). Left: a first
    layer printed at the front of the bed, before the next payload
    carries the change to the work printer.
17. Optional: a 6-7 mm/s Z lift test (10 stalls lifting; stock is 5.05).
18. **Benchy: damaged port stern corner** (not the Z seam): in `dp200_benchy_fast.gcode`
    (`seam_position = aligned`) the hull's outer wall starts and ends at
    the stern corner (X 77, Y 92-95) on every layer from about 3 to 10 mm;
    the rough patch at about 5 mm is there, where the stern text and its
    short moves and retractions begin. **11-18, corrected:** the damage is
    on the port stern corner, which faced the back of the bed (high Y);
    the seam was on the starboard one. At 3-7 mm the G-code is the same
    at both stern corners (same speeds, same kind and number of
    segments, no seam or retraction at the damaged one), so the cause is
    not in the G-code. Suspects on the printer side: part cooling that
    reaches that corner less (where does the part fan blow?), the
    corner curling up there and the nozzle catching it, or the loose
    head (12b). Next: note the fan direction, print a small test
    (e.g. four 20 mm towers in the bed corners, or the Benchy turned
    180 degrees) and see if the damage follows the bed side or the
    model side.
28a. **Mesh reference drift:** PRINT_START's mesh was discarded once in
    five prints on 11-15 ("reference probe moved -0.112 mm", limit 0.1).
    Cause: the pin keeps settling for about 25 touches after a deploy
    (40 touches: first one +0.04 mm, then a slow fall of 0.02 mm on a
    cool bed and 0.07 mm on a bed cooling from 60 C), and the mesh starts
    as soon as the bed reaches temperature. Options: more warm-up touches
    (`variable_warmup`, now 5; 25 adds about 3 min), a soak of a minute or
    two after the bed reaches temperature, or both. Measure which helps.
    The Z motor is not losing steps (the readings level off).
29. **Probe: false left-right slope** (found 11-14, fixed on the dev
    printer with `[axis_twist_compensation]` in its printer.cfg, plus
    five warm-up touches before every mesh; docs/dev_printer_testing.md).
    Left:
    - After the fix the owner still saw slightly more squish on the
      right over 150 mm: the right value (0.103) may need about +0.02.
    - The center value (-0.042) is the least certain: the raw center
      reading moved 0.04 mm between runs. Redo the three-spot comparison
      once more and adjust.
    - The comparison was made at Y 30 only. Check one more row (Y 150).
    - The work printer needs its own values: do the same comparison
      there, or ship without the section and tell users how.
    - A way to do the comparison from the touch screen (wizard).

## Agent (no owner needed)

- **Next project: one run-from-USB stick for all models** (PROJECTS
  #13; owner 2026-12-02). **Start only after the weekly usage reset, on
  a Fable model** (the owner's choice: they want it reasoned out and run
  by Fable). DP200, 3DWOX 1, 1X, 2X, 7X/5X.

- **Blocked models: no firmware to read** (owner 2026-12-02: off the
  list until that changes).
  - **30X** (`RDSTF_`): its update and both images are encrypted and no
    known key opens them; unblocks with a real unit's
    `/app/crypto_key.dat`.
  - **"Myron" boards** (`M_P_r1`, `M_H_r1`): named in the 1X/7X update
    scripts, device trees only; unblocks with a firmware package or a
    unit.
  - **F1 ECO** (Yangpan, `3DF1ECOKQ`, DP200 family bit `0x04000000`):
    nothing of its own in any package we have, hardware unknown;
    unblocks with its firmware or a unit.

- **1X and 2X run older `x1_web.sh` copies** (found 2026-12-04): both
  cards' `stage/x1_web.sh` predate `a4a25b2`..`ed31219` (2X board power
  key/write-protect, 7X, network from the stick). Only the printer-name
  line was added to them (backups `x1_web.sh.before_name`). Bring them to
  the repo's version with the owner, or record why not.
- **Screen app test: two stale checks** (found 2026-12-02, before the
  GUIDE switch: the same two fail with the app at `e4946d6`):
  `test_dp200_screen.py` expects LOAD PLA to send `MATERIAL=PLA` and
  UNLOAD ABS `MATERIAL=ABS`; the app sends `TEMP=230` and `TEMP=250
  MATERIAL=ABS`. Decide which is right and fix the other. On the 1X four
  more fail (DP200-only checks: mesh, Z height, framebuffer size): make
  the test model-aware. `check_text_fit.py` cannot render `preheat2`
  (calls it with one argument too many).

Model intake (PROJECTS #14). Procedure:
[docs/model_intake.md](docs/model_intake.md); what it has produced
per machine: [docs/model_intake_results.md](docs/model_intake_results.md);
what was done when: docs/history/CHANGELOG.md, 2026-11-29 and 11-30.
Only open items here.
64. **Blind runs.** Third run on the 1X done 2026-11-30 (Opus 5.5;
    output local `intake_test_1x_v3/`): right on every pin and value we
    know, right where ours was wrong once (the encoder words per head),
    the frame position of the X and Y home missing. Score and what
    changed: results page, "Run 3". The 2X's first blind run done the
    same day (results page, "2X run 1"): right on every 2X pin and
    value we know, the pressure sensors answered, the TMC writes and
    the timed delays missing. 2X run 2 with the coverage list
    answered both (results page, "2X run 2") and found a per-printer
    Y factor (80.402 or 80.160 by the serial number): **the 2X
    installer must read it** (the owner's unit: 80.402). 7X and 5X
    taken in 2026-11-30 by two independent runs that agree on every
    must-item (results page, "The 7X and the 5X"); mark: derived.
    Port plan written ([docs/7x_port_plan.md](docs/7x_port_plan.md),
    2026-11-30, with the owner's hardware facts). Config draft
    `klipper/config/x7/` done 2026-11-30 (passes batch mode, 7X and
    5X); its firmware in the fork the same day (`fbe030ff9`,
    `5fcaf77e3`: engine layout option, ADC inputs 8 to 15; the probe
    servo needs none). Landscape screen layout done the same day
    (`docs/touchscreen.md`, "7X and 5X"). Run-from-USB stick scripts
    done the same day (port plan, "The run-from-USB stick"); next: build
    its image (a root from the 1X, `pack_usb.py --model 7x`,
    `STICK_MODEL=7x build_stick_image.sh`), then a tester. The 30X stays out (key unknown). Left from its feedback: an effort
    note for step 14, the parser code list for step 15, a `--heads`
    option in the probe, `--help` in `x1_ucode_probe.py`, a
    `--strings` option in `kodis.py`.
59. **Command probe, what is left:** the bit-to-pad rule of the UPC
    input register from the device tree or the SoC's pin list (it is
    fitted on five known lines); `machine_Constraints` and the
    filtering block in the 6270 preload (`paramblk.py --global`
    builds them; the probe's layout still loads zeros there); the fan
    command's number and fields read automatically on the 88PA6170
    (now `--fan-cmd`, from `fn.py`); `runfn.py` on an 88PA6170
    program (not tried: the DP200 has its ramp tables in the file);
    the 7X's programs.
61. **Database lookup reader** for all models, from the blind run's
    338-pair list; test against the four databases we hold.
62. **1X Z against stock** (second blind run): stock's trip is 3.1 mm
    above its zero and it moves 6.9 mm down; we measured about 1.5 mm
    and 7.24 mm. Reading only; any change is the owner's call. (Y is
    item 70.)
63. **Fuse rule on 6270 machines:** stock's `run.sh` and `update.sh`
    write the SoC's fuses when `/proc/cpuinfo` does not show four
    processors. Check our 1X and 2X start scripts and any future
    6270 kernel plan against it (never a stock start with another
    count); write it into sindoh `docs/1x.md`.
66. **2X: the control fan (owner at the printer).** Stock runs fan 13
    on `pwm14` at 100 %; neither config drives it. The 1X has no such
    fan (owner). At the 2X: switch `pwm14` on and listen; if a fan
    runs, add it to the 2X config.
67. **2X config: outputs found by the probe and not defined:** latch
    solenoids `pwm18` (head 1) and `pwm8` (head 2), press clutch
    lines GPIO 148 and 191: read from stock's routines when each is
    switched before adding anything. Inputs GPIO 94 and 68 are the
    pressure release (cam) home sensors of head 1 and head 2 (the 2X
    blind run read it from the code, 2026-11-30); a hand test would
    confirm. Which drivers get the 2X
    program's three TMC writes is not read.
68. **Fans and exhaust, what is left.** (a) Owner at the DP200:
    stock sets `pwm3` (its fan 3, the database's FAN_EX), which our
    config does not define: switch it on and listen. (b) 1X: a real
    print without and one with an exhaust value from the slicer (the
    rule is installed; only fan-command checks so far). (c) 2X: its
    print start and end macros do not exist yet; they are to call
    `_EXHAUST_AUTO` (the macros are installed).
69. **Readers, what is left** (blind runs; from the 2X run: `--moves`
    and `--heaters` use one program's fields and numbers, `blk.py` shows
    one branch of a conditional store and does not flag word 0,
    `strs.py` needs a minimum length option, `xrefpc.py` misses negative
    offsets; from earlier runs): `calls.py` on
    jump-table cases, doubles and calls by address, and a routine
    view filter; a method for the screen app's page list; the factory
    test and the move planner are not read; the carry-over row on
    motor current offsets needs rewording (model values on the 1X,
    still read from the unit).
70. **1X config, Y is 0.19 mm off stock's** (results page): stock has
    the Y trip at 5.31 mm and rests at -0.19; ours has the trip at
    5.5 and the rest point as 0. Proposed: `position_endstop: 5.31`
    plus the unit's `HomeYOffset`. Owner's decision; then a homing
    check with the owner at the printer.
71. **Filament sequences, what is left:** each filament sensor's
    pressed level against the printer (1X, 2X); one unload on the 1X
    with the new macro, and one with a soft material (50 mm run-on);
    the DP200 encoder watch's three filament tests ("Owner at a
    printer" above).
65. **Screen app: print time estimates are off** (owner 2026-11-29,
    1X printing): the screen showed 29:00 and "2:49 remaining" while
    Mainsail showed 3:17 to 3:22 remaining in both of its estimates.
    Find what the two screen numbers are computed from and make them
    agree with Mainsail's.

Input shaper sensor (the system behind the accelerometer):
19. **Make the sensor setup part of the install:**
    - A stable name for the board's port: after a replug with Klipper
      running it becomes /dev/ttyACM1 (docs/input_shaping.md has the
      recovery).
    - rc.dp200 should set group dialout / mode 660 on /dev/ttyACM0
      (today by hand after every Klipper restart).
    - `setup_numpy.sh` does not work on the NAND root (no apt); the dev
      printer got numpy by hand from the card. Decide how the payload /
      root build ships it. The stock-kernel path (work printer) is
      untested with a sensor.

Kernel (dev printer only):
24. **Initramfs** (checked 11-16; needs a new kernel image, so do it
    with the next kernel build, before end-goal stage 6):
    - Its own log is still lost: it is copied to /newroot/run, which
      init.mainline's tmpfs covers (no such file on the dev printer).
      Write it where it survives, e.g. append to /var/log/dp200-init.log.
    - Close the mtd6 write window when the root isn't mtd6 (does not
      matter on the dev printer today: its root is mtd6).
    - Optional: refuse a root without init.mainline.

Wi-Fi:
26. **Wi-Fi watchdog never returns to the preferred network** (not a
    release blocker). The drops that started it (one access point at the
    dev printer's site disconnecting it every ~95 s on our kernel, not on
    stock) are put down to that home network (owner, 2026-11-20); the
    11-14 to 11-18 trace is in the changelog. Left: `dp200_wifi.watchdog`
    reads cached scan results, which after a few minutes hold only the
    current access point, so it never sees the preferred one; a fresh scan
    makes wpa_supplicant switch back (seen 11-14).
27. Upstream submission of the 8782 fix: **tabled by the owner 11-12**.
    The patch and cover letter are ready on the build box, not sent.

Motion and firmware:
28. **Root and payload builds now take Klipper from the fork**
    (`klipper/get_fork.sh`, 2026-11-13). Syntax-checked and the checkout
    tested on the PC; the first real root or payload build is the test.
    The two printers' `/home/klipper/klipper` are older checkouts: move
    them to the pinned fork commit with the next payload.
28b. **Root build with the new fork:** klippy's C helper changed with
    the move to upstream 29d4ec2d and the NAND root has no gcc. The stick
    payload carries the right `c_helper.so` (built on the card). Still to
    check: `install/rootfs_inside.sh` (a root built from scratch) builds
    it too.
28c. **`UPC_STEP_ARM`** (fork, default off): the ARM-mode step path
    passed homing, the drift test and a print on 11-15 (FM image 14068 B
    of 16384). Turn it on in `config/dp200_fm.config` only if the speed
    work (#12) shows the step firmware is the limit.
28d. **The stick payload (11-15) has the firmware of 8203a7d7**, without
    the three stepping commits merged later that day (ee0c7f8e). They go
    into the next payload.
End-goal install ([docs/end_goal_install_plan.md](docs/end_goal_install_plan.md);
stages 1-5 done on the dev printer):
34. **Stage 6:** installer v2 (USB stick under stock 3.2 writes mtd6, then
    mtd0).
35. **Stage 7:** the full Sindoh-stick revert cycle (YES-YES)
    and the broken-root prompt on hardware.
36. **Stage 8:** the work printer.
37. **Stage 9:** release checklist (PROJECTS #10).
39. **Repo split follow-ups** (11-20): the fork README's link fixed
    11-24 (fork `b3b8d837`). Left, optional: move the kernel/NAND/U-Boot
    test scripts from `tools/` to sindoh-kernel
    ([tools/README.md](tools/README.md) lists them).
40. **v0.1.1: G-code storage on a card or stick, stick install** (owner
    11-20; PROJECTS 11). Built 11-20, tested on the PC with stand-in
    mount commands only: `install/printer/dp200-storage.sh` (opt-in by a
    `dp200_storage` folder; mounted over the G-code folder at boot;
    released by `dp200-start.sh stop`), and the installer and remover
    refuse to delete `/klipper` while anything is mounted inside it
    (11-25: they now free it themselves first, item 49).
    **Not released on its own (owner 11-24): it goes into v0.1.2.** To check there
    (stock 3.2): the stock mount points (`/mnt/sd`, `/mnt/sda1`) and that
    BusyBox `mount` takes `uid=,gid=,umask=`; upload, print and delete
    from a FAT32 stick; boot without it (falls back to internal); the
    remover with the stick in (G-code on the stick must survive); the SD
    slot. Still to build: space management on the internal flash (refuse
    what doesn't fit, show free space), logs on the storage, a screen
    message when storage is in use. **Work printer 11-24 (v0.1.1, build `75734d4`):** a USB stick
    with `dp200_storage`: Mainsail showed its space, upload, print,
    emergency stop, firmware restart and delete all worked. The SD card
    the same (upload, delete, emergency stop and firmware restart from
    Mainsail); both in: the card is used; neither: back to the internal
    flash with its own files. Still: the remover with storage in. The
    screen's INFO page now has a G-code row for it (next payload). **Test payload `32ec81c0`** (build
    `75734d4`, fork and firmware as v0.1.0, content audit clean) is on
    the USB stick's `_update_rodin_KlipperInstall` with the new remover
    since 11-20; v0.1.0 (`0ee46f50`) is kept next to it in
    `_update_rodin_KlipperInstall_v0.1.0`. Not installed anywhere yet.
41. **1X port** (owner 11-20): plan and stages in
    [docs/1x_port_plan.md](docs/1x_port_plan.md), state in
    [docs/STATUS.md](docs/STATUS.md), what is done in the changelog.
    Stage 6 (a real config): homing, heaters, load/unload, bin, bed
    leveling, print start/end and a first print are done. Open (the
    checks that need the owner are in "Owner at a printer", 1X):
    - **X direction: fixed 11-23.** Our config had X backwards (0 at
      the right, home at 262.7: the stock program's printed range,
      which is the 2X's other carriage) and printed mirror images
      (the big L). Now the stock frame: X 0 at the bed's left edge,
      home sensor at -17.85, wall at -38.2; every X value converted
      (new = 224.5 - old). Homing, park, wipe, leveling and the L's
      outline (right way round) checked on the printer. A complete
      print in the new frame is still to come.
    - **Z zero and the bed's bow:** the first print's first layer was
      too close at the center (box 9.8 mm for 10). Z zero rests on one
      paper test. No mesh is possible on the stock bed (the nozzle
      only makes contact at the notches); a conductive sheet or a
      second probe would be an end-user change.
    - **Print settings** (`gen_test_prints.py --model x1`): retract
      6 mm, 40 mm/s, travel 130 mm/s, `max_accel` 2500 are Sindoh's
      "Normal" values, not printed with yet. Then tune toward 60 mm/s
      (Sindoh's "Fast"), further with input shaping (owner 11-22).
      The first layer stays 0.25 x 0.45.
    - `PRIME_LINE` (11-23): never drawn. Check where the front edge
      of the sheet really is and set `prime_y` (now 1.0).
    - Bed `max_temp` 100 is a guess (Sindoh's ABS profile uses 90).
    - The jam check's window values are estimates.
    - The DP200 has no runout switch: the owner prints Sindoh's
      adapter; then test it and add it to the DP200 config.
    - **Installer for the 1X:** write `x1_machine.cfg` from the
      database as for the DP200 (X from MOTOR_PWM_X2OFFSET, Y, Z, E,
      and C from MOTOR_PWM_COFFSET; outputs `motor_current_x/y/z/e/c`).
    - **Stage 7: install, boot, uninstall, update:** plan in
      [docs/1x_install_plan.md](docs/1x_install_plan.md) (11-24 night:
      Sindoh's boot and integrity checks read; a "warm takeover" hook
      first, the cold start later). `install/x1/x1_machine_cfg.sh`
      writes the motor currents from the database (tried read-only on
      the printer: X 0, Y +40, Z +40, E +50, C +9). Owner 11-24: use
      the stock counts and the warm takeover is not the favorite;
      next to look at: the cold start with our own `/run.sh` put in
      place by the hook (no Sindoh file changed), after a by-hand
      cold-start test with the owner present.
    - **DP200 motor currents** (found 11-24 on the 1X): the DP200
      installer writes `(100 + offset) / 200`, which Klipper cuts to
      one count below stock for some offsets (e.g. -15 gives 84, stock
      85). Use the 1X rule `(ceil(high * 255 / 200) + 0.25) / 255` in
      `unmistakable_klipper_install.sh` and `dp200_printer.cfg` with the
      next payload (TODO 49), and read back with `devmem` on a DP200.
    - **DP201** (owner 11-24): not a DP200 twin. Same RODIN_ firmware,
      but PLA only with **no heated bed**; the part-cooling fan moved to
      the side of the head (same pins, no config change). The DP102 is
      identical to the DP200. From the stock program (11-24, sindoh
      `docs/dp200_family_models.md`): Sindoh tells "Rodin P" (DP200)
      from "Rodin E" (DP201) by the model ID (`MachineTLI`); a DP201
      also gets `ifBedNotUsed = 1`, Z max 194.6 mm (DP200 200.6), its
      own leveling points and nozzle fan settings. The installer now
      takes only the Rodin P IDs and refuses Rodin E and unknown IDs.
      Built 11-24 (untested, no DP201 here): the bed moved to a model
      file (`dp200_model_dp200.cfg` / `dp200_model_dp201.cfg`, copied to
      `dp200_model.cfg` by the installer from the model ID and included
      at the end of `dp200_macros.cfg`); the DP201's has Z max 188,
      M140/M190 stand-ins, no dryer, and its own `printer_dp201.cfg`
      for a first install; the screen hides the bed when Klipper has
      none. Not done: the stock leveling points (our port meshes with
      the probe), the nozzle fan flag (owner: same fan, same pins).
      Needs a DP201 owner to test. **Dev printers:** a new
      `dp200_macros.cfg` needs `dp200_model.cfg` beside it (copy the
      DP200 one), or Klipper stops at start.
    - **Model IDs of every line** (11-24, sindoh `docs/model_ids.md`):
      the 1X installer can check for the 1X IDs (`3D1X..`, `3DP302`,
      `RD1X0000-..`; the owner's 1X is `3D1XAH`). **3DWOX 1:** its stock
      program reads a board-select pin and, on the TMC2224 ("Trinamic")
      board, sets every motor offset to 99; Fredrik's +99 unit is such
      a board, so `3dwox1_printer.cfg`'s current note (0.995 from +99)
      needs a second look before anyone runs it. **Plan to install on the
      3DWOX 1 line** (Mimaki 3DFF-222 included):
      [docs/3dwox1_install_plan.md](docs/3dwox1_install_plan.md) (11-24;
      open: RODUP_ versions, NAND room, the TMC2224 set-up). **DP203**
      (`3DP203KQ`, Korea): the DP201's head and Z with the DP200's bed and
      leveling (sindoh `docs/dp200_family_models.md`); a model file would
      be the DP200's bed plus Z 188: built 11-24 as
      `dp200_model_dp203.cfg`, installer `FAMILY=dp203` (untested).
      **TMC2224 set-up** read from the stock programs (sindoh
      `docs/tmc2224_setup.md`): needed by the 1X cold start (done by
      `tools/x1_tmc.py setup`, untested cold) and a 3DWOX 1 TMC board on
      NAND (adapt `x1_tmc.py`). **3DWOX 1
      room:** the app archives differ little (sample prints 20.8 MB);
      the installer now moves `examples_*` to the stick on both lines
      (11-24, owner's OK; not run on a printer yet). Survey v1.2
      (released 11-24) lists folder sizes: a 3DWOX 1 owner's report next.
      Also found: a 3DWOX 5X
      on the 7X line, OEM 2X IDs (`B101500`, `RIZE2XCKH`), Stanley
      `ST3000`.
    - **2X:** second carriage and nozzle. The 2X arrived and was
      surveyed 11-28 (sindoh `docs/2x.md`): it is the NAND board
      ("Prime_r1"), no eMMC, 42 MB free in its root, and the PSU fan,
      back left fan, power button and extruder filament sensor pins
      differ from the 1X; no pin 69. Read over SSH the same night
      (pins, PWM blocks, settings, device tree, stock screen pages).
      Plan and open items: [docs/2x_port_plan.md](docs/2x_port_plan.md).
      Next: serial boot capture, the owner's choice of where our
      system lives (USB stick root recommended), then the look-only
      takeover. The screen app knows the board (not run on it yet).
    - Paper work: the stepper engine clock against the timer (step
      batching is off on the 1X), the microstep pins of the drivers.
    - The DP200 firmware built from the 1X-capable fork has not run on
      a DP200.
43. **Rename the fork branch `sindoh-dp200`** (owner 11-22: the port runs
    on several models now) to `sindoh-upc`, **after the work printer's
    v0.1.1 stick test of Monday 11-23** (the stick's scripts fetch by
    the old name). Touches `klipper/FORK`, `tools/fork_*.sh`,
    `klippy_*.sh`, `payload_prep.sh`, the READMEs and the release
    checklist; keep the old branch name on GitHub until no released
    installer needs it. Done 11-22: the version tag `sindoh-upc-1` (the
    cores report `sindoh-upc-...` from the next firmware build on) and
    the build menu text.
45. **3DWOX 1 in our tree** (owner 11-22): `klipper/config/3dwox1/`
    holds his values in our layout (`3dwox1_printer.cfg` + `printer.cfg`). Open: go through the
    changes in his copy of `dp200_printer.cfg` one by one (max_accel
    3000, second Z homing approach at 0.5 mm/s with a 2 mm back-off,
    the step pulse note) and take what is right for the DP200 too; his
    print start without the bed-empty question stays out. Tell him the
    file is here and that our macros have moved on since his copy
    (step lines, JOG, screen timeout). His repository has no license
    file; the config derives from ours, but ask him to add one. The
    installer does not know the 3DWOX 1 yet. Both wait for a 3DWOX 1
    or for someone who has one (owner 11-22). Owner's reading of his
    slower speeds: the Z stall was probably the motor current (the
    DP200's values, far too low for his unit, before the installer read
    them per machine), and the "violent" homing is Klipper stopping dead
    from stock's homing speed where stock ramps down after the sensor.
    So the model file's speeds may not be needed with the right current.
46. **Idea: ramp down after a home sensor trips** (owner 11-22), as
    stock does (1X: it runs about 4.9 mm past the sensor's edge),
    instead of Klipper's dead stop. Would be a change to the stop path
    in `src/stepper.c` (and our hardware-burst path) plus a per-stepper
    option; the host already copes with a stop position that differs
    from the trigger position. Only for axes with room behind the
    sensor (never Z). Shelved (owner 11-22): too far from stock Klipper to carry alone; revisit once our board support has been accepted upstream.
47. **Time zone** (owner 11-22). The 1X takes the zone set on the stock
    screen at every start. Open: the DP200 and 3DWOX 1 (does their
    stock keep the same setting? the installer could carry it over),
    and what happens once stock is gone for good (stage 7 install):
    then we need our own setting. **Built 11-24:** SYSTEM -> TIME ZONE
    on the touch screen (region, then city, from the root's zone list
    with daylight saving rules) writes `/etc/dp200/timezone` and links
    `/etc/localtime`; `x1_web.sh` and `dp200-start.sh` use it, else
    stock's zone. On the 1X now (the owner to pick one: its stock zone
    is "EST", a fixed offset without daylight saving). Open: the DP200
    on our own kernel has no default but UTC until one is picked.
49. **Next stick payload (v0.1.2)** (owner 11-23; 11-24: the work
    printer runs build `3940525` = v0.1.0, which lacks the screen and
    macro work since). It should carry: JOG, the MOVE page order with BED
    FORWARD, the lamp going off with the screen (`SCREEN_TIMEOUT` /
    `SCREEN_WAKE`, restart fix), step messages during load and
    unload, homing at 100 mm/s with a 2 mm Z back-off, the automatic
    `LV_PROBE_CALIBRATE_SAVE`, the remote reboot (item 48), and since
    11-24 the model check (DP200 / DP201 / DP203 model files, unknown
    IDs refused), the sample prints moved to the stick, and the motor
    current rule that lands on the stock counts. Its release notes must
    state the model support (v0.1.0's notes were corrected 11-24: no
    DP201). **Current test payload `0be1aace`** (11-25, build
    `0e557d4`: `e5a4dd83` plus the screen's full repaints; only
    `dp200_screen.py` and the build stamp differ; the repack tool also
    stopped writing each replaced file twice, 14 doubles in `e5a4dd83`)
    in the release folder, with the new installer and remover; the
    stick at the work site still has `e5a4dd83`. **Test payload `e5a4dd83` built 11-24 and on the USB
    stick** (`_update_rodin_KlipperInstall`, remover in
    `_KlipperRemove`; build `8c4245c`, with the screen fixes of the
    dev DP200 tests incl. the STOP hold; before: `42af930a` / `7d3a6b9`,
    `cfc1205f` / `19f2541`; release folder and `SHA256SUMS`
    in `kernel/out/release/v0.1.2` on the PC). Made on the PC with
    `tools/payload_repack.py` from v0.1.1's audited payload
    (`32ec81c0`, the dev printer has no shell now): the same Debian
    root, firmware, `c_helper.so` and `upctool` as v0.1.0/v0.1.1 (fm
    `d7e9e872`, io `2982dfc1`: the fork's firmware changes since are
    1X-only), new host files from the port commit and fork `b3b8d837`
    (klippy changes since v0.1.0 are new extras only). Not installed
    anywhere yet. Still before a release:
    - **Dev DP200 11-24 (owner present), firmware from fork
      `b3b8d837` (fm `76a5dc0b`, io `86e3328e`) and v0.1.2's configs:**
      Klipper ready, temperatures and end stops read; G28 (bed-empty
      question first) with the 2 mm drop; `BED_FORWARD`; the screen's
      PROBE OFFSET and `LV_PROBE_CALIBRATE_SAVE` saved 2.618 (in line
      with this printer's 2.53-2.63; a first run gave 0.85 with
      filament stuck under the nozzle), `PROBE_ACCURACY` range 0.042
      mm. The screen's paper test fixed on the way (double presses,
      late Z). Z homing with the switch pressed (bed at Z 1.0): moved
      off and homed. STOP held during a CANCEL did not fire (fixed in
      `8c4245c`, simulated only: the owner to hold STOP once on a
      printer). Left: `PRINT_START` with its step list (11-24: cancelled
      at the bed heat, step 2, for the late hour) (the nozzle heats over the bin
      before the purge). The work printer's own edit (Z `position_min`
      -5) is the new shipped value. The new firmware can replace
      v0.1.0's in the payload after a print on it.
    - **Content audit of `e5a4dd83` against v0.1.1 done 11-24 night:**
      24 members differ, all our public files; no networks, keys,
      addresses or Sindoh/Marvell files (the two pattern hits are the
      sudo rule's NOPASSWD and a `psk` variable in the screen's Wi-Fi
      code). **Release notes drafted** (not published):
      `kernel/out/release/v0.1.2/release_notes_DRAFT.md` on the PC; the
      build, md5 and open issues are placeholders until the final build.
    - **Work printer 11-25: the install refused with "Storage card
      busy"** (SD card with `dp200_storage` inside; nothing was
      changed). After the stop, something under `/klipper` was still
      mounted, and the old installer had a fixed unmount list, no
      retry and no log of what was left. Pulling the card is not an
      option (several case panels). **Fixed 11-25:** installer and
      remover now stop whatever still uses the root (chrooted, or a
      working directory or an open file in one of its mounts: the
      stock-side helpers write their log into `/klipper/var/log`),
      unmount everything `/proc/mounts` lists inside it, deepest first,
      lazily if refused, and log each step to the stick
      (`dp200_klipper_install.log`, the remover's own
      `dp200_klipper_remove.log`). Tested in WSL in a private mount
      namespace (holders found and stopped, lazy fallback, a total
      refusal reported; card file kept); the stock BusyBox (1.20.2) has
      every applet used. New `.she` files in the release folder (payload
      unchanged): install 10,064 B, remove 4,272 B; the old ones in
      `old_20261124/`. **Confirmed 11-25 on the work printer:** the
      upgrade to `0be1aace` ran with the SD storage card in and mounted;
      the log's one `busy:` line was `dp200-powerkey.sh` (stock side,
      its output goes to `/klipper/var/log`), stopped with TERM; then
      the install went through, and the card's G-code is in use again
      after the reboot. That was the morning's "Storage card busy".
      Still to try: the remover with storage in.
    - **Work printer 11-25: after a cancelled install (stick pulled),
      the installer's "Cancelled" box and a black block stayed over the
      Klipper home page.** The screen app writes only the pixels that
      changed since its own last frame. **Fixed in `0e557d4`:** full
      repaints at every touch, every 5 s in the app's first minute,
      every 60 s after that. **Tested 11-25 on the dev DP200:** a fake
      framebuffer (box stays without a repaint, gone with one), then the
      real panel: the new app installed (old one kept as
      `dp200_screen.py.before_repaint`), a box drawn on `/dev/fb0` was
      gone after 49.6 s (the 60 s repaint). **Work printer 11-25
      (`0be1aace`): a cancel returned to the screen app, but the
      "Cancelled" box flashed back every few seconds** until the
      installer ended tinydebug at 20 s (it redraws its window). **Fixed
      in `6239434`:** the screen app writes `/run/dp200/screen.drawn`
      after its first frame; installer and remover end tinydebug as soon
      as it is there (20 s at most) and request a full repaint
      (`/run/dp200/screen.repaint`). Dev DP200: marker 6 s after the
      restart, a foreign box gone 0.62 s after the request. Payload
      `9b781a1f` (build `6239434`) and new `.she` files in the release
      folder; `0be1aace` and its `.she` files kept in `old_0be1aace/`.
      **Left:** a cancel on the work printer with them.
    - The dev printer answers on WiFi, 10.10.0.21 (Ethernet .147 is
      down), with SSH since 11-24 (item 50).
50. **Dev DP200 SSH** (owner 11-24): built (`rc.dp200` start_ssh,
    `dropbear-bin` in the root builds, `tools/dev_ssh_setup.sh`, key pair
    in `D:\DP200\backup\keys\sindoh_dp200_ecdsa`). **Running on the dev
    DP200 since 11-24:** `ssh -i ...sindoh_dp200_ecdsa -p 2222
    root@10.10.0.21` (known_hosts in the keys folder); its NAND root has
    no apt, so Debian 13's armel `dropbear-bin`, `libtomcrypt1` and
    `libtommath1` were copied in (checked against Debian's SHA256).
    `rc.dp200 restart` over SSH keeps the session; it starts again after
    a reboot. The payload repack (`tools/payload_repack.py`) refuses SSH
    keys the same way as `make_payload.sh`; `e5a4dd83` passed. Left: a
    `make_payload.sh` build on the card root, when one is next made.
48. **Reboot and power off from Mainsail, every model** (owner 11-23:
    people will want to restart their printer remotely). Moonraker runs
    `sudo reboot` / `sudo poweroff` inside the Klipper root, which
    cannot restart the machine. Built 11-23, tried on the PC only:
    `dp200-power-request` (in `install/rootfs/usr/local/sbin/`,
    installed as `reboot`, `poweroff` and `halt` ahead of the system's
    own) writes the same request the touch screen's POWER page writes;
    a sudo rule lets Moonraker's user run it; a root without sudo (the
    1X card) gets a stand-in. Open:
    - 1X: reboot through Moonraker's API worked 11-23. Still to try
      (owner present): nothing; Shutdown from Mainsail showed the
      "safe to turn off" frame 11-27. The screen's POWER page: 11-27 the first power off
      hung on "Switching off..." (halted, power on: the power board
      ignores GPIO 158 without a button hold). Now it shuts down,
      shows the DP200's "It's now safe to turn off your printer" and
      answers the next hold; that switched off 11-27.
    - DP200: in the v0.1.2 test payload (helper, the three links, the
      sudo rule). **Dev DP200 11-24 (our kernel): `reboot` over SSH and
      Moonraker's reboot request (Mainsail's menu) both rebooted it**;
      `init.mainline` now names itself `init`, and Moonraker no longer
      reports a container. **Shutdown (Moonraker's request) halted it,
      then the kernel's hang watchdog reset the board ~30 s later** (no
      one touched it; serial log 11-24): the debug `hang_wdt` in the
      dev printer's mtd0 kernel, whose own comment says so. Stock 3.2
      (the stick release) has no such watchdog. For the end-goal kernel:
      switch the hang watchdog off on power-off/halt (a sys-off handler
      in `timer-mv61x0.c`), or leave `hang_wdt` out of the release
      kernel's bootargs (a new mtd0 write: owner OK). Left: Shutdown
      on stock 3.2 (work printer), the menu click in Mainsail itself.
      The kernel fix is in sindoh-kernel `522c6c9` (a reboot notifier
      stops the watchdog on halt and power-off): compiled only; build an
      image on the build box, RAM-boot it and test Shutdown before any
      mtd0 write (owner OK).
    - The planned 1X install that boots our system directly (stage 7)
      keeps this path: only the helper behind the request file changes.
42. **1X speaker** (owner 11-21: use it for tones or tunes, not only the
    beeper): USB audio card 0 + amplifier enable GPIO 180, stock plays
    MP3s with mplayer ([sindoh: 1x_stock_routines.md](https://github.com/catawalks/sindoh/blob/main/docs/1x_stock_routines.md),
    "The speaker"). **Built and run 11-24:** the fork's
    `klippy/extras/sindoh_sound.py` (`[sindoh_sound]` in
    `x1_printer.cfg`: `PLAY_TONE`, `PLAY_TUNE`, `PLAY_SOUND TTS=` or
    `FILE=`) leaves a request in `/run/dp200/sound/`; `x1_web.sh`'s
    `soundd` plays it with stock's mplayer, amplifier on only while it
    plays. A tune and a voice file played (exit 0); the owner to say how
    it sounds. Open: use it (print done, errors, filament runout), the
    volume, and the DP200 (beeper only, no speaker).
38. **One installer for every model** (owner 11-20: no per-model
    releases; the installer reads the machine it is on and sets it up).
    Each firmware line (RODIN_, RODUP_, the 6270 models) is treated as its
    own target, possibly with its own mainboard ([docs/other_models.md](https://github.com/catawalks/sindoh/blob/main/docs/other_models.md)).
    Model facts so far are from Fredrik Gustafsson's 3DWOX 1
    ([docs/3dwox1.md](https://github.com/catawalks/sindoh/blob/main/docs/3dwox1.md), "Later findings"), not our printers.
    - Done 11-20, untested on a printer: the installer writes
      `dp200_machine.cfg` with the motor currents from the printer's own
      karas.db (CONF_ENGINE_PWM NO=4). First run: the next work-printer
      upgrade (check the file and the BusyBox awk output; expect
      0.425/0.6/0.65/0.75 only if its offsets equal the dev printer's).
    - Model from the firmware tag: accept `RODUP_` (3DWOX 1) as well as
      `RODIN_` in the installer's firmware check, `dp200-start.sh` and the
      screen header; 3DWOX 1 sticks need `_update_rodin_up` and AES
      packing (sindoh docs/other_models.md), and it has 34.5 MB free on its root.
    - Partitions (checked 11-20 from the update files): the 3DWOX 1's
      Sindoh update script is byte for byte the DP200's, with the same
      kernel load (0x40000, 0x7C0000); its kernel is a 2018 rebuild of the
      same 3.2.0-g67a8e16 source (same size, no driver or board string
      differs). Its `/proc/mtd` (Fredrik) has the DP200's mtd0-6; mtd7/8
      are most likely gluebi copies of the two attached UBI volumes, which
      both kernels build in. The stick install writes files on the mounted
      root, so it needs no raw partition knowledge. **Confirmed on a real
      unit** by Sebastian Schmidt's 2021 3DWOX 1 dumps (`3dwox1_2021/` in
      catawalks/sindoh; sindoh docs/3dwox1.md): the DP200's mtdparts exactly, and
      mtdblock7/8 = the gluebi copies of the UBI volumes. **Asked of
      Fredrik (11-20, owner sends):** `df /`, the size of the Sindoh app
      and WebKit (will Klipper fit?), `ubinfo -a`, the U-Boot block md5,
      his karas.db motor row, what holds `/dev/ttyS2`, the bank 2
      registers, a mainboard photo, and his OK for GPLv3 on his notes.
    - Driver board: detect A4982 vs TMC2224 (GPIO bank 2 pin 0, as stock)
      and, for a TMC2224, set it up the way stock does over its UART. First
      settle what `/dev/ttyS2` is (power-management MCU in our
      hardware_notes vs the TMC2224 UART in his audit).
    - More stock values worth reading per printer (stock_routines.md has
      the tables): the Z/E current variants (`MOTOR_PWM_ZOFFSET_DOWN`,
      `EOFFSET_UNLOAD`), PID gains, leveling positions.
    - `MESH_ADAPTIVE` (opt-in macro, 11-20) and `PRINT_START MESH=0`: not
      yet run on a printer.
    - 1X (owner's, surveyed 11-20, [docs/1x.md](https://github.com/catawalks/sindoh/blob/main/docs/1x.md)): the first
      6270 data. Next for a port: the UPC memory map on the 6270, what the
      stock engine talks to on `ttyS2`, how Marvell's stepper/dcmotor
      drivers relate to the UPC, and heater/thermistor wiring. A serial
      console on its `ttyS0` would help.

44. **Screen app** ([docs/touchscreen.md](docs/touchscreen.md)).
    - **Buttons act through config macros** (owner 11-22: no per-model
      code per button; a missing macro shows "not set up yet"). Still
      coded in the app: the filament presets and temperatures, the 1X
      filament page's sensor names, the cool-down command list, and
      which pages are off on the 1X. Move them when those pages are
      next touched.
    - **Lamp wake waits behind the G-code queue** (owner 11-22):
      `SCREEN_WAKE` did not switch the lamp on until a heat-up had
      finished. Idea: a small module in the fork that switches an
      output at once on a web request; the config still says what the
      timeout covers. To decide with the owner.
    - **1X power button** (owner 11-23). The power circuit sends one
      pulse (GPIO 116 low about 3 s) after a hold of about 3 s, and
      nothing more however long the button is held; a tap never
      reaches Linux. The first design (keep holding 3 s more to shut
      down) could not work: owner's test 11-23, the countdown stuck
      at 1. The second design (hold again on the POWER page) was
      rejected by the owner 11-24. Now (11-24, on the printer): one
      hold = "Powering off in 3 s" with CANCEL, then power off; a
      running print or move gets the emergency stop at once (the
      owner uses the button as the e-stop on stock). **Owner present:**
      a hold with CANCEL, a hold to the end (first real power off,
      GPIO 158), and a hold during a print. The screen log says "power
      button held: power off in 3 s" with the time.
    - **The R4 core** (PC_DEBUG2): studied from the PC 11-24 (sindoh
      `docs/1x_r4.md`). It does not reach the power board; the only
      link is GPIO 116 in and 158 out. A real press signal would need
      a hardware change (owner's call; nothing planned).
    - **1X updater:** Mainsail lists the card's Klipper checkout as
      invalid (detached, untracked files). Do not use its "recover"
      there; the stage 7 install will have no checkout.
    - WiFi set-up from our screen on the 1X waits for stage 7.
    - The lamp fix of 11-22 (run `SCREEN_TIMEOUT` again after a
      Klipper restart) is tested on the 1X only.
