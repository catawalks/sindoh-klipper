# 2X: port plan

**Status (2026-12-05): Klipper prints on the owner's 2X with both
heads**, from partition 4 of Sindoh's SD card, started by hand after a
stock boot ([STATUS.md](STATUS.md), "2X"). Open: what starts it at
power-on, and the owner's print tests (TODO). The page below is the
plan as written on 2026-11-28, when the stock 2X had been read and
Klipper had not run on it. What was found is
in sindoh [`docs/2x.md`](https://github.com/catawalks/sindoh/blob/main/docs/2x.md).
This page is the plan that follows from it. The 1X pages it builds on:
[1x_port_plan.md](1x_port_plan.md), [1x_install_plan.md](1x_install_plan.md).

## What the 2X is

- The owner's 2X is the older board of the family (stock calls it
  "Prime_r1"; `/sys/kernel/board_name` says `TOC`): the 1X's hardware
  with a NAND chip where the 1X has its eMMC. Its live device tree is
  the 1X's node for node except for the NAND.
- It boots from NAND (UBIFS root, 42 MB free) like a DP200. There is
  no eMMC and no `/userdata`. Sindoh's factory SD card sits in the
  card socket, unmounted.
- Its engine settings (speeds, temperatures, routines) are the 1X's.
  It has two heads: X1 homes on the right, X2 on the left (the 1X's
  only head is the X2 one).

## What carries over from the 1X unchanged

- The firmware (`klipper_x1_fm.bin`, `klipper_x1_io.bin`, fork
  `sindoh-dp200`): same SoC blocks. It already keeps all eight motor
  slots and both nozzle heater channels.
- `upctool`, the TMC set-up (`tools/x1_tmc.py`: one UART, select on
  146/147/149, gate 152), the thermistor tables, the motion limits,
  the bed, Y and Z sections, the lamp, beeper, level sensor and
  probe.
- The screen app, Moonraker, Mainsail, the camera, the sound helper,
  the network scripts.

## What differs (config and scripts)

| Item | 1X | 2X (this board) | State |
|---|---|---|---|
| Back left exhaust fan enable | GPIO 112 | GPIO 126 | from stock's table, not switched yet |
| Its lock input | 114 | 128 | same |
| Extruder entry filament sensors | 120, 121 | 134, 135 | same |
| Power button line | 116 | 130 (answer still 158) | same; the screen app already uses 130 on this board |
| GPIO 69 "nozzle voltage" | held high | not there: must not be defined | 2X engine has no such pin |
| Board check in our scripts | `1X_r1` | `TOC` | `x1_boot.sh`, `x1_hook.sh` refuse this board today (safe) |
| `/userdata/klipper` (root, flags, keys) | eMMC | does not exist | see "Where it lives" |
| Stock power-off | plain | remounts `/` read-only, drops GPIO 111 ("write-protect") | to be copied by our power-off helper |

**Stock's watcher (read 2026-11-28, sindoh `docs/2x.md`).** On this
board `/recovery/recovery.check.sh --post-process-integrity` checks
every 60 s that the motion program, `UIManager` and `appBrowser` run.
When one is gone it writes a stamp to the NAND root, and the next
start is a long file check; with `/` read-only it asks for a recovery
boot from Sindoh's SD card. The 1X scripts freeze the 1X's watchdog
(`recovery_watchdog.sh`), which does not run here. **The 2X takeover
must stop this watcher first**, and our power-off helper must not
leave `/` read-only while it is alive. `x1_stop.sh` does this since
2026-11-28: on any board but `1X_r1` it freezes the watcher
(`kill -STOP`), checks that it is frozen, and stops nothing
otherwise. The freeze alone was tried on the 2X the same night
(state S, T after the freeze, S again after `kill -CONT`; no stamp
written); the rest of the script has not run there.

Second head, expected from the 1X work and the 2X's live registers;
each line needs its own test with the owner at the printer:

| Item | Expected | Why |
|---|---|---|
| Nozzle 2 heater | PWM block 25 | period 1000 like 5 and 28; idle on the 1X, running at 11 % on the idle 2X next to block 5 |
| Nozzle 2 thermistor | ADC select 4 | "open on the 1X" |
| Head 2 fans | PWM blocks 14 and 22, GPIO 225 (`gp_En_NozzleFan[0]`) | did nothing on the 1X; configured and off on the idle 2X |
| Driver enables | X1 GPIO 56, extruder 1 GPIO 53, cartridge feed 1 GPIO 96 | the engine's hold masks pair 56 with the axes, 53 with 96, and 44 with 50 (the 1X's pair) |
| Motor current references | PWM blocks 13 and 23 | run on the 1X without a motor; both at 100 on the idle 2X |
| TMC select codes | 1, 5, 7 | empty on the 1X. The codes are not stock's motor numbers and mean other motors per board: on the 2X 1 = E1, 5 = E2, 7 = C2 (and 0 X1, 2 Y, 3 C1, 4 X2, 6 Z); `tools/x1_tmc.py` header |
| X1 step engine, X1 home sensor line | not known (the sensor's positions are: edge 243.35, home 262.70) | |
| Head 1 filament sensors | cartridge bay GPIO 76, extruder entry GPIO 135 (head 2: 80 and 134) | the 2X's FM program picks them by the enabled driver |
| Head 1 feed encoders | not known | |
| Step generators | X1 its own (block 5, the one the 1X leaves unused); the two extruders share block 3 and the two feeds block 4, picked by the enable | six blocks, eight drivers; the engine always enables one head's extruder and feed together. To be shown by a test |

The database on this printer has `MOTOR_PWM_XOFFSET` -15 (X1) and
`X2OFFSET` 0; Z is +30 (1X: +40). The X value never reaches the motors:
the program overwrites it with the command number before it sends the
offsets, so both X references stay at 100 counts of 200 (read and
emulated 2026-12-29; it fits the idle 2X above). A cold start config
needs 0.5029 for both, not the value for -15.

## The eMMC board (Prime_r2)

`klipper/config/x2/x2_board_r2.cfg` (2026-11-30, not run on one):
the four lines that differ from the NAND board, read from the 2X
firmware's board flag (blind intake run 1) and stock's
`pinconf_r2.sh` / `powerkeyd.sh`: left exhaust GPIO 112 (r1 126), PSU
fan enable 113 (127), extruder-entry sensors 121/120 (135/134), power
key 116 (130; our scripts and the screen app already take 130 on board
`TOC` only). `printer.cfg` has the include line, commented out. Batch
mode passes with and without it.

## Klipper side

Stock's numbers for both heads (homing, wipe ends, purge, load,
unload and bin positions, the tool change sequence, head 2's
offsets, leveling) are in sindoh
[`docs/2x_stock_routines.md`](https://github.com/catawalks/sindoh/blob/main/docs/2x_stock_routines.md),
read from the 2X's motion program with `tools/sindoh_engine_trace.py`.
Head 2's values are the ones `x1_macros.cfg` already holds; head 1
(right) homes in the positive direction, sensor edge at X 243.35,
parked at 262.70, wipes between 257.30 and 231.30 and purges at
252.30.


- Kinematics: `cartesian` with `[dual_carriage]` on X. X2 (left,
  `stepper_x` of the 1X config) and X1 (right) share the rail.
- `T0`/`T1` macros with stock's sequence: park the idle head at its
  end, clean and prime the new one (stock: a full cleaning on the
  first change, a shorter one after, 14.5 or 12 mm of filament and 2
  or 1 mm of "injection"). The cleaning, load and unload macros take
  the head as a parameter (they were written that way for the 1X).
- Second nozzle offsets: X, Y from the XY calibration, Z from the two
  nozzles' own touch heights. Stock stores them in its database
  (`X2_AXIS_COMPENSATION`, `Y_AXIS_COMPENSATION`, `HomeZOffset_NZ2`);
  ours go to `SAVE_VARIABLES` and are applied with
  `SET_GCODE_OFFSET` in the tool macros.
- Stock's "tandem mode" (`M605 S2`, both heads printing copies) maps
  to `SET_DUAL_CARRIAGE ... MODE=COPY`. Later.
- Homing: stock looks at both X home sensors and homes the head that
  is NOT at home first when only one is. Ours must do the same.

## Screen app

Done 2026-11-28 (rendered on the 1X from a side copy, not run on a
2X): the app knows the board (`MODEL` 2X), reads the power button on
GPIO 130 there, its header shows both nozzles when Klipper has an
`extruder1`, and PREHEAT then offers NOZZLE 1 / NOZZLE 2 / BOTH
(`M104 T0`/`T1`).

**Two-nozzle pages, 2026-11-28** (rendered on the 2X from a side
copy, then installed there; no button pressed on the panel yet): a
NOZZLE 1 (right head) / NOZZLE 2 (left head) pick on FILAMENT (its
two switches shown, LOAD and UNLOAD go to that head) and on JOG (X
moves that head); MOVE -> CLEAN asks which nozzle; PID TUNE offers
both nozzles; the bed level result says how nozzle 2's tip stands
against nozzle 1's; the purge count is the fuller bin's; MOTORS OFF
runs the config's `MOTORS_OFF`. For the screen's buttons the 2X
config got the bed-empty question for Z homing (`BED_CLEAR`, as on
the 1X: **Z no longer homes without it**), `BED_FORWARD` and
`EMPTY_BIN`. Still greyed on the 2X ("not set up yet"): UNLOCK
(cartridge latch) and DRYER. Still to do: both cartridges on the
print page, the nozzle XY calibration pages, Z offset per nozzle.

Earlier list (stock's pages show what is needed:
the 1X's stock screen is the 2X's with these parts commented out):

- nozzle 1 / nozzle 2 selector on JOG (which head moves), CLEAN and
  the Z offset page;
- FILAMENT: pick the cartridge first (stock's "cartridge selection"
  page), then load or unload it; both cartridges on the print page;
- calibration: nozzle XY (print stock's kind of pattern, enter the
  number of the straight line, 1 to 11, for X and for Y) and nozzle
  Z; a reset for both;
- PID tuning and the heater checks for the second nozzle.

## Where it lives (owner's decision)

The Debian root is about 920 MB; the NAND root has 42 MB free.

1. **USB stick as root** (our recommendation for the bring-up): an
   ext4 partition on a stick holds the root; a stick script starts it
   the way the remote shell starts today (warm takeover after stock
   is up, as on the 1X before 11-27). **No NAND write at all**, and
   pulling the stick gives a stock printer. Cost: a stick stays in.
2. **Partition 4 of Sindoh's card, where it is** (owner's idea,
   2026-11-28). The card's fourth partition is 6.6 GB with no file
   system, and nothing of stock's uses it; the first three hold the
   recovery boot and stay as they are. Our root (about 920 MB) fits
   seven times. Cost: one `mkfs.ext4` on that partition, which is a
   write to Sindoh's card (owner's OK; the card's used part is
   backed up on the PC first). The printer need not be opened. The
   partition was scanned in full on 2026-11-28: nothing of value in
   it (sindoh `docs/2x.md`), but the card's last sector holds 512
   unexplained bytes, so make the file system a few MiB shorter than
   the partition. **Done 2026-11-28 (owner's OK):** ext4, label
   `klipper2x`, 1729792 blocks of 4 KiB (4 MiB short of the
   partition's end), made with the printer's own `mke2fs 1.42.13`
   and `-E nodiscard`; 6.3 GB free. Afterwards the boot area and
   partitions 1 to 3 and the last 1 MiB had the md5s from before,
   and stock ran on undisturbed. Mount it by label. **It holds a
   copy of the 1X's Klipper root** (`root/`, 2026-11-28, 1.0 GB,
   every file's md5 equal to the archive pulled from the 1X; the
   archive is on the owner's PC, `2x_files/root_from_1x/`). The 1X
   printer configs in it are renamed `*.1x` (config folder and
   `stage/`) so that nothing can load them on this board; a
   `README.txt` at the top says so. Nothing starts it, and it is
   left unmounted. `stage/` there also has `x2_stage4.cfg` and the
   start script with its board check (on any board but `1X_r1` only
   `x2_*` configs start, the 1X config files are not copied in and
   the 1X's motor driver tool is not run). Look-only start, when the
   owner says so: mount the card at `/tmp/k2x`, then
   `X1_ROOT=/tmp/k2x/root sh /tmp/k2x/root/stage/x1_stage4.sh start x2_stage4.cfg`.
   Not run yet. It
   still needs something to start us after each power-on: a stick
   script, or the hook of 4.
3. **Our card in the SD socket** in place of Sindoh's factory card.
   Needs the printer opened, and the factory card kept safe (it is
   stock's recovery image; a copy of such a card is already on the
   PC). Read 2026-11-28: in normal running stock does not mount
   the card, but its recovery script asks the card what it is, and
   its card utility can format partition 3 as an encrypted volume.
   A card of ours would have to keep partition 3 free for that, and
   with it in the socket the printer has no card recovery (stock
   then says "Please Use USB Tool").
4. **A boot hook in the NAND root** (`/etc/init.d/S99klipper`, one
   small file, as on the 1X) so that 1, 2 or 3 start without a stick
   script. This is a NAND write: the owner's OK, and only after the
   warm takeover has proven itself.

Not planned: our own kernel, or anything in the U-Boot blocks or
environment.

## Order of work

1. Serial boot capture (the cable is on the 1X; swap needed).
2. Done 2026-11-28: the 2X's two motion-core programs emulated on the
   PC. Their start-up is the 1X's, except that the FM program sets
   up GPIO 134/135 where the 1X's sets up 120/121.
3. **Done 2026-11-28: the warm takeover with the look-only config**,
   from the card's partition 4 (`X1_ROOT=/tmp/k2x/root`):
   `x1_stop.sh` froze stock's watcher, stopped the motion program and
   left the heater outputs off; the 1X firmware (fork c9887565) runs
   on both cores; Klipper is ready with `x2_stage4.cfg`. Read: both
   nozzle thermistors (ADC select 4 is head 1's, as expected), the
   bed, all four filament sensors, head 2's X home. `x1_web.sh` then
   started Moonraker, Mainsail on port 80, the camera and the screen
   app (which shows its waiting page on a bring-up config). No
   recovery stamp was written. Not run on the 2X yet: our power-off
   and reboot path.
4. **Done 2026-11-28: all eight drivers answer** (`x1_tmc.py scan`
   and `read`, selects 0 to 7; the select and gate lines are the
   1X's). As stock left them: 16 microsteps by the pins, GCONF 0x101
   (stealthChop) on six, 0x105 (spreadCycle) on select codes 1 and 5,
   PWMCONF 0xc80d0e24. Stock's set-up routine, read 2026-12-11: for
   its motors 0 to 7 TPWMTHRS 58 and IHOLD_IRUN 0x1f00, GCONF 0x105 on
   motors 4 and 5 (E1, E2), nothing else. Its select routine writes
   the motor number with GPIO 146 as the high bit, so E1 and E2 are
   codes 1 and 5 of our tool: the reading above. **The tool has a table
   per board since 2026-12-11** (code 3 is Z on the 1X and C1 here, 6
   is Z here). `x1_tmc.py check` passes on the dev 2X with the 2X
   table (all eight as stock leaves them), and a 2X start runs it.
   `setup` for a 2X cold start writes stock's three registers, and
   microsteps by register as on the 1X; it has not run on a printer,
   and refuses on the eMMC board (select lines not tried there).
5. **Done 2026-11-28, owner watching: fans, lamp and heaters.**
   Head 1's part fan is PWM 22, its hot end fan GPIO 225, its heater
   PWM 25 with ADC select 4; head 1's X home sensor is GPIO 74 (hand
   test). Configs: `x2_stage5.cfg`, `x2_stage6_heat.cfg`. Open: the
   three new motors. X1 is step engine 5 by the pin pattern (the
   firmware has five: `SMOT_COUNT` and the pin bases must grow); how
   E and C are shared between the heads is to be recorded under
   stock with `regwatch` while the owner jogs and feeds head 1.
   **Recorded under stock 2026-11-28** (`regwatch`; sindoh
   `docs/2x.md`): X1 is engine 5 (step 54, dir 55, enable 56); the
   two extruders share engine 3 and the two cartridge feeds engine
   4, step and direction pins included, and the enable line picks
   the head (53 and 96 for head 1, 44 and 50 for head 2). So: fork
   commit ad46d90cc (six engines; built, files in
   `1x_files/fw_ad46d90c/`, **not yet run on a printer**, `FORK` not
   moved yet) and a draft config, `klipper/config/x2/printer.cfg`
   with `x2_printer.cfg` and `x2_thermistors.cfg`: head 1 is
   `[stepper_x]`/`[extruder]`/T0, head 2 `[dual_carriage]`/
   `[extruder1]`/T1; one extruder stepper and one feed stepper
   without enable pins, four `[output_pin]`s for the enables,
   switched by T0/T1 with `SYNC_EXTRUDER_MOTION`. The draft passes
   Klipper's batch mode against the new firmware's dictionary
   (run in the 1X's Klipper environment). Not run on the 2X.
   **First moves and homing, 2026-11-28 (owner at the printer, bed
   empty):** fork ad46d90cc and the draft config run on the 2X. Small
   FORCE_MOVEs showed all four directions right (X1 on engine 5
   included). `G28 X` homed head 1 then head 2 once
   `homing_retract_dist` was 25 (a parked head stands inside its
   sensor's zone), then `G28 Y` and `G28 Z`. Open: `FORK` to
   ad46d90cc (the 1X has not run it), the extruder and feed motors,
   moves between the limits, the stations, the 1X's macros for two
   heads, the screen.
   **Leveling touches, first try 2026-11-28** (`BED_LEVEL` in
   `x2_printer.cfg`, head 1 at 150 C, no wipe and no scrub): the
   nozzle contact sensor works and the back notch is where stock's
   point says, but six touches there read -1.41, -1.50, -1.52, -1.45,
   -1.34 and -1.22: far outside the 0.05 mm tolerance, so the run
   stopped at the first point (heater switched off and bed lowered
   by hand afterwards: a macro that stops on an error leaves the
   heater on). The nozzle had just been loaded and was not wiped;
   stock wipes on the flap and scrubs on the bed before it measures.
   Next: head 1's wipe (from the right, moving left: owner's rule
   for the flaps) and scrub, then measure again.
   **With wipe and scrub, same day** (`PARK_HEAD1`, `WIPE_HEAD1`,
   `NOZZLE_SCRUB`; owner watching, the wipe looked right): the run
   completed. Back notch -0.734, -0.738, -0.740; front left -0.945,
   -0.923, -0.907; front right -1.712, -1.339 (rejected), then
   -1.220, -1.203, -1.188. Report: front left 0.19 mm and front
   right 0.47 mm lower than the back. The back notch reads about
   0.46 mm higher than the 1X's (-1.2): Z 0 here is not measured
   yet. The scrub path is the 1X's mirrored, not stock's recorded
   one. Not done: the wheels turned and measured again, head 2's
   single touch, the click size on this printer.
   **Two heads, as stock does it, same day** (`BED_LEVEL`, commit
   8f59720 on; owner watching; the scrub first run in the air with
   `NOZZLE_SCRUB Z=10`): both nozzles at 150 C, each wiped on its own
   flap, both scrubbed at once with the X carriages in MIRROR mode
   (head 2 at 228 minus head 1's X; never closer than 109 mm), three
   notches with head 1 and the back one with head 2. After the owner
   turned the wheels as the first run said: back -0.769, front left
   -0.891, front right -0.882 (every point's three touches within
   0.012 mm); **nozzle 2 at -0.788, its tip 0.019 mm higher than
   nozzle 1's** (stock's stored difference on this printer: 36 steps,
   0.014 mm). One more click on each wheel, measured again: back
   -0.769, front left -0.803, front right -0.791: **both front
   points level with the back (-0.03 and -0.02 mm)**; nozzle 2
   0.026 mm higher. One click moved a front point about 0.09 mm in
   this run and about 0.18 mm in the one before: the click size is
   not settled. `stepper_y` needs `homing_retract_dist: 10`. Open: the
   paper test for Z 0, the click size on this printer, the screen
   app's `SCREEN_WAKE` (not in this config yet).
   **Z 0 by paper test, same day** (owner; head 1 at 150 C, bed
   center, after the leveling): the paper dragged at Z -0.065 with
   `position_endstop` 1.255, so 1.320 below the sensor's trip point;
   with the 1X's rule (the drag point is Z 0.1) `position_endstop`
   is **1.420** (`klipper/config/x2/printer.cfg`). Stock's database
   puts the surface at 1.845, from an older bed height; its 1.255 is
   `HomeZOffset` on stock's own scale, not a switch height
   ([model_intake_results.md](model_intake_results.md), "Stock's ready
   height and print surface"). The notches are about 0.6 mm below the
   print surface on this printer (1X: about 1.2). Not printed with yet.
   **A faint whine under our system (owner, 2026-11-28), narrowed
   down, not solved.** Each fan alone: silent. Each axis motor
   powered and standing still: only head 1's X (driver 0, step
   engine 5). On that driver, with the owner listening each time:
   holding current 31, 10 and 0 of 31 (needs `pdn_disable`, GCONF
   0x141: with stock's 0x101 on this board IHOLD is ignored and the
   motors hold at full current) made no difference; stealthChop
   against spreadCycle made no difference; the step engine is idle
   while it holds (no edges, registers equal to engine 0's). So not
   the fans, not the current, not the drive mode, not stray steps.
   Left: that driver or motor itself, or something loose at the
   right head (the printer has screws missing). Stock releases the
   motors when idle, ours holds them for 10 minutes. To compare:
   listen under stock right after it homes. Driver settings were put
   back each time (GCONF 0x101, IHOLD_IRUN 0x1f1f).
6. **Tool change, load, unload and cleaning macros, 2026-11-28**
   (`x2_printer.cfg`): `T0`/`T1` (`TOOL_CHANGE`) after stock's
   sequence (bed down 5 mm, the leaving head to its wall, enable
   lines and heater switched, the new head primed and wiped at its
   own station during a print, bed back), head 2's offsets
   (`SECOND_NOZZLE_OFFSET X= Y= Z=`, kept in `x2_variables.cfg`,
   added while head 2 is active), `LOAD_FILAMENT` and
   `UNLOAD_FILAMENT HEAD=1|2` (the 1X's routines; head 1's lengths
   from the stock recording, head 2's the 1X's), `CLEAN_NOZZLE
   HEAD=`, a bin count per head, `JOG ... HEAD=`. **Dry run the same
   day, cold and in the air, owner at the printer:** tool changes
   both ways with the wipe, the offsets on and off, wipe-only
   cleaning of each head, jog per head: all as intended. Not run:
   anything that feeds filament (load, unload, prime, purge), and a
   change during a print. Open: head 2's two filament pick-ups (no
   jam check there yet), stock's 2 mm "injection" after the prime,
   the sign of the X and Y offsets against stock's calibration
   pattern, `PRINT_START`/`PRINT_END`/`PAUSE`/`RESUME` for two heads
   (`PRINT_START` must run `_TOOL_RESET`), stock's rule of homing
   the head that is off its sensor first.
7. Screen pages for the second head.
8. Decide between the storage options above.
