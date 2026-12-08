# 7X and 5X: port plan

**Status (2026-11-30): derived.** Nothing here has run on a 7X or a
5X; we own neither. The firmware facts come from two independent
intakes of Sindoh's `RODNH_210602_1` package that agree on every
must-item of the procedure's coverage list
([model_intake_results.md](model_intake_results.md), "The 7X and the
5X"; working files local, `intake_7x_a/`, `intake_7x_b/`). The
hardware facts below marked **(owner)** come from photos of units for
sale and from Sindoh's own marketing and manuals (owner, 2026-11-30).
The 1X and 2X plans this builds on: [1x_port_plan.md](1x_port_plan.md),
[2x_port_plan.md](2x_port_plan.md).

## What the 7X and 5X are

- One firmware line, one board (`H_r1`, eMMC), two model codes:
  7X `RODIN-HH`, 5X `RODIN-HL`. The only firmware difference either
  intake found is the print area.
- **Build volume (owner):** 7X 370 x 390 x 450 mm in dual-nozzle
  mode, 380 x 390 x 450 mm in single-nozzle mode; 5X 350 x 350 x 350
  mm.
  The firmware agrees: 7X X 10-380, Y 0-390, Z to 452.5 mm; 5X X and Y
  20-370, Z to 352.5 mm.
- **Two independent heads** on two carriages (X1 homes left at
  -59.5 mm, X2 right at 449.5 mm), each with a **BLTouch-type probe on
  the head** (owner; firmware: signal GPIO 79 / 81, servo on PWM
  channels 0 / 2).
- **Three Z screws: front left, front right, rear center (owner)**,
  driven by three motors on one stepper engine with an enable line
  each (38, 41, 47). Stock trams the bed by enabling only one or two
  of them (three-point tramming at (96.6, 51.8), (346.6, 51.8),
  (221.6, 301.8) mm, which fits the screw positions), then measures a
  5 x 5 grid ("active leveling").
- **Heated chamber with its own heater (owner).** The firmware has a
  chamber temperature sensor (ADC input 10, its own table) and a
  chamber relay (GPIO 192) but no heater channel or target command:
  the relay is the heater's switch, by elimination. To be confirmed by
  a unit.
- **Extruders both Bowden and direct drive (owner):** a feed motor
  pushes the filament through a Bowden tube and an extruder on the
  head drives it into the nozzle (firmware: feeds C1/C2 on stepper
  block 3, extruders E1/E2 on block 4). This differs from the 1X and
  2X (owner): there the filament goes through an intake drivetrain, a
  Bowden tube to the extruder drivetrain and sensor pack at the rear
  of the chassis, and a second Bowden tube to the head; no extruder on
  the head. Each 7X head also has a pressure motor (PE1/PE2, current
  on PWM 31).
- Filament motion is measured by two **I2C optical sensors** read by
  the IO core, not by the encoder wheels of the 1X/2X.
- Screen: **10.1 inch, 1024 x 600, landscape**, Goodix GT928 touch.
- No CPU-count fuse write in any script of this package.

## What carries over from the 1X / 2X

- The SoC (88PA6270 "granite2", same kernel 4.2.8, eMMC as on the 1X):
  our firmware build for the 1X/2X, `upctool`, the TMC set-up tool (one
  UART, other select lines), the network scripts, Moonraker, Mainsail.
- The install method of the 1X: system on `/userdata`, or a
  run-from-USB stick of the same form (two partitions, grows on first
  start). The stock guards to respect are the 1X's (watchdog,
  `recovery_watchdog.sh`, `recovery.check.sh`).
- Two heads with shared engines and enable lines picking the head: the
  2X's dual-carriage config is the pattern.
- The filament sequences' logic: the 7X's load and unload use the same
  stages as the 1X/2X (run-on 240 mm after the bay switch, 50 mm for
  FLEX, PVA, PVA+).
- The exhaust rule (slicer wins, stock's rule as fallback), adapted to
  the 7X's fans.

## What is new

| Item | 7X | Work |
|---|---|---|
| Core programs | its own (IO 25,000 B, FM 27,281 B); a preload of 92 KB; different block places | our firmware replaces them: no stock values carry over, but the probe and readers handle them (three tool fixes on the way) |
| Stepper blocks | X1 5, X2 0, Y 1, Z 2, feed 3, extruder 4 | new pin map in the config; the firmware's six engines suffice |
| Three Z motors | one engine, three enables | Klipper's `z_tilt` needs separate step lines, which the hardware does not have. Tramming as stock does: a macro that enables one or two Z motors and moves them; a measured mesh (`bed_mesh`) for the rest |
| Probes | two BLTouch-type, servo on IO PWM channels 0/2 (20 ms, 650/1470/2190 us), signal GPIO 79/81 | Klipper's `[bltouch]` needs a servo output: firmware support for a 20 ms PWM on those channels, or a `[servo]` on them; one probe per tool (Klipper has one probe object: switch by tool, or the active head's probe only) |
| Chamber | sensor ADC 10, relay GPIO 192 | `[heater_generic chamber]` with bang-bang control on the relay and a thermistor table from `adc_ch`; limits to set (stock's are not in the firmware) |
| Optical filament sensors | PAT9125 type on the IO core's I2C (addresses 0x75, 0x73) | firmware support to read them, or leave them out at first (no jam check, as the 2X's head 2) |
| Pressure motors | PE1/PE2, current PWM 31, engine Unknown | leave alone at first; read stock's use before driving them |
| Fans | ten outputs (two hot-end fans each head, part fans, two exhaust, board fan, PSU fan) | map all; PSU fan as on the 1X (runs with heaters) |
| Per printer | Y, Z and E steps per mm times database factors; high-power units (serial number) run the active carriage's X at a higher current | the installer reads the factors and the serial rule, as the 2X's Y factor |
| Screen | landscape 1024 x 600 | a landscape layout for the screen app |

## Macros (`klipper/config/x7/x7_macros.cfg`)

Written 2026-11-30 after the 2X's, with the 2X's head numbering (head 1
= left = T0, head 2 = right), so the screen app's two-head pages work
unchanged. In: part fans (M106/M107 to the active head, P3 = exhaust),
stock's 7X exhaust rule (material group by chamber temperature) as the
fallback behind the slicer, M141/M191 for the chamber, tool change with
the extruder, feed and pressure motor enables per head and stock's wall
parks (X1 -64.5, X2 454.5), head 2's offsets, homing in stock's order
(Z, Y, X) behind the bed-empty question, BED_TRAM (three-point tramming
by moving one Z motor alone; which enable moves which screw: CHECK),
JOG, lamps (three), screen timeout, motors off. Batch mode runs them.
Part 2 (2026-12-01), from stock's routines as run c read them (local
`intake_7x_c/7x_routines_c.md`): the stations (purge X1 -26.5 / X2
416.5, wipe strokes, park at the walls, Y 320 for cleaning), stock's
nozzle cleaning (G200: purge 30 mm at 4 mm/s, retract 20 at 80, wipe
twice), the tool change prime (+20 at 80, +2 at 4, wipe) during a
print, the high X current on the printing head for high-power units,
load and unload by stock's sequence (lengths without the optical
sensors: CHECK), PRINT_START / PRINT_END / PAUSE / RESUME /
CANCEL_PRINT after stock's (end: retract 15, bed down 150, Y 245, both
heads to their walls), EMPTY_BIN. Corrected the same day from run c:
BED_TRAM (the screws stand at (221.6, 516.8) rear center = Z1 gpio38,
the reference; (6.6, -101.7) front left = Z2 gpio41; (436.6, -101.7)
front right = Z3 gpio47; the probed plane is taken to the screws), the
exhaust groups (ABS, ASA / PLA and the RIZE materials / all else), the
door's sense (1 = open). Batch mode runs every macro that does not wait
for a temperature, on the 7X and the 5X.
Config additions the same day: the pressure motors' enables (GPIO
53/44), the cartridge clutch lines (177/174), the door switch (181,
reported only until its sense is read), the top and right lamps, the
beeper, the three Z enables as output pins.

## Filament sensing (2026-12-01, runs a and b on the 7X again)

- **Lengths** (local `intake_7x_b/fila_lengths.md`): load feed at most
  2 x 1000 mm, unload until the extruder switch reads empty (at most
  2000 mm), then a fixed 430 mm and the 240 mm run-on (50 for FLEX, PVA,
  PVA+): stock has no bay-switch stage on unload. Stock unloads at
  65 C (140 C for the soft materials): a cold pull. In `x7_macros.cfg`.
  Still open: the head stretch (stock: at most 280 mm to the head
  sensor, then a count whose mm are unknown).
- **Optical sensors** (PAT9125 type; local
  `intake_7x_a/optical_sensors.md`, with a spec for an MCU module): on
  the IO core's I2C controller 0xd4011000, addresses 0x75 (head 1) and
  0x73 (head 2), init and poll registers read; stock uses them only for
  the slip/jam check EC602 (fewer than 20 counts, 10 for soft
  materials, per 7.6 mm of extrusion). **Needs a firmware module**
  (I2C on the UPC IO core) and a host check: not built.
- **Edge counters:** stock's load stages (L3b/L3c) and the runout check
  EC401 count the sensor block's channels 1 and 2 (0xf9301000 + 0x204),
  not the optical sensors. Our firmware reads that block as `dsens`
  pins (the DP200's encoder is `dsens7`), so a `feed_encoder` on the
  right channel may give the 7X its load end and runout checks without
  new firmware. Decoded 2026-12-01 (local `intake_7x_a/edge_counters.md`):
  cartridge 1 = channel 2 (`dsens2`), cartridge 2 = channel 1
  (`dsens1`), "likely" (the pads are not in the firmware); counts per mm
  only bounded. In `x7_macros.cfg` as `[feed_encoder cart_head1/2]`, the
  load feed's jam check (30 mm without motion; needs no counts per mm).

## Storage

The 7X boots from eMMC (`/dev/mmcblk0`), read from both intakes
(`update.sh`, `fstab`, `start_recovery.sh`): p1 boot loader (MiniLoader,
r4, U-Boot, env; read-only), p2 root (ext4), p3 `/systemdata`, p4
extended, p5 recovery (kernel and device tree for a recovery boot), p6
`/userdata` (also `/FilesStored` when there is no SSD), p7 reserved;
`mmcblk0boot0` holds the MiniLoader image, `mmcblk0boot1` the U-Boot
env. The device tree also enables a NAND controller and SATA (AHCI);
the scripts carry a stale NAND path and an optional internal SSD
(`media_format.sh`: LUKS, four partitions; `remount_media.sh` mounts a
non-rotating disk as storage). The eMMC's size is not in the package.
The stick writes none of it.

## The run-from-USB stick

The 1X's stick (`install/x1/usb/`), made to start on board `H_r1` too.
Why it carries over: the 7X runs the same stock kernel (Linux 4.2.8)
and UPC module family as the 1X and 2X, its UPC data memory is at the
same address (0xf9880000), its heater outputs are the same PWM blocks
(5, 25, 28), and its stock `/app/auto_update.sh` runs every
`unmistakable*` file in the stick's `_update_rodin_h` folder (AES, the
H key), as the 1X's does in `_update_rodin_1x`.

- **Start file:** `unmistakable_klipper_usb.sh` picks the folder and our
  partition's label by board (1X `klipper1x`, 7X `klipper7x`); packed
  with `pack_usb.py --model 7x`.
- **This printer's values** (`install/x1/x7_machine_cfg.sh`, run by the
  start file before Klipper, writes `x7_machine.cfg` onto the stick):
  the model from `INST_MACHINE.MachineTLI` (3D5X -> the 5X's print area),
  the X/Y/Z/E step factors (stock's 9800..10200 rule), the seven motor
  current offsets, and stock's high-power rule (Rize, or the serial
  number's value from its 5th character in 10,500,000..79,999,999),
  kept as a yes/no only: the number is never written or shown. Tested
  on the 1X's stock Linux with made-up databases (5X/7X, facts in and
  out of range, the rule's edges); `printer.cfg` includes the file
  (`[include x7_machine*.cfg]`), batch mode passes with and without it.
- **Config:** look-only `klipper/config/x7/bringup/x7_stage4.cfg`
  (temperatures, home, filament and probe inputs; no output) unless
  the tester puts `KLIPPER_FULL.txt` on the stick's first partition;
  then the full config (`x7_user_printer.cfg`, the template
  `klipper/config/x7/printer.cfg`). `x1_stage4.sh` starts only `x7_*`
  configs on `H_r1`; the firmware is the 1X/2X's (one set for the
  6270 line since 2026-12-08).
- **Stock's guards** (`x1_stop.sh`): on `H_r1` every
  `recovery.check.sh` and `recovery_watchdog.sh` is frozen before the
  motion program is stopped; nothing goes on unless they are. (The
  7X's integrity watcher only shows a message when the program is gone;
  its file check and the read-only check ask for a recovery boot.)
  `S21watchdog` keeps feeding `/dev/watchdog`.
- **Power button:** stays stock's (`powerkeyd`: key GPIO 165, power
  output 158); our power helper is not started and the screen's SHUT
  DOWN and REBOOT stay off. The 2X-only write-protect line (GPIO 111)
  is no longer driven on other boards.
- **Screen app:** board `H_r1` = the 1X family (`IS_1X`), landscape,
  its own power key reader off; the Z height paper test at X 195,
  Y 195.
- **Image:** `STICK_MODEL=7x FW_DIR=... build_stick_image.sh` adds the
  7X configs to the root made from a 1X's (`make_stick_root.sh`); the
  firmware is the one 6270 set (`install/x1/build_fw_6270.sh`). Batch
  mode passed the look-only and the full configs (7X and 5X) with the
  dictionaries of the 2026-11-30 builds; since 2026-12-08 the stick is
  the all-models image ([usb_stick_all_models.md](usb_stick_all_models.md)).

Open before a tester gets one: build the image; check the chamber relay
(GPIO 192) is off when stock's program stops (the look-only config does
not drive it); how `auto_update.sh` is started at power-on on the 7X
(`mdev.conf` names `media.connect`, which is not in the package).

## Unknown until a unit (the tester's list)

- Step and direction pads of stepper blocks 3 to 5, and which pad of
  each pair is step.
- Microstep setting (the drivers' MS pins), physical turning direction
  of each motor.
- Each probe's offset from its nozzle.
- The chamber relay's load (heater by the owner's material; current
  and safe limits).
- Which optical sensor serves which head.
- The pressure motors' engine and home inputs.
- Whether the 5X lacks any part the program still drives.

## Order of work

1. Firmware: the 7X pin map in the fork and a build; checked on the
   PC (klippy batch mode) only. **Done 2026-11-30** (fork `fbe030ff9`,
   `5fcaf77e3`): (a) the engines' control values go by engine number
   (extruder 0x33024/0x33034, feed 0x30224/0x30334, bit 4 = direction
   on both models); the 1X/2X have the extruder on engine 3 and the
   feed on 4, the 7X the other way round. First a build option
   (`CONFIG_UPC_X7_ENGINES`, its own FM file); since 2026-12-08 (fork
   `e3034b25d`) the config says it: direction pin `smot_dir_e4` makes
   engine 4 the extruder, `smot_dir_f3` engine 3 the feed, and one FM
   file serves the whole 6270 line. In the emulator the new file
   writes the same engine registers for the 7X layout as the 7X build
   did; (b) the probes' servo lines need
   no firmware change: Klipper's `[bltouch]` drives its control pin
   as software PWM (20 ms, timer-timed pulses), and PWM block 1's
   configuration bits (0x28) are stock's 0x29 without the run bit;
   (c) ADC inputs 8 to 15 as pins `adc8`..`adc15` (160..167), for the
   chamber on input 10. The six engines came earlier (`ad46d90cc`, for
   the 2X). The 1X/2X/DP200 builds only gain the new pin names in
   their dictionaries (commands and code unchanged).
2. Config draft `klipper/config/x7/` from the two intakes' sheets
   (pins renamed to our firmware's names), with the 5X's print area as
   a model file (as the DP200's DP201/DP203 files). **Done
   2026-11-30:** the 7X and the 5X files load in Klipper's batch mode
   with the dictionaries of the firmware above and run a test file
   (homing, both carriages, heaters with the chamber, fan, extrusion).
   The two heads share engine 4: `[extruder]` owns it and the tool
   change moves it to `[extruder1]`, as on the 2X. The chamber table's
   base (index = mV - 106) is from one intake only: CHECK.
3. Screen app: the landscape layout. **Done 2026-11-30**
   (`docs/touchscreen.md`, "7X and 5X"): the pages scaled to the right,
   a status panel on the left; rendered and tested on the 2X in demo
   mode. Board name `H_r1`, panel RGB565, touch Goodix GT928 and stock's
   tslib calibration read from the stock package and used by the app
   (`docs/touchscreen.md`).
4. A run-from-USB stick for the 7X (the 1X's form), first with motion
   and heat off: start-up, sensors read, fans switched, screen. This is
   what a tester runs first. **Scripts done 2026-11-30** (see "The
   run-from-USB stick" below); the image is not built yet.
5. With a tester at a unit: the Unknown list above, homing axis by
   axis, heaters with low limits, the probes, tramming, the chamber.
6. Then filament, then a print.

The 5X follows the 7X's steps with its own model file.
