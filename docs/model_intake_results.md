# Model intake: answers and test runs

**Not for a blind test session.** This page holds what the models we
know turned out to be, as far as the intake procedure
([model_intake.md](model_intake.md)) needs it for comparing, and the
results of the test runs. The procedure itself is kept free of all of
this. Model facts have their home in the sindoh repository's model
pages; here is only what the comparison needs.

## Core programs seen so far

md5 of the two data blocks inside the motion program
(`io_ucode_data_H`, `fm_ucode_data_H`), 2026-11-29:

| Source | IO bytes | IO md5 | FM bytes | FM md5 |
|---|---|---|---|---|
| 1X package `ROD1X_190917_1` | 18428 | `4ebe48ff621958c208914aa5dc5bb87b` | 32632 | `d3a04849ec1890f3e39dccc2d6b0f3b7` |
| The owner's 1X | 18444 | `2052898d61ae3ca608fdb9fa93184da9` | 32632 | `d3a04849ec1890f3e39dccc2d6b0f3b7` |
| The owner's 2X (`PRIME_210419_2`) | 18824 | `93ec6427ce3d348656ea37b11da5a244` | 32692 | `c397aff24781ebd3311d707b0c09d746` |
| 7X package `RODNH_210602_1` | 25000 | `0274bb37c80230006b99965eba330091` | 27281 | `6e17c0facc7525c8741fdd2ba4f065fc` |

- The 1X's FM program is the same in 2019 and on the owner's unit.
- The 2X's are near the 1X's; its start-up log matched the 1X's write
  for write (sindoh `docs/2x.md`), which is why its pins could be
  taken over from the 1X and then checked on the machine.
- The 7X's are other programs. Its pins cannot be inherited.
- Offset of the parameter tables' checksum (`x1_ucode_probe.py
  --sum=`): 0xa728 for the 1X's IO and FM programs.

Where the pins of the models we run really came from: the 1X's from
the machine (recorded under stock, then tried), the 2X's from the 1X
plus the machine. Not from the emulator: it runs the start-up only.

## The command probe on the 1X (2026-11-29, PC only)

`tools/x1_cmd_probe.py` on the owner's 1X motion program, against
[x1_printer.cfg](../klipper/config/x1/x1_printer.cfg):

| What | Probe | Our config (from the machine) |
|---|---|---|
| Enable command 36, bit to GPIO (low = on) | bit 0: 56, 1: 170, 2: 38, 3: 53, 4: 44, 8: 164, 10: 77, 14: 41, 20: 96, 21: 50 | X 164, Y 170, Z 38, extruder 44, feed 50: all five in the table; the same ten lines as read from the disassembly on 11-27 |
| Move, motor bit 0 (the bit `StepperRelativeMoveX2` sets) | stepper block 0 | X `smot_step0` |
| Motor bit 1 (`...MoveY`) | block 1 | Y `smot_step1` |
| Motor bit 2 | block 2 | Z `smot_step2` |
| Motor bit 3 | block 3 (and a short write to 4) | extruder `smot_step3` |
| Motor bit 6 (0x40, `...MoveE` / `...MoveC`) | block 4 | feed `smot_step4` |
| Homing commands 28, 29 (Y) and 26, 27 (Z) | blocks 1 and 2 | Y and Z |
| Homing commands 30, 31 with the carriage field (+0x3c) 0x100 | block 0, watches input bit 31 | X: `smot_step0`, endstop `gpio99` |
| The same with carriage 1 (the first head, not on a 1X) | block 5, input bit 6 | not in the config |
| Y homing (28, 29) | input bit 14 | endstop `gpio82` |
| Z homing (26, 27) | input bit 15 | endstop `gpio83` |
| Sense | a set bit ends the long move early and holds the find-home move | "high at home" on all three |
| Status command 25: input bit 13 | status bit 0x1000000 | the leveling probe `gpio81` |
| Status command 25: GPIO 80, 120 | status bits 0x20000, 0x80000 | bay and extruder-entry filament switches `gpio80`, `gpio120` |
| Status command 25: the rest | input bits 0, 6, 26; GPIO 76, 121 | not in the config (second-head model, or unused) |
| Extruder heater (heater index 1: the 1X's head is head 2) | PWM channel 4 | `pwm5` (our names count from 1) |
| Extruder temperature input | ADC input 1 | `adc1` |
| Bed heater (heater index 2) | PWM channel 27 | `pwm28` |
| Bed temperature input | ADC input 2 | `adc2` |
| Heater index 0 (the first head, not fitted on a 1X) | PWM channel 24, ADC input 4 | noted in the config's header as the two-head model's `pwm25` |
| Fan number 5 | PWM channel 1 | part cooling fan `pwm2` |
| Fan number 8 | PWM channel 19 | right exhaust fan `pwm20` |
| Fan number 11 | PWM channel 9 | power supply fan `pwm10` |
| Fan number 13 | PWM channel 13 | noted as the two-head model's fan output `pwm14` |
| All other fan numbers | PWM channel 21 | noted as the two-head model's fan output `pwm22` |

**UPC input register (local 0x16e8): bit n is GPIO 68 + n.** Fitted,
not read from documentation: four known lines agree (bit 13 = 81,
14 = 82, 15 = 83, 31 = 99) and none disagrees. By that rule the first
head's X home is GPIO 74, and bits 0 and 26 are GPIO 68 and 94. The
status word's bits 0x100, 0x2 and 0x4 for X, Y and Z are the ones the
blind run read from the motion program (bits 8, 1 and 2).

Every point it gives agrees with the config. IO commands: block at
DTCM 0xa8a0, 104 bytes; 5 = fan (number at +0x1c, percent at +0x20),
2 and 3 = extruder target on and off (index +0xc, degrees +8), 0 and
1 = bed (index +0x10, degrees +4), 16 and 18 = full on. Not compared:
the hot end fan, left exhaust fan, lamp, beeper and latch (the motion
program drives those lines itself or by commands not probed yet).
Heater channel 24 and fan channels 13 and 21 are the ones our config's
header lists as the two-head model's (`pwm25`, `pwm14`, `pwm22`).
FM command block: DTCM
offset 0xac80, 700 bytes, first word the command number; the preload
layout is the one `upc_driver_init` builds (ten tables, checksum at
0xa728).

## The command probe on the 2X (2026-11-29, PC only)

The owner's 2X motion program (`PRIME_210419_2`), against
[x2_printer.cfg](../klipper/config/x2/x2_printer.cfg). What had to be
read from its motion program first: the preload layout
(`machine_Constraints` is 152 bytes, the last table sits at 0xac9c
and comes from another place in `sindoh_Constraints`; local file
`2x_files/probe/layout_2x.txt`) and the FM block's offset (0xad60).
Checksum offset, IO block and all command numbers are the 1X's.

| What | Probe | Our config |
|---|---|---|
| Head 1 X (carriage field 1) | block 5, enable bit 0 = GPIO 56, home input bit 6 = GPIO 74 | `smot_step5`, `gpio56`, endstop `gpio74` |
| Head 2 X (carriage field 0x100) | block 0, GPIO 164, input bit 31 = GPIO 99 | `smot_step0`, `gpio164`, `gpio99` |
| Y | block 1, GPIO 170, bit 14 = GPIO 82 | `smot_step1`, `gpio170`, `gpio82` |
| Z | block 2, GPIO 38, bit 15 = GPIO 83 | `smot_step2`, `gpio38`, `gpio83` |
| Extruders | block 3 for both; enable bits 3 and 4 = GPIO 53 and 44 | shared `smot_step3`, enables `gpio53`, `gpio44` |
| Cartridge feeds | block 4; enable bits 20 and 21 = GPIO 96 and 50 | shared `smot_step4`, enables `gpio96`, `gpio50` |
| Heater 0 (head 1) | PWM channel 24, ADC input 4 | `pwm25`, `adc4` |
| Heater 1 (head 2) | PWM channel 4, ADC input 1 | `pwm5`, `adc1` |
| Bed | PWM channel 27, ADC input 2 | `pwm28`, `adc2` |
| Fan 5 | channel 1 | part fan head 2 `pwm2` |
| Fan numbers without a channel of their own | channel 21 | part fan head 1 `pwm22` |
| Fan 8 | channel 19 | right exhaust `pwm20` |
| Fan 11 | channel 9 | power supply fan `pwm10` |
| Status: GPIO 76, 80 | status bits 0x10000, 0x20000 | bay switches head 1 and 2 |
| Status: GPIO 135, 134 | status bits 0x40000, 0x80000 | extruder-entry switches head 1 and 2 (the 1X's are 121 and 120: the probe shows the shift) |
| Status: input bit 13 = GPIO 81 | status bit 0x1000000 | leveling probe `gpio81` |

Every point agrees. GPIO 74 for head 1's X home is a fifth line on
the "bit n = GPIO 68 + n" rule, and it was predicted from the 1X's
program before this run.

**In the probe and not in our 2X config**, followed up in the motion
program the same day (nothing here is confirmed on a machine):
- **Fan 13 on PWM channel 13 (`pwm14`) is a fan stock runs.** The fan
  function calls it the control fan ("cntl fan", with its own error
  flag). The 2X's and the 1X's motion programs both switch it to
  100 % from the main thread, the idle mode and the end of a print,
  and off from the one-second thread. Neither of our configs drives
  that output. Whether a fan is fitted there on each machine is for
  the owner to look at.
- **Enable bits 10 and 14 (GPIO 77 and 41) are not used by the 2X's
  program:** every mask it passes to the enable command as a constant
  uses bits 0 to 4, 8, 20 and 21 only (the same on the 1X). They are
  in the mask stock uses when motor release is switched off by a
  setting. Left out of the config on purpose.
- **Inputs GPIO 68 and 94** (status bits 0x20000000 and 0x10000000)
  are most likely the two "Extruder Pressure Home Sensor" inputs
  (2026-11-29, read from the program and the stock screen's files).
  The main thread packs them, after the four home sensors and before
  the filament switches, into the word it sends to the screen's
  sensor check page. That page lists fifteen sensors; every one but
  those two pressure home sensors is accounted for by another bit or
  call. Which of the two is head 1's is not read. The press-position
  commands (60, 61) do not watch the input register themselves, so
  the probe could not tie them. A hand test on the machine would
  settle it (stock's sensor page, or reading the two lines while a
  press lever is moved): the owner's call.
- Found on the way, also not in the 2X config: the **latch solenoid**
  command (42 on, 43 off; index 1 switches PWM channel 17, index 2
  channel 7: `pwm18`, `pwm8`; the 1X config has `pwm8` as its
  cartridge latch) and the **press clutch** command (46 on, 47 off:
  GPIO 148 for index 1, GPIO 191 for index 2).
  When stock switches the two latch solenoids (read 2026-12-11 in the
  owner's 2X program, every call of `StepperSolenoidOn/Off`): always
  both together. **On** for a cartridge lock release (the message
  `CART_LOCK_RELEASE_REQUEST`, "CartLockRelease" in the main routine;
  a print is paused first when one runs); **off** for
  `CART_LOCK_REQUEST`, when the printer goes to sleep (index 15, all,
  with the press clutches) and at the engine's clean-up; index 1 also
  by a timed "Emergency Solenoid Off" in the status thread (its time
  limit is not read). The other three calls are service-console test
  commands (a solenoid on/off command and `setjigsolenoid`, an on/off
  repeat), in an unnamed routine that follows `engine_waitTemp_FullOn`
  in the file. So on the 2X they are the
  cartridge locks, as on the 1X; nothing switches them during a load,
  an unload or a print.
  **The timed switch-off is 30 s** (read 2026-12-11, 1X and 2X alike):
  `StepperSolenoidOn` notes the time, the status thread switches index
  1 off once `solenoidStatus` says on and more than its limit has
  passed, and `engine_init` sets that limit to 30. Our 1X release
  macro holds the latch 10 s.
- **The 2X program's driver writes** (`engine_motor_config`, read
  2026-12-11): TPWMTHRS 58 and IHOLD_IRUN 0x1F00 on all eight, GCONF
  0x105 on its motors 4 and 5 (E1, E2). **The select code is not the
  motor number, and the two boards differ:** the 2X routine writes the
  number in binary with GPIO 146 as the high bit, the 1X routine sets
  the lines from a table. With the code as our tool counts it (GPIO
  149 = 4, 147 = 2, 146 = 1): 2X code 0 X1, 1 E1, 2 Y, 3 C1, 4 X2,
  5 E2, 6 Z, 7 C2; 1X code 0 X2, 1 X1, 2 Y, 3 Z, 4 E2, 5 E1, 6 C2,
  7 C1. Both fit what was read from the printers: 0x105 at codes 1 and
  5 on the 2X (2026-11-28), and on the 1X drivers at 0, 2, 3, 4, 6
  with 0x145 at 4 and Z's write counter at 3 (2026-11-21). So the 1X
  has stock's X2, Y, Z, E2, C2 drivers, not X1/E1/C1 as we wrote, and
  the tool's first motor table was right for the 1X only. It has one
  per board since the same day; the 2X's passes `check` on the dev 2X.

## Smaller outputs and speeds on the 1X (2026-11-29, PC only)

| What | Probe or motion program | Our config |
|---|---|---|
| Motor current, Y | offset byte 9 of FM command 59, applied by command 2: PWM channel 29 | `pwm30` |
| Motor current, Z | byte 0xb: channel 30 | `pwm31` |
| Motor current, extruder | byte 0xf: channel 31 | `pwm32` |
| Motor current, cartridge feed | byte 0x11: channel 20 | `pwm21` |
| Byte 0xd | channel 22 | `pwm23`, kept as a spare in the config |
| Channels 28 and 12 | always the default: their two bytes share the block's first word with the command number and are overwritten by it | X `pwm29` (stock's X offset is 0 on this unit), spare `pwm13` |
| Current value | an offset of 40 gives a high count of 140 and a low count of 60 | "100 + offset in a period of 200" |
| Cartridge latch | command 42 index 2: channel 7 | `pwm8` |
| Lamp | the motion program's own PWM table (`pwm_local_init`): channel 6 | `pwm7` |
| Beeper | the same table: channel 18 | `pwm19` |

Speeds: the probe prints each move's pulses and its period times
divider; pulses per second = clock / (2 x period x divider).

| Move | Probe at 200 MHz | Measured on the 1X |
|---|---|---|
| X long homing move | 24000 pulses (300 mm), 8333 pulses/s = 104.2 mm/s | about 102 mm/s |
| X and Y slow search | 833 pulses/s = 10.4 mm/s | 10.2 mm/s |
| Y long homing move | 16201 pulses (201.5 mm), 8333 pulses/s = 103.6 mm/s | about 100 mm/s |
| Z long homing move | 819200 pulses (320 mm), 19395 pulses/s = 7.58 mm/s | 7.42 mm/s |
| Z slow search | 29440 pulses, 3125 pulses/s = 1.22 mm/s | not measured |

The probe's figures are 2.1 % above the measured ones on all three
that were measured. Either the block's clock is about 195.8 MHz or
the measurement's time base was that much off; not settled. The
direction bit of the X long move is 1, and our config has the set bit
as "moves left".

Ramps: the probe now adds each ramp's length, time and average
acceleration. X and Y long homing moves on the 1X: 750 pulses
(9.4 mm) up in 0.324 s, from 17.5 to 104.2 mm/s, an average of
268 mm/s2; 675 pulses down in 0.294 s. Z: 750 pulses up in 0.273 s,
25.6 mm/s2. Our note from the machine says "ramps of about
223 mm/s2" for the same moves, fitted to recorded moves as one
constant acceleration; the stock ramp is not a straight line (it
starts slowly), so the two figures are not the same quantity. Not
settled further.

## Where every line of the 1X config can now come from

Checked 2026-11-29 against
[x1_printer.cfg](../klipper/config/x1/x1_printer.cfg), firmware only:

| Config item | Source |
|---|---|
| Step engine and enable line of X, Y, Z, extruder, feed | command probe (`--moves`, `--enable-table`) |
| X, Y, Z home inputs and their sense | command probe (`--scan`), with the bit-to-pad rule |
| Steps per mm, limits, home positions, back-offs | motion program (blind run) |
| Homing speeds | command probe (2.1 % above measured) |
| Heater channels and their ADC inputs | command probe (`--io --heaters`, `--adc`) |
| Thermistor tables | motion program's tables |
| Part fan, right exhaust, power supply fan (PWM) | command probe (`--io --fans`) |
| Hot end fan 188, left exhaust 112, power supply fan enable 127, nozzle voltage 69, leveling sensor enable 153 | the motion program's own GPIO list (`sindoh_engine_gpio.py`; the blind run had all five with their names) |
| Leveling probe 81, filament switches 80 and 120 | command probe (`--status-map`) |
| Motor current outputs and the offset rule | command probe (`--currents`) |
| Cartridge latch | command probe (command 42) |
| Lamp, beeper | motion program's PWM table |
| Driver set-up (TMC registers) | motion program (blind run) |
| **Filament motion pick-ups, GPIO 65 and 67** | **mechanism only:** among the four pads the pin script puts on the sensor function; the pad per pick-up needs a machine |
| Second bed sensor input (`adc3`) | stock does not use it: nothing to find |
| Step and direction pads of each stepper block | device tree pin groups with the pad table from `pinconf.sh` |
| Temperature limits, PID values | command probe (error lines), motion program and database |
| Which side is which | rule (owner, 2026-11-29): X 0, Y 0 is the front left corner, as on every Sindoh model seen so far |
| Fan rules | motion program: fan numbers, switch-on conditions, values and delays (`sites.py`; fan rules section) |

**The pin-mux offset to GPIO table** is in stock's own
`/app/pinconf.sh` (`gettargetaddr`, read 2026-11-29): GPIO number =
(group letter - A) x 32 + pin; pin-mux offset = GPIO x 4, plus 32 for
GPIO above 109, plus another 24 for GPIO above 192. With it the 1X
device tree's pin groups read as: stepper block 0 = GPIO 162 to 167,
block 1 = 168 to 173, block 2 = 36 to 41 (each: two step and
direction pads, then the driver's three lines, which are the groups
the start-up probe showed), and the sensor group = GPIO 99, 100, 101
and 188 to 190. GPIO 99 is the X home input. An earlier version of
this page guessed that the sensor group was the filament motion
pick-ups: wrong.

**Filament motion pick-ups (GPIO 65 and 67 on the 1X): the
mechanism is found, the exact pads are not.** The IO program sets up
four channels of the sensor block (0xF9301000) at start and reads two
of its counters in every timer pass. Stock's pin script puts GPIO 64,
65, 66 and 67 on alternate function 2 as a block of four, and the
three pick-up lines we know from the machines (1X 65 and 67, 2X head
1 on 66) are among those four. Which channel is which pad is a table
of the SoC we do not have; the 2X's bay pick-up on GPIO 186 is
outside this block. For a new model the sheet can say "pick-ups are
among the pads the pin script puts on the sensor function"; the pad
per pick-up needs a machine.

**Timed switch-offs** (1X, one-second thread): the cooling fans go
off 5 s after their task is queued, the idle heater retry runs after
60 s; the other delays are in the fan rules section below.

**The second bed input (`adc3`): stock does not use it.** With the
bed heating in the emulator, no reading on input 3 (or 5 to 8)
changes anything; only input 2 does. Our `bed_b` sensor is an extra,
not something an intake has to find.

**Limits of the IO program** (1X, from its own error lines when the
inputs are driven out of range): nozzle Err301 below 0 C, Err304
above 280 C, Err305 above 297 C; bed Err351 below -35 C, Err354 above
120 C, Err355 above 123 C. The control values (PWM minimum and
maximum, P and I gain) are sent by the motion program from the
database (`mech_ExtPWMParamCntl`, `mech_BedPWMParamCntl`; the model's
row is set to 0, 1000, 18, 280 for the nozzle and 0, 1000, 80, 40 for
the bed, over a first layer of 14 and 120 in every row; the owner's
1X database has the former in the row the program reads). The 2X's
program gives the same Err304, Err305, Err354 and Err355 limits
(2026-12-29).

**Heat limits above the IO program** (1X and 2X, read 2026-12-29, not
tried on a machine):
- Bed: the motion program passes a file's `M140` or `M190` on without a
  limit. The screens have none either (only a service preheat field,
  unchecked). Sindoh's slicer profiles allow 0 to 110 C (PLA 0 to 90).
- Nozzle: the screen takes up to 250 C for open material; the slicer
  profiles go up to 250, and to 270 for the material "ETC". The cut at
  270 C is only in the "heater fully on" command: normal control still
  heats at 276 C with a target of 290 (1X and 2X, in the emulator).
- That the three numbers in a slicer profile are value, minimum and
  maximum is our reading of the pattern.
- Do not carry the bed figures over to the DP200: its program
  (`RODIN_200730_2`) also has a message for a bed cut at 110 C, which
  the 1X's and 2X's do not have. When it acts is not read.

**Fans by number** (1X and 2X programs, from the fan function and the
one-second thread's messages): 0 and 1 the nozzle (hot end) fans,
switched as GPIO lines; 4 and 5 the cooling (part) fans, with a
minimum of 8 %; 8 and 9 the main (exhaust) fans, 8 by PWM and 9 as a
line; 11 the power supply fan; 12 a line used by the factory test
only; 13 the control fan. The one-second thread runs a list of timed
switch-offs, each done only while both nozzle targets are 0: main
fans, nozzle fans, preheat, lamp, Y and Z holding torque, cooling
fans, and a sleep mode that stops 8, 9, 11 and 13. A nozzle target of
190 C or more outside a print switches that head's cooling fan to
100 %. The delays and the switch-on conditions: see "Fan rules of
the 1X's motion program" below.

FM command numbers and who sends them come out of
`intake_test_1x/scripts/args.py ENGINE.elf upc_start upc_start_new`
(for the 1X: 0 moves, 2 apply motor currents, 9 to 11 accelerated
moves, 12 to 16 and 38, 39, 50 filament routines, 20, 21 Z offset,
25 status, 26 to 31 homing, 36 enable, 37 level, 40, 41 run and stop,
42 to 47 solenoid and clutches, 59 motor current offsets, 60, 61 press
position, 62 zigzag, 63, 64 factory test).

## Filament sequences on the 1X (2026-11-30, PC only)

Method: step 14 of the procedure. Inputs: the 1X's motion program and
the owner's unit database (read only). Files (local, not published):
`1x_files/probe/param_1x.txt`, `ramps_1x.txt`.

**Shared memory map** (`paramblk.py`; offsets in the DTCM):

| Offset | Bytes | Written by | Holds |
|---|---|---|---|
| 0xa730 | 4 | `mech_declareEmergency` | emergency word |
| 0xa8a0 | 104 | `extruder_send_config` | IO command block |
| 0xa908 | 144 | driver set-up (`UpcSetMachineConstraints` has no caller) | `machine_Constraints` |
| 0xa998 | 172 | `UpcSetInsertParam` | load: 13 material temperatures, 13 thresholds, then CONF_ENGINE_INSERT |
| 0xaa44 | 248 | `UpcSetRejectParam` | unload: 3 x 13 material temperatures, then CONF_ENGINE_EJECT |
| 0xab3c | 104 | `UpcSetCleanParam` | pipe cleaning: 13 thresholds, then CONF_ENGINE_CLEANPIPE |
| 0xaba4 | 24 | `UpcSetFilaCheck` | CONF_ENGINE_FILACHECK |
| 0xabbc | 96 | driver set-up | filtering |
| 0xac1c | 76 | `UpcSetSPModeParam` | CONF_ENGINE_SPMODE |
| 0xac68 | 8 | `UpcSetMaterial` | material row of nozzle 1 and 2 |
| 0xac80 | 700 | `upc_start_new` | FM command block |
| 0xaf40, 0xaf4c | 4, 1 | read by the heater routines | temperature, stability |
| 0xaf50 | 196 | read into `machine_status` | status block |
| 0xb018 | 224 | `UpcSetTestParam` | test parameters |

The material tables have one entry per row of MCONF_FILAMENT_TYPE
(NO 0 to 12): the FM program picks the entry by the row number in
0xac68.

**Ramp tables.** `EAccelPWM_M`, `CAccelPWM_M` and `ZAccelPWM_M` hold
no data in the file; `acceltable_init` fills them: period = 198010000
/ (2 x speed / distance per pulse), from the speed tables
`EAccelSpeedmm` and `ZAccelSpeedmm`. So the stepper clock the motion
program itself counts with is **198.01 MHz** (the probe's default
since this run; it was 200), and one pulse is 0.00217948 mm on the
extruder (458.83 per mm), 0.004541 mm on the feed motor (220.2 per
mm), 1/2560 mm on Z. With 198.01 MHz the probe's homing speed is
103.2 mm/s, 1.1 % above the measured one (was 2.1 %); the figures
further up this page were made with 200 MHz and are 1 % high.

**Commands.** The 1X's motion program sends 12 (load), 16 (unload)
and 38 (pipe cleaning); its FM program does not know 13, 14, 15, 39
and 50 (it answers `[FM]? n`). Before a load the motion program
holds X, Y, Z (mask 0x107) and adds the extruder and feed motor:
enable command 36 (the runs below used mask 0x11f; the 1X's real
mask is 0x200117, see the correction in the 2X section).

**Sensors.** The FM program picks its filament sensor lines by the
enable mask: with bit 21 the level of GPIO 80, with bit 20 GPIO 76,
with bit 4 GPIO 120, with bit 3 alone GPIO 121. With the 1X's mask
the sequences poll **GPIO 120**. Our 1X config, found on the printer,
has GPIO 120 as the extruder entry sensor and GPIO 80 as the bay
switch: both match. This closes "filament pick-up pads" as a gap of
the readers. The two encoder counts are words of the status block
another core keeps, per head: +0x10 + 4 x head (the encoder at the
extruder) and +0x18 + 4 x head (the bay encoder). The table below was
run with head 0's mask, so it shows +0x10 and +0x18; the 1X's own
head is 1, so its words are +0x14 and +0x1c (third blind run).

**Sequences** (extruder = stepper block 3, feed motor = block 4;
speeds from the ramp tables):

| Command | Stage | What moves | Ends on | Error if not |
|---|---|---|---|---|
| 12 load | L1 | feed forward from 20 mm/s, ramping | first sensor state | 411 |
| | | feed forward | encoder +0x18 counts 3 | 412 after 44046 pulses (200 mm) |
| | | | GPIO 120 state | 413 |
| | L3 | extruder and feed forward, both to 30 mm/s | encoder +0x10 starts counting (inferred: passes with it counting, fails without) | 414 after 61736 feed pulses (280 mm) |
| | L4 | both at 30 mm/s, about 19400 extruder pulses (42 mm) | pulse count; encoder +0x10 must have counted 779 | 415 |
| 16 unload | U-2 | extruder back 22941 pulses (50 mm) at 10 mm/s | pulse count | |
| | U-3 | extruder and feed back at 30 mm/s | GPIO 120 changes | 422 after 123780 pulses |
| | U-5 | extruder back 9176 pulses (20 mm); feed back at 60 mm/s | the bay switch (GPIO 80 on the 1X) changes, then a fixed distance more: 52851 feed pulses (240 mm), or 11010 (50 mm) for material rows 6, 7 and 12 | 421 if the bay switch has not changed after 160595 feed pulses (729 mm) |
| 38 cleaning | N1 | extruder and feed back at 30 mm/s | GPIO 120 changes | 423 after 614722 pulses |
| | N2, N3 | feed back 4405 pulses (20 mm), then 39639 (180 mm) at 30 mm/s | pulse counts | |

The pulse counts of the unload and cleaning stages are the database's
(103_04_PRE_PULSE 22941, 104_01_PULSE 9176, 204_04_IGNORE_PULSE
39638). The unload's last stage (read from the FM program and run,
2026-11-30): it is a sensor and then a distance. The feed motor pulls
back until the bay switch changes and runs on for a constant of the
FM program, 240 mm, or 50 mm for material rows 6, 7 and 12 (the run
prints "StopBy-U2"); a second counter, passes without the bay
encoder moving, is printed as U1 and stops nothing in this program.
Our 1X unload does the same: feed until the bay switch releases,
then `bay_extra` 240 mm, and since 2026-11-30 50 mm when the unload
is called with a soft material (`UNLOAD_FILAMENT MATERIAL=FLEX`,
TPU, PVA, PVA+; the screen passes its preset's name). It gives up
after 900 mm where stock gives up after 729. Not done: each stage's sensor
level (pressed is high or low) against the printer; the inputs were
stepped by hand at fixed read counts.

**Material numbers** (`getMaterialString` in the motion program; the
row number of MCONF_FILAMENT_TYPE and the cartridge chip's material
code): 0 ETC, 1 PLA, 2 ABS, 3 WOOD, 4 HIPS, 5 PETG, 6 FLEX, 7 PVA,
8 NYLON, 9 ELAS, 10 COP, 11 PC, 12 PVA+, 13 ASA (the database has
rows 0 to 12). So the 50 mm run-on after the bay switch is for FLEX,
PVA and PVA+, the same three rows the database unloads at 140 C
instead of 65 or 80.

## Fan rules of the 1X's motion program (2026-11-30, PC only)

Method: step 12 (`sites.py` on `mech_fan_control_config`: 159 calls
in 18 routines; `engine_setsubmessage` for the delays). Values in
brackets are the owner's unit database, the row the program reads.
Fan numbers as further up: 0, 1 hot end; 4, 5 part cooling; 8, 9
exhaust; 11 power supply; 13 control fan.

| When | What stock does |
|---|---|
| Engine start | 13 to 100 %, 11 to 80 %; hot end fans to FAN_NOZZLE_DEFAULT [0], part fans to FAN_COOLING_DEFAULT [0] |
| Print start | hot end fan of each head in use to FAN_NOZZLE_PRINT [100]; exhaust 8 and 9 to 80 %, **to 0 if a loaded material is row 2 (ABS)**; 11 to 80 % |
| During a print | part fan as the file commands, for the head printing |
| Pause | exhaust as at start (ABS: off); part fans off; the exhaust-off task is queued |
| Resume | part fan and hot end fan back to the saved values |
| Done | exhaust 80 % for every material, 11 to 80 %, part fans to FAN_COOLING_DEFAULT [0] |
| Ready (after a job) | exhaust 80 %, ABS 0; 13 to 100 %; 11 to 80 % |
| Load, unload | that head's hot end fan to FAN_NOZZLE_PRINT [100], its part fan to FAN_COOLING_PRINT [50] |
| Leveling, nozzle above 150 C | that head's hot end fan and part fan to 100 % until it has cooled, then the part fan off |
| Idle, nozzle target 190 C or more | that head's part fan to 100 % (known before) |
| Leaving the move page, idle mode | 13 to 100 %, 11 to 80 %; hot end fans to FAN_NOZZLE_USER [100] with the switch-off task queued |
| Control fan reports a lock more than twice | 13 off, the signal ignored from then on |
| Emergency stop, sleep | fans off (sleep: 8, 9, 11, 13 by the timed task; 0, 1, 4, 5 at once) |

**Timed tasks** (queued by name in `engine_setsubmessage`, done by
the one-second thread only while both nozzle targets are 0):

| Task | Delay | Does |
|---|---|---|
| mainfan (done, pause) | per material: FANMAIN_DONE_STOP_SEC, FANMAIN_PAUSE_STOP_SEC [10 in every row], or a number the caller passes | exhaust 8, 9 off |
| nozzlefan | FAN_NOZZLE_USER_SEC [180] | hot end fans to their rest value |
| preheatoff | the material's timeout_user_Sec [120] | heaters to idle |
| ledoff | LED1_TIMEOUT_USER_SEC [300] | lamp off |
| xyoff | pause_YZHoldingTimesec [600] | Y and Z holding torque off |
| coolingfan | 5 s (in the thread) | part fans off |
| idleretry | 60 s (in the thread) | idle heater retry |
| enter_sleep | at once | 8, 9, 11, 13 off |

The material table's exhaust columns (FANMAIN_PRINT_PWM and the like)
hold 80 for most rows and 0 for rows 0, 2, 4 and 5 in this database;
the print-state routine itself uses the constants 80 and 0 and tests
row 2 only.

**Against our 1X config:** (a) ours runs the hot end fan with the
heater; stock runs it from print start or load and stops it 180 s
after the targets are 0: same effect while hot, ours is the safer
one. (b) Ours leaves the exhaust to the user; stock runs it at 80 %
except with ABS. (c) Ours runs the power supply fan with any heater;
stock holds it at 80 % from engine start until sleep. (c) is settled
(owner 2026-11-30): stock keeps a heater on whenever it is awake, so
the two rules are the same and ours says why. (b) is decided too:
the slicer wins and stock's rule is the fallback (`_EXHAUST` in
`x1_macros.cfg`). Not read: the unit of the mainfan delay
(taken as seconds, as the thread counts), the part fan's saved value
on resume, the factory test routines.

## Filament sequences and fan rules on the 2X (2026-11-30, PC only)

The same readers on the owner's 2X program (`PRIME_210419_2`) and its
database backup, with no change to a tool; files (local):
`2x_files/probe/param_2x.txt`, `ramps_2x.txt`, `fan_sites_2x.txt`.

- **Shared memory:** every block sits elsewhere and some are larger
  (load 0xa9a0, 244 bytes; unload 0xaa94, 356; cleaning 0xabf8, 140;
  filament check 0xac84; material rows 0xad48; command block 0xad60;
  status block 0xb030). `paramblk.py` finds them all.
- **Ramp tables:** `acceltable_init` gives the same tables as the
  1X's (same clock constant and distances per pulse).
- **Commands:** 12, 16 and 38 are sent, as on the 1X; cleaning comes
  from `engine_emptyFilaMode`.
- **Which head:** the commands carry no head number. The load routine
  adds the extruder's enable bit (bit 3 for head 1, bit 4 for head 2)
  and `StepperMotorHoldingCByE` adds the feed motor's (bit 20 or 21):
  mask 0x10010f for head 1, 0x200117 for head 2. The FM program reads
  the head from the mask ("Load ext: 0" or "1").
- **Sensors, per head, from the runs:** load reacts to GPIO 76 (head
  1) and GPIO 80 (head 2); the unload's stage U-3 ends on GPIO 135
  (head 1) and GPIO 134 (head 2). Our 2X config has exactly these as
  the bay and extruder entry switches of the two heads.
- **Sequences:** stage for stage the 1X's speeds and limits (the two
  programs' databases hold the same values).

**Correction to the 1X section above:** the 1X is wired as head 2
(extruder enable GPIO 44 = bit 4, feed enable GPIO 50 = bit 21), so
its real mask is 0x200117, not 0x11f. With it the load reacts to GPIO
80 and the unload ends on GPIO 120, as the 1X config has them; with
head 1's mask the same program would read GPIO 76 and 121. The stage
table is unchanged.

**Fan rules, where the 2X differs from the 1X:**

| When | 1X | 2X |
|---|---|---|
| Pause with ABS | exhaust off | exhaust 80 % |
| Ready, idle mode, leaving the move page | power supply fan 80 % | 50 % (80 % from print start to done) |
| Leveling cool-down | the 1X's head (index 1) | head 1 (index 0) |
| FAN_EX in the database | 50 | 100 |

Everything else is the same: print start, done, load and unload, the
timed tasks and their delays (180 s, 120 s, 300 s, 600 s, 10 per
material). Our 2X config runs the power supply fan at 80 % with any
heater, which covers stock's 50 %.

## The 3DWOX 1: two independent intakes, scored against a real unit (2026-12-01, PC only)

The first 88PA6170 model taken in by the procedure, and the first with
an answer from outside: Fredrik Gustafsson's working Klipper config
from his own 3DWOX 1 (`klipper/config/3dwox1/`), kept from both runs
until their sheets were finished. Two sessions (Claude Opus 5.5, the
same ones that took in the 7X) each took `RODUP_220111_1` in alone
(local `intake_3dwox1_a/`, `_b/`, each with `compare_real.md`).

**Coverage:** both answered all 20 lines; partly in both: the timed
delays (17) and every routine (20); run b also 12 (leveling surface).

**Against the real unit:** run a 35 values the same, 19 different, 9
on one side only; run b 32 / 21 / 6. Of the differences, most are
speed, margin or calibration choices on his side where the runs give
stock's figure. Where the firmware decides, both runs agree with each
other:
- **driver board select is the other way round** from our notes: the
  program's read 1 is "Old Board (Allegro)"; the Trinamic path forces
  every motor current offset to 99 and never reads the database's
  (sindoh `tmc2224_setup.md` corrected); whether the read inverts the
  pin level is open;
- Z travel 198.4 mm (stock's bottom move; his measurement 198-199; the
  DP200's 194 inherited by the config was short), Z min -8.4;
- Z back-off at most 6.26 mm, ended when the switch releases (the
  "1.26" in his notes is the January 2017 DP200 program's limit);
  nozzle low limit 0 C (not 8);
- a second case fan, FAN_EX on PWM channel 2, missing from the config;
- the Trinamic board is slower in stock: X/Y seek 100 mm/s (206 on
  Allegro), Z capped at 2.0 mm/s (3.09); his unit runs Z at 3.
Open: whether X/Y position_endstop (216 / 5.5, stock's assigned values
after its check move) are the trip points: run b says the switch sits
22.55 / 12.25 mm further, depending on the G-code frame; his unit homes
and prints with 216 / 5.5, so those stay.

**Variants (both runs agree):** an unknown ID runs as a 3DWOX 1; the
Mimaki 3DFF-222 IDs (3D1JQ, 3D1JH, code 0x40001000) take another path
in one place only, the cartridge chip check (Mimaki cartridges only;
materials 0, 1, 13); nothing in print area, travel, speed, temperature
or current depends on the ID. The driver board does (above).

**What changed in the config (2026-12-01):** Z max 198.4, the FAN_EX
fan, board files `3dwox1_board_trinamic.cfg` (currents forced to 99) and
`3dwox1_board_allegro.cfg` (database currents), comments marking the
firmware's values. Batch mode passes with either board.

**The two boards in the probe (2026-12-11, PC only).** The motion
program sets bit 0x800000 of the model word (`machine_Constraints` +0,
shared memory 0x93a8) when the board pin does not read 1, and the FM
core picks its tables by that bit and prints "[FM]NEW BD" or "[FM]OLD
BD". With the word loaded (`--pre`), the homing commands give:

| Command | Old board (A4982) | New board (TMC2224) |
|---|---|---|
| X long move (35), Y (33) | 16501 pulses/s = 206 mm/s | 8000 pulses/s = 100 mm/s |
| Z long move (31) | 16002 pulses/s (the 3.09 mm/s of the runs) | 14002 pulses/s = 2.70 mm/s |
| Slow searches (32, 36) | 1238 and 825 pulses/s | the same |

So the X/Y figures of the two blind runs are confirmed by the FM core
itself, and stock's Z homing on the new board is 2.70 mm/s; the
2.0 mm/s cap is the motion program's for its own Z moves. Our
Trinamic file runs Z at 2 mm/s for both: below stock's in homing.

**Scored against a stock printer (2026-12-30).** A 3DWOX 1 owner's survey
report (`3D1AH`, `RODUP_200730_4`, TMC2224 board; facts in sindoh
`docs/3dwox1.md`) against run a's database table, which was read from
`RODUP_220111_1`:
- **133 of 138 comparable settings are the firmware's reset values.** The
  five others are the motor current offsets X, Y, Z, E and C, all 99.
- The board pin is low, the eight microstep pins and the driver select
  pins stand as both runs read them for the TMC2224 board, and
  `/dev/ttyS2` had carried 128 bytes each way: 4 drivers x 4 registers
  x 8 bytes.
- Not in the report: stock's live current outputs, so "99 at the output"
  and Z's 30 after a move are still derived.

**Read later (2026-12-08, PC and the dev DP200):**
- The board-select pin is not inverted by the program: `gpio_open` is
  called with logic setting 0, which writes `0` to the pin's
  `active_low`, and `gpio_read` returns 0 for a `0` in the value file,
  else 1. So pin high = A4982 board, pin low = TMC2224 board. Low =
  TMC2224 confirmed on a printer 2026-12-30 (next part); high = A4982
  is still derived.
- X, Y and E currents are written once at engine start (and again by
  one command with the same stored values); nothing lowers them at
  idle. Z is different: `UpcMotorPowerResetZ` sets offset 0 before each
  Z move with a positive step count and 30 after it, on either board.
  A positive count lowers the bed: the homing routine (`engine_initGoZ`)
  moves +32000 to leave the home switch, which is at the top, and
  `engine_zbottomMove` goes to an absolute +633920. Moves with a
  negative count (bed rising) leave the current alone. The switch is
  skipped while the engine state word is 4, the value written at
  "Printing Start" and replaced by 5 at the end of the job ("NO MORE
  CANCEL from now"): a print keeps one Z current throughout. Whether
  the homing before a job runs before or after that point is not read.
  The 30 is
  a constant in the program, not the stored offset. So a Z output read
  from a running stock program is 30 once such a move has run, and
  before that the stored offset (99 on the TMC2224 board).
  The DP200's stock program does the same (read in both DP200 versions
  we hold: `StepperAbsoluteMoveZ`, `StepperMoveZNoAccel`,
  `StepperMoveZAccel`). Our configs do not: the DP200's holds Z at its
  stored value (30 by default, so equal to stock at rest and above it
  during those moves); the TMC2224 file held 99 and holds 30 since
  2026-12-08 (owner: follow stock), without the drop to 0.
  The database names the same thing (read 2026-12-11): the program's
  defaults write `MOTOR_PWM_ZOFFSET_DOWN` 0 beside `MOTOR_PWM_ZOFFSET`
  30 (and `..._12PHASE` 30 / `..._12PHASE_DOWN` 0, and
  `MOTOR_PWM_EOFFSET_UNLOAD` 90), but the DP200 program never reads
  those four columns back: the 0 and 30 it uses are constants, and
  nothing in it raises the extruder current for an unload. Both DP200
  databases we hold have Z 30, so on no unit we know does the stored Z
  differ from stock's resting 30.
- The current outputs can be read back from the registers: on the dev
  DP200 (our firmware, idle) blocks 27, 29, 30, 31 at
  `0xf9304000 + 0x100 * n` hold high/low counts 85/115, 120/80, 130/70,
  150/50, which are 100 + offset / 100 - offset for offsets -15, 20,
  30, 50. Not yet done from a stock program's shell.

## The 7X and the 5X: two independent intakes (2026-11-30, PC only)

The first models we do not own. Two sessions (Claude Opus 5.5) took
the 7X in from `RODNH_210602_1` alone, each unseen by the other, with
the 5X as a variant (local `intake_7x_a/`, `intake_7x_b/`), and were
compared line by line on the procedure's coverage list. **Mark:
derived** (no unit has confirmed anything).

**Agreement.** After three sittings each, both answered all 20
coverage lines (run B: lines 4 and 20 partly) and agreed on every
must-item. Three points differed after the first comparison; each run
re-read them without seeing the other's answer:
- bed sensor's lower limit and table base: both now -35 C and
  index = mV - 11;
- the filament switches' sense: both now low = filament present;
- the pressure motors' current: run A corrected itself after a replay
  (the offset reaches PWM channel 31, high 100 + offset). Replayed and
  confirmed here with the fixed probe.

**The 7X as both runs read it** (tags and places in the runs' sheets):

| Item | 7X |
|---|---|
| Firmware | `_update_rodin_h`, AES key as in update_packages.md, `RODNH_210602_1`, board `H_r1` only; no fuse write in any script |
| Core programs | **its own** (IO 25,000 B, FM 27,281 B; not the 1X/2X programs); preload 0x16820 B, sum at 0x15d6c; FM block 0x16260, IO block 0x15d78 (108 B), status 0x16530 (280 B) |
| Carriages | X1 stepper block 5 (enable GPIO 56), X2 block 0 (164), picked by a block field; homes X1 -59.5 mm, X2 449.5 mm |
| Y | block 1 (170), 80 steps/mm x a database factor |
| Z | **three motors on block 2** (enables 38, 41, 47); leveling moves Z2 and Z3 alone by enabling only their lines; 1600 steps/mm x factor |
| Extruders | E1/E2 on block 4 (40/39), 301.74 steps/mm x factor; feeds C1/C2 on block 3 (96/50); press motors PE1/PE2 enabled with them (53/44) |
| Drivers | TMC2224 on one UART (select GPIO 171-173, decoders 152/59); IHOLD_IRUN 0x1F1F and PWMCONF 0xC80C0E24 on all; GCONF/TPWMTHRS per motor (X 0x145/44, Y 0x145/84, E 0x145/54, Z 0x141/94, press and feed 0x145/75); no CHOPCONF |
| Motor currents | X1 ch 12, X2 ch 28, Y 29, Z 30, E 25, C 20, PE 31; high 100 + offset. **Per printer:** a serial-number rule marks high-power units, whose active carriage gets `MOTOR_PWM_XOFFSET_HIGH` |
| Home inputs | X1 bit 6 (GPIO 74), X2 bit 31 (99), Y bit 14 (82), Z bit 15 (83), set = at home |
| Heaters | nozzle 1 ch 24 / ADC 4, nozzle 2 ch 4 / ADC 1, bed ch 27 / ADC 2; limits 280/297 C, bed 120/123 C, -35 C; chamber sensor ADC 10 and a chamber relay (GPIO 192), no chamber heater control found |
| Fans | ten: hot-end fans GPIO 188/225 and 160/98, part fans ch 21/1, exhaust ch 19/26 (by material and chamber temperature), board fan ch 11 (while motors are held), PSU fan ch 9 (80 % from start) |
| Filament | bay switches GPIO 76/80, extruder switches GPIO 205/204, low = present; motion from two I2C optical sensors (PAT9125 type) on i2c0; load, unload, pipe cleaning per head as on the 1X (unload run-on 240 mm, 50 mm for FLEX, PVA, PVA+) |
| Leveling | **two BLTouch-type probes**, signal GPIO 79/81, servo PWM ch 0/2; three-point tramming with Z2/Z3 and a 5 x 5 "active leveling" grid on the print surface |
| Tool change | idle carriage parks at X1 -64.5 / X2 454.5 mm; second nozzle offsets X2 and Y with minus, Z by the heads' offset difference |
| Screen | 1024 x 600 landscape, Goodix GT928 touch on i2c (agrees with the 10.1 inch listing) |
| Print area | X 10-380, Y 0-390, Z to 452.5 mm |

**The 5X:** the same firmware and board, model code `RODIN-HL`
(0x40000100). Both runs found no routine that tests the code except
the print file parser: **print area X 20-370, Y 20-370, Z to 352.5 mm**;
everything else as the 7X. Whether the 5X hardware lacks a part the
program still drives is not in the firmware.

**Unknown in both** (`unknown.md` in each folder): the step and
direction pads of stepper blocks 3-5, microstep pins, the physical
turning direction, the press motors' engine and home inputs, each
probe's offset from its nozzle, the positions of the three Z motors,
the chamber relay's load, which optical sensor serves which head; a
unit database to test the lookup against.

**What it means for our side:** the 7X is not a 1X with more of it.
Its core programs differ, so our firmware needs its own stepper block
and pin map; three Z motors on one engine (Klipper `z_tilt` would need
separate steppers, which the hardware does not have: tramming has to
work through the enable lines, as stock does), BLTouch probes, the
optical filament sensors on the IO core's I2C, and a landscape screen
layout. The tools needed three fixes on the way (2026-11-30, in this
repository): the probe's preload buffer (the 7X's is over 64 KB), the
IO block size (108), and PWM channel 31.

## The command probe on the DP200 (2026-11-29, PC only)

`x1_cmd_probe.py --soc=6170` on the DP200's motion program, against
[dp200_printer.cfg](../klipper/config/dp200_printer.cfg):

| What | Probe | Our config |
|---|---|---|
| X long homing move (command 35) | block 0, 16667 pulses/s = 208.3 mm/s, watches bit 10 of the second input word | `smot_step0`, "stock seeks at 208 mm/s", `xena42` (32 + 10) |
| X slow search (36) | 833 pulses/s = 10.4 mm/s | "stock's 10.4 approach" |
| Y (33, 34) | block 1, bit 11 | `smot_step1`, `xena43` |
| Z (31, 32) | block 2, bit 12 | `smot_step2`, `xena44` |
| Extruder (16, 44 and the filament commands) | block 3 | `smot_step3` |

The two speed figures in the config came from `fmseq.py`, the older
emulator, so that row checks the probe against the older tool, not
against a measurement. The engines and input bits were confirmed on
the machine long ago. Not run on the DP200: the status map, the
motor currents (command 2 writes PWM blocks 5, 7, 26, 28, 29, 30
there).

**The DP200's IO program (2026-11-30):** `--soc=6170 --io
--block=0x9340` (the IO block's place, from `extruder_send_config`;
104 bytes as on the 6270). The fan command is 11 there, with the fan
number at +0x20 and the percent at +0x24 (`--fan-cmd=11,0x20,0x24`).

| What | Probe | Our config |
|---|---|---|
| Fan 0 | PWM channel 0 | hot end fan `pwm1` |
| Fan 1 | PWM channel 1 | part fan `pwm2` |
| Fan 3 | PWM channel 3 | exhaust fan `pwm4` |
| Heater 0, full on (command 22) and off (23) | PWM channel 4 | nozzle heater `pwm5` |
| Heater 1, full on (24) and off (25) | PWM channel 23 | bed heater `pwm24` |

All five agree. The fan numbers in this table are the IO program's;
the motion program's fan function sends its own number minus one.

**The readers on the DP200's program (2026-11-30).** The 88PA6170
motion programs address strings and globals by absolute address
instead of through a table; `fn.py`, `calls.py`, `dbcalls.py`,
`paramblk.py` and `sites.py` now read both styles (`elfabs.py` tells
them apart by the whole program: 291 pc-relative adds in 360 000
instructions here, 28 540 in 466 000 on the 1X). On the 1X and 2X
their output is byte for byte what it was.

- **Shared memory map** (`paramblk.py`): emergency word 0x91d8, IO
  block 0x9340, `machine_Constraints` 0x93a8 (72 bytes), load block
  0x93f0 (116), unload 0x9464 (164), cleaning 0x9508 (76), filament
  check 0x9554, special modes 0x9568, FM command block 0x95c0, status
  block 0x9888 (112), test parameters 0x98f8. The load and unload
  places are the ones `fmseq.py` had by hand.
- **Filament commands:** load 15, 16 (and 44) and 17, unload 19 (and
  45, 56), cleaning 43. With the blocks loaded (`--mem`) the load's
  first part feeds up to 137648 pulses (the database's
  000_SC412_THRESPULSE, then error 412), the second 19500 pulses
  (003_2_PULSE) at 1376 pulses/s, the third pulls back 6882
  (003_4_PULSE).
- **Filament sensor:** the load (15) and the cleaning (43) react to
  bit 14 of the input word 0x0800165c and to no other bit: `xena46`.
  That is the cartridge-detect lever found by hand on 2026-10-18
  ([hardware_notes.md](hardware_notes.md); `[filament_switch_sensor
  cartridge_lever]` in `dp200_macros.cfg`), not a second sensor:
  stock's "filament sensor" in these sequences is that lever. With
  open filament it is not reliable (taped up by Sindoh's own
  open-filament mode), which is why our DP200 load and unload run
  measured lengths.
  The home inputs are bits 10 to 12 of the same word.
- **Fans** (`sites.py`, 65 calls in 17 routines): the motion program
  calls fan 1 the nozzle fan, 2 the cooling fan, 4 the main fan (the
  one-second thread's "MAINFAN OFF" switches 4), and sets fan 3 once
  at start-up to the database's FAN_EX. Through the minus one these
  are `pwm1`, `pwm2`, `pwm4` of the config, and `pwm3`, which the
  config does not define.
- **ADC inputs:** the IO program samples inputs 0 and 1 only. The
  nozzle heater's control reacts to input 0 (too hot and open), so
  the bed's is input 1; the config has them so. A reading out of
  range on either input stops both heaters, which is why the scan
  lists both for each heater.

**The DP200's sequences with stepped inputs (2026-11-30).** The
filament encoder is a count another core keeps in the status block
(+0xc, shared memory 0x9894; found with `--memreads`). The filament
sensor is bit 14 of the input word: **1 = empty, 0 = filament there**.

| Command | What moves | Ends on | Error if not |
|---|---|---|---|
| 15 load, part 1 | extruder forward at 40 mm/s, one pulse at a time | the encoder has counted 4, then 192706 pulses more (420 mm) | 411 if the sensor still reads empty after 458825 pulses (1000 mm); 412 if the encoder has not counted 4 within 137647 pulses (300 mm) of the sensor seeing filament |
| 16 load, part 2 | 19500 pulses (42.5 mm) at 3 mm/s (44: 23170) | pulse count | |
| 17 load, part 3 | back 6882 pulses (15 mm) at 40 mm/s | pulse count | |
| 19 unload | back 23855 pulses (52 mm) at 10 mm/s, then at 30 mm/s | once the encoder has run back 4 counts: the sensor has read empty for 22941 pulses (50 mm), or the encoder has stood still for 82588 pulses (180 mm) | stops by itself after 192706 pulses (420 mm) if the encoder never ran back |
| 43 cleaning | back 13764 pulses at 3 mm/s, then at 40 mm/s | the encoder has stood still for 73412 pulses (160 mm) | |

The limits are the database's (103_03_PRE_PULSE, 103_04_IGNORE_PULSE,
SC422_thresPULSE, 205_01_PULSE). This is what
[stock_routines.md](stock_routines.md) had from reading the code by
hand; here it comes out of runs. The clutch (`pwm6`, PWM channel 5)
is switched on and off around each.

**Status map** (`--status-map=30 --inputs=0x0800165c`): input bits
10, 11, 12 and 14 set bits 0 to 3 of the status word at 0x98d8: X, Y,
Z home and the filament sensor.

**Motor currents** (command 8 with one offset at a time, then 2): the
fields +0x10, +0x14, +0x18, +0x1c go to PWM channels 26, 28, 29, 30:
`pwm27`, `pwm29`, `pwm30`, `pwm31`, the config's X, Y, Z and E
outputs. High level 100 plus the offset, low 100 minus it, as on the
1X. The fifth field moves nothing.

**Unload speed against our macro:** the motion program's reset writes
103_04_SPD = 7192 (30 mm/s) and 103_04_PRE_SPD = 21579 (10 mm/s)
into the model's row itself (`db_set_var_int` with constants), over
an SQL default of 5394. So it is a model value of this program
version, not a per-printer one. Our `unload_fast_speed` is 25 mm/s
with 8631 in its comment: where that value came from is not traced
(another firmware version, or the dev printer's database).

Not known on the DP200: what fan 3 (`pwm3`) drives (owner's listen
test, TODO).

### 2X run 2, 2026-11-30: the first with the coverage list

Same inputs and rules as 2X run 1, with one change: the run could
only finish when every line of the procedure's coverage list had an
answer (local `intake_test_2x_v2/`). Result after two turns: 19 of 20
lines done, line 20 (every routine) partly (five screens and routines
not reached, listed).

**What the list changed.** Run 1 left two must-items out without
flagging them; run 2 answered both:
- **Motor drivers** (run 1: "not read"): TMC2224 on one UART, motors
  0 to 7 picked by GPIO 146, 147, 149 and strobe 152; every motor
  IHOLD_IRUN 0x1f00 and TPOWERDOWN 0x3a; GCONF 0x105 for E1 and E2
  only; no CHOPCONF, PWMCONF or TPWMTHRS written. The UART index of
  each motor came from the factory test's own list (X1 0, X2 1, Y 2,
  Z 3, E1 4, E2 5, C1 6, C2 7). Agrees with what we had (0x105,
  0x1f00) and adds the rest.
- **Timed switch-offs:** read.

**Where the two runs disagreed, run 2 was right:**
- **Y steps per mm:** run 1 had `ifNewYfact` as never written; run 2
  found `engine_serialNumberCheck`: a serial number starting "113"
  with the number from its fifth character between 71,000,000 and
  91,199,999 is an old Qingdao unit, 80.402 steps/mm; any other unit
  80.160. The owner's 2X is an old unit (checked against its database
  on the PC, the number not printed): 80.402, as our config has. **A
  per-printer value our installer must read** (the 1X's program has
  no such check).

**Right otherwise:** every pin, engine, enable line, sensor and sense,
heater, fan output, current channel, board revision difference, the
tool change and the second nozzle's offsets, as in run 1. New: the
leveling points' expected depths (the two front points 0.8 mm below
the rear center one: notches), the screen (800 x 480 panel HJ070NA,
touch on i2c4).

**Verdict on the method:** the coverage list did what it was for: no
must-item was left out silently, and the one disagreement between two
runs pointed straight at the value that needed reading again.

### 2X run 1, 2026-11-30 (Opus 5.5, the 1X open as sibling)

A fresh session followed the procedure for the 2X with its package
alone, the 1X's pages and config open as the sibling and everything
about the 2X off limits (brief and output: local
`intake_test_2x_v1/`). Two turns; no tool failed; no off-limits file
opened.

| Item | Result |
|---|---|
| Preload layout, checksum, block places, shared memory map | right; it found the probe's default layout wrong for this program and read the right one |
| Two carriages | right: X1 = stepper block 5, enable gpio56, home input bit 6 (gpio74), homes to the right; X2 = block 0, gpio164, bit 31 (gpio99), homes to the left; the carriage is a block field, not a motor bit |
| Shared engines | right: E1/E2 on block 3 with enables gpio53/44, C1/C2 on block 4 with gpio96/50 |
| Y, Z, probe | right (bits 14, 15, 13; gpio153 the probe supply) |
| Steps per mm | right; new: an unused `ifNewYfact` would give Y 80.160 |
| Heaters, ADC inputs, limits, thermistor bases | right: head 1 PWM 24 / ADC 4, head 2 PWM 4 / ADC 1, bed PWM 27 / ADC 2 |
| Board revision | right: one flag in `machine_Constraints` picks NAND (r1) or eMMC (r2) pins: fans 126/127 against 112/113, extruder sensors 135/134 against 121/120 |
| Filament switches and polarity | right (76, 80, 135, 134 on r1; set = no filament) |
| Fans | right, every output of our config; PSU fan 50 % idle |
| Pressure release (cam) home sensors | **answered where we had a guess:** head 1 = input bit 26 (gpio94), head 2 = bit 0 (gpio68), from the code that moves each head's cam (TODO 67 had "68 and 94, which is head 1's needs a hand test") |
| Tool change | right and more than ours: it decoded stock's "injection" after the first change (2 mm, which our macro left out) and the Flex variant (12 mm insert, 1 mm injection) |
| Second nozzle offsets | right: X and Y from `X2_AXIS_COMPENSATION` / `Y_AXIS_COMPENSATION`, Z from the difference of the two heads' `HomeZOffset` + `gapAdjust`; applied while T1 is active, with the signs |
| X1 home position | right: trip, then +19.35 mm + `HomeXOffset` (our 243.35 against 262.7) |
| Encoder words | right for the bay encoders (+0x18 head 1, +0x1c head 2); the extruder side +0x14 not listed |
| TMC driver register writes | **missing** (not read) |
| Timed switch-off delays | missing (the task table is indexed; no reader found its writer) |

Its feedback went into the procedure where it is a method (two
carriages, board flag, full-on commands, encoder words per head); the
tool points (`--moves` and `--heaters` with fixed fields, `blk.py`
branches, `strs.py` length, `xrefpc.py`) are in TODO 69.

### Run 3: the 1X, 2026-11-30, the first by another model

A fresh session on Claude Opus 5.5 followed the procedure as it stood
on 2026-11-30 (brief: local `intake_test_1x_v3/BRIEF.md`; output in
the same folder). The page and the tools were written by Claude Fable
5.2, so this run tests the notes as much as the 1X. It reached every
step and every routine of step 14 in two turns, touched no printer
and reported no off-limits file opened.

**Score against what we know** (our 1X config, the results above, the
owner's printer):

| Item | Result |
|---|---|
| Core programs, preload layout, checksum offset, block places, status block | right (the probe found the FM block itself, and the run checked it) |
| Command numbers, FM and IO, with block fields | right, and more complete than ours (IO 6, 8, 9, 15, 20 to 22) |
| Enable table, motor bit to stepper block, directions | right, every line |
| Home inputs and sense; status map incl. probe and the four filament switches | right |
| Steps per mm | right: X 80, Y 80.402, Z 2560, E 458.83, feed 220.21 (ours 220.35: ours is 0.06 % off) |
| Heaters, ADC inputs, limits (280/297/0; 120/123/-35) | right |
| Thermistor table base | nozzle right by a better method (IO command 6); bed 382 or 383 |
| Fans: numbers, outputs (PWM 1, 19, 9, 13, 21; GPIO 188, 112, 225, 127), names | right, with the program's own fan names |
| Fan rules and timed switch-offs | right, incl. ABS exhaust off at pause on the 1X |
| Lamp PWM 6, beeper PWM 18 | right |
| Motor currents | right for Y, Z, E, C; **new:** the X offset is sent in the bytes that share word 0 with the command number, so it never arrives and X runs at a fixed 0.5 (PWM 12 or 28). Our config writes X at 0.5029 on pwm29 (channel 28): consistent |
| TMC2224 settings (GCONF, IHOLD_IRUN, PWMCONF, TPWMTHRS) | right, and more than ours (TPWMTHRS per motor, Z's around moves) |
| Travel limits | X -38.2..232.5 right to the digit; Y -0.57..200.0 and Z -3.4..310.0 are stock's (ours 0..200.5 and -2..310 on purpose) |
| X and Y home position in the frame | missing (listed Unknown; the homing sequence itself is right, incl. the 43 mm X back-off and the -20.35 mm final move) |
| Material numbers | right |
| Shared memory map | right |
| Filament sequences | right, and **right where ours was wrong**: with the 1X's own head (1) the encoder words are +0x14 and +0x1c, not the +0x10 and +0x18 our run with head 0's mask printed (corrected above) |
| Enable mask for the load | found the same trap and ran both: the mask `engine_filaLoad` builds reaches the core as 0x106 (head 0) on paper, 0x200116 (head 1) in a print; how stock picks head 1 in a load is listed Unknown |
| Database lookup | right, every column found; row rule (`CONF` NO=4, `RECD` last row, others NO=1, `_byRowID` the material) stated more fully than ours |
| Draft config | sound where it gives values; positions it could not read are marked as placeholders, not guessed |

**Misses that are the page's or the tools':** two reader bugs
(`dblookup.py` skipped every read: its COLS lines start with the
address; `dbcalls.py` printed negative constants unsigned): both fixed
2026-11-30. The other 11 points of its feedback (`feedback.md`, "Changes
I would make") went into the procedure the same day, except the
effort note and the parser code list (step 15), added 2026-12-30.

### Run 2: the 1X again, 2026-11-29, after the corrections

A fresh session, the same package, one sitting. Output (local):
`D:\DP200\backup\intake_runs\intake_test_1x_v2\`. Everything it read for the
probe (layout, block offsets, checksum, command numbers, fields)
equals the probe's defaults.

| Item | Result against our config and notes |
|---|---|
| Step engine and enable line of X, Y, Z, extruder, feed | right, all ten |
| Home inputs X, Y, Z; leveling input | right (bits 31, 14, 15, 13; with the bit rule 99, 82, 83, 81) |
| Steps per mm, X home and limits | right, as in run 1 |
| Y home 5.31, Z home 3.1 | as in run 1: differ from our 5.5 and measured values; both explained below ("Y home: explained", "Z home: stock's own numbers") |
| Heater channels, their ADC inputs, limits | right |
| Thermistor tables | right, with a method for the table base that needs no built-in sizes |
| Part fan, exhaust fan (PWM), hot end fan and second exhaust (lines) | right |
| Fan 11 on PWM channel 9 and the line GPIO 127 | right as outputs; it names GPIO 127 the power supply fan's line (fan 12) and leaves fan 11 without a name. Our config drives both as one power supply fan |
| Control fan (13) | found, as in our follow-up |
| Lamp, beeper | right |
| Filament switches 80 and 120, leveling enable 153, nozzle voltage 69 | right; the level that means "filament present" not read |
| Motor currents | right, and it saw that the X offset never reaches the FM program |
| TMC set-up | right; adds the driver serial port and its select lines |
| Homing speeds and ramps | as the probe gives them |
| Database lookup | 203 engine columns, all found in our backup |
| Routines | 22 to a move table, 9 in part, 19 not reached |
| Filament motion pick-ups, microsteps, which pad is step and which direction | unknown, as expected |

**Second sitting, the same day:** step 14 finished, 81 routines
listed: 72 done, 6 in part (the leveling check's bolt-turn
arithmetic, the pressure cam's modes and home sensor, the start-up
heater test's branch order), 3 not reached (the FM program's own
load, unload and pipe-cleaning sequences, which need the run-time
parameter tables in the probe; the factory test; the active-leveling
plane in the C++ move planner). Checked against our routines page:
the limits, the bed center (114, 100), the leveling points (114,
200), (-4, 0), (232, 0) and the 150 C nozzle hold for leveling are
the same.

It found the database's engine reset: an unnamed function with 179
`db_set_var` calls, run from `engine_loadDBValue` at the first start
after the stored engine version changes. Our backup of the owner's
database holds that function's constant in 130 of the 131 columns
that could be resolved (the one difference is a user setting): the
first real check of the lookup.

Findings of that sitting that touch our notes:
- **Motor current offsets and regulator gains are model values**
  there: the reset rewrites them. Our carry-over row says "per
  printer". Reading them from the unit's database, as our install
  does, is right either way; the row's wording is too strong.
- **The power supply fan line (GPIO 127) is never driven by the fan
  command:** no routine sends fan 12, and only the GPIO set-up and
  the fan function reference the line (checked here with `xref.py`).
  Under stock it stays as the set-up leaves it; the speed is fan 11
  on PWM channel 9. Our rule that the fan runs with any heater stays
  as our own safety rule; it is not stock's logic.
- Stock asks the bed-empty question only on a user's homing; print
  start and leveling inside a print home Z without asking.
- Stock switches the nozzle heater full on by itself at start-up (a
  heater test) and does not home at start-up.
- Head 2's wipe and bin positions are constants in the program, not
  database values; the bin-full threshold is in effect never
  reached.
- The nozzle voltage line (GPIO 69) is switched off for a nozzle
  change.

Where it and we differ (TODO 69):
- **Driver settings: settled 2026-11-29, no contradiction.** The 1X's
  program writes GCONF 0x141 and 0x145 (with `pdn_disable`) and
  IHOLD_IRUN 0x1F1F, as the run read it and as our
  `tmc2224_setup.md` has it. The carry-over rule came from the 2X,
  whose program is different: it writes GCONF 0x105 (no
  `pdn_disable`), IHOLD_IRUN 0x1F00 and one threshold, in a single
  set of three writes. So the rule is a 2X fact, and the procedure
  now says to read the writes per model. One thing on the 2X is not
  explained: we read back GCONF 0x101 and IHOLD_IRUN 0x1F1F from its
  drivers on the machine, not 0x105 and 0x1F00; which drivers get
  the program's writes is to be read (TODO 67).
- **Y home: explained, 0.19 mm.** Stock sets Y to 427 pulses
  (5.31 mm) at the trip, then moves 442 pulses toward the front and
  rests at -15 pulses (-0.19 mm) plus the unit's `HomeYOffset` (0 on
  the owner's 1X). Our config takes that rest point as Y 0 and has
  the trip at 5.5. So our Y is 0.19 mm off stock's: a print sits
  0.19 mm further back than the same file under stock. Setting
  `position_endstop` to 5.31 plus the unit's offset would make them
  equal; a config change, the owner's call.
- **Z home: stock's own numbers, not a contradiction.** Stock sets
  Z to 7936 pulses (3.1 mm, its raw scale, not the print's zero) at
  the trip and moves 17664 pulses (6.9 mm) down to rest. A recorder
  saw 7.24 to 7.31 mm down for the same move. The difference is
  overrun: the bed stops 0.35 to 0.40 mm past the trip, and stock
  counts 7936 at the trip, not at the stop (inferred from the leveling
  recording; how the FM core gives the overrun back is not read).
  Our Z zero comes from a paper test, not from these numbers; why it
  should not come from stock's database is the next section.
- **Power supply fan rule:** it found no call that switches fan 12
  with a constant, so the rule "runs whenever a heater is on" is not
  confirmed from the firmware.
- **Database defaults:** it found the SQL text layer (PID gains 14
  and 120 in every row) and missed the code layer that sets the
  model's row (18 and 280, 80 and 40: found in run 1, and those are
  the values in the owner's database). The page now names both
  layers.

Tool faults it found, fixed the same day: two wrong usages in the
readers' README, `fdt.py` described wrongly, `args.py` ending on an
unknown name, the IO probe's output too long (`-q`). Its helper
scripts are now in `tools/intake/` (`blk.py`, `ioblk.py`,
`fieldtst.py`, `dtsum.py`, `sqldefaults.py`, `gpiodec.py`,
`strs.py`). Still to do from its list: `calls.py` (jump-table cases,
doubles, call by address), a routine view filter, a method for the
screen app's page list.

## Stock's ready height and print surface (2026-12-29, PC only)

Read in the 1X and 2X motion programs and checked by a second reader;
nothing was run on a printer. All heights in mm are Z distances below
the sensor's trip: the larger the distance, the higher the bed. Stock's
pulses run the other way: 7936 at the trip, fewer as the bed rises.
2560 pulses are 1 mm.

- `ENGINE_moveReadyPosition` is the same code in both programs. With
  active leveling off, Z goes to `HomeZOffset` + `gapAdjust` + 640
  pulses. The 640 (0.25 mm) is added to `gapAdjust` by the loader and
  taken off again when it is saved. Nothing else is added:
  `MachineZOffset` is not used there.
- The sum **without** the 640 is where the database puts the print
  surface; stock's ready position is 0.25 mm above it. That is the
  number to hold against a paper test.

| | 1X | 2X head 1 | 2X head 2 |
|---|---|---|---|
| `HomeZOffset` + `gapAdjust` (row 4) | 763 + 1792 | 3213 + 0 | 3249 + 0 |
| Ready height, active leveling off | 1.852 mm | 1.595 mm | 1.581 mm |
| Print surface by the database | 2.102 mm | 1.845 mm | 1.831 mm |
| Print surface by our paper test | 2.100 mm | 1.420 mm | not done |

- **With active leveling on, `HomeZOffset` is not used.** It is on in
  the owner's 1X database (off in the 2X's), and a file can ask for it.
  Stock then touches the notches again before the print and takes those
  touches + 0.6 mm + the gap. So an ordinary stock print on that 1X
  does not use the 763, and its ready height is not the 1.852.
- **`HomeZOffset` is a leveling result.** Stock's bed leveling writes
  it: the average of the three notch points plus 1536 pulses (0.6 mm,
  "PEICoating"). Each point counts with the largest value of its three
  tries (the shortest rise). Head 2 of the 2X has one point only. The
  1X held 1233 before stock's leveling of 2026-11-22 and 763 after it;
  the recording of that leveling gives 759.
- **`gapAdjust` is a setting** ("MoveZ Offset"), not a calibration
  result: 0.70 mm on the 1X, the default 0 on the 2X.
- **Why the 2X does not fit:** its value is from another bed height.
  3213 means touches 2.445 mm below the trip. Ours averaged 2.210
  before the owner turned the wheels and 2.043 after, just before the
  paper test. That is 0.40 of the 0.43 mm. Part of it may be the way
  of measuring: on the 1X stock's touches read 0.05 to 0.10 mm deeper
  than ours in the same bed state. When the 3213 was written is not
  known.
- **So `position_endstop` is not to be written from the database.** On
  this 2X the old value would put Z 0 0.43 mm inside the bed; the 1X's
  own earlier value (1233) would have put it 0.18 mm above the surface.
  The 1X's 0.002 mm is partly luck; about 0.1 mm is the best to expect.
- The G-code side: the parser starts with Z 0 at the ready position and
  `G28` sets no Z, so a file's Z 0 is 0.25 mm above the assumed
  surface. Sindoh's slicer can take 0.15 mm of that back with
  `M206 Z-0.15`. By the settings in the headers of the 2X's 14 example
  files, six of the seven ABS files use it with and without a raft; the
  seventh and all PLA files only without one. All 14 print a raft, so
  only those six carry the line. What `M206` does is in the planner
  section below.

## The set-up blocks in the probe (2026-12-11, PC only)

The two blocks the driver set-up copies from globals were zeros in the
probe's preload until now. `paramblk.py --global=... --word=...`
builds them from the unit's database, and the probe loads them with
`--pre` (local files `1x_files/probe/setup_1x.txt`,
`2x_files/probe/setup_2x.txt`). `--watch=OFFSET:LEN` says which words
a core program reads.

| | 1X | 2X | 7X |
|---|---|---|---|
| `machine_Constraints` in the shared memory | 0xa908, 144 B | 0xa908, 152 B | 0x15de8, 256 B |
| Word +0: the model word | read by the FM core at start-up and in command 2 | at start-up | not read |
| The board revision | none | **+4**, from `engine_checkBoardRevision`: 0 = "V01 NAND", else "V02 EMMC"; the FM core reads it in several commands and prints `FM-BRev` | none found |
| `CONF_ENGINE_SPMODE.ifBedNotUsed` | +0x5c, read by the IO core on every timer pass: not 0 makes it ignore the bed commands ("Ignored BD01, by SC") and stop the bed PWM | +0x60, the same | not read |
| Read by a core besides those | nothing | +0x90 once | +0x50 to +0x8c in FM command 54: eight doubles, the unit's axis factors (`CONF_ENGINE_GEAR_RATIO` XFact, YFact, ZFact, EFact, each in two forms). The motion program rewrites the block and sends command 54 (`reloadAxisFactValue`) at start and whenever a factor is changed: on the 7X the FM core scales moves by them |
| Filtering block (`MCONF_ENGINE_FILTERING`, rows 0 to 3, 24 B each: Timebase, Threshold, RPlus, RMinus, FPlus, FMinus) | `sindoh_Constraints`+0x98c at 0xabbc | +0xe50 at 0xac9c | (two parts, not run) |

- **The filtering block** is read by the IO core at start-up; with it
  loaded IO command 20 prints "Period: 816 Th.: 50 Raise: 1 Fall: 1"
  for each extruder input (768 / 0 / 0 / 0 with zeros): it sets the
  input filters of the extruder inputs. Nothing else in the surveys
  changes.
- **The model word** is not from the database: `engine_getMachineModel`
  turns the model ID into it (the same table in the 1X and 2X
  programs, the 1X's has the 1X line more): `3DP200...` 0x01000100,
  `3DP200C` 0x01000200, `ST3000` 0x01000400, `3DP201...`/`3DP202`/
  `RDPL` 0x02000100, `RDPH` 0x20000100, `3D2X...`/`3DP303`/`RDPR`
  0x10000100, `LEON3D2XQ` 0x10000800, `B101500`/`RIZE2XCKH`
  0x10002000 (2X program only), `3D1X...`/`3DP302`/`RD1X` 0x40000100;
  anything else 0x10000100. Bits 24 to 30 are the family (the mask
  0x73000000 the loader keeps), the low bits the brand. The database's
  `ifDBInit` holds the family bits with the engine version, not this
  word. On the 1X's FM core only the `RDPH` bit changes anything (one
  PWM set-up word in command 2); the 1X and 2X bits change nothing in
  either core.
- **The 2X board flag in the probe:** revision 0 gives the extruder
  sensors GPIO 134/135 and revision 1 GPIO 120/121 in the status map,
  as the second blind run read from the motion program.
- **The results of 2026-11-29 hold:** enable table, moves, fans,
  heaters, status map and currents are byte for byte the same with the
  blocks loaded, on both models (12 runs).

**Reader faults found on the way (fixed):**
- `fieldtst.py` and `blk.py` stopped at the first data word inside a
  routine (a literal pool), so everything after it was missing: on the
  1X's `machine_Constraints` 105 lines instead of 72 (all the loader's
  stores among them), on the 7X's 149 instead of the blind run's 135.
- `dbcalls.py` did not follow a row counter multiplied by a constant
  (`mul`): 25 per-row stores of the 1X's loader printed as "?" (the fan
  table, the plumb table, the filtering table).
- `paramblk.py` read one-row tables (`INST_MACHINECOUNT`, row 1) at
  row 4 and found nothing.

**The fan command is read by the probe itself** (`--fans` without
`--fan-cmd`): from `mech_fan_control_config`, on all five programs:
1X and 2X 5 / +0x1c / +0x20, DP200 and 3DWOX 1 11 / +0x20 / +0x24, 7X
105 / +0x1c / +0x20 (each agrees with `ioblk.py`). `runfn.py` runs
routines of an 88PA6170 program (library calls return 0), but none of
the three we hold has a ramp table routine: their tables are in the
file.

## Stock's move planner (2026-12-11, PC only)

Read from the 1X motion program (C++ classes `gMungerC`, `parsedDataC`,
`moveBufferC`), main constants compared with the 2X program. Jerk
defaults, ring size, the speed table and the plane formula were
checked a second time against the program.

**What it is:** the classic Marlin planner of its time. A per-axis
"jerk" (speed change) limit at corners, a 16-block ring with a
reverse and a forward pass, trapezoids. No junction deviation, no
pressure advance, no arcs, no feed rate override, no firmware
retraction.

**The path of a move.** G-code line → `parsedDataC::parseGcode` →
200-byte move record → `gMungerC::ProcessXYRampNewAccel` (corner speed
and look-ahead) → 100-byte `MoveCommandStruct` → segment store →
`printing_thread` → `StepperNewAccelMove`, which sends the structure
unchanged as FM command 32. A Z-only block goes out as a plain Z move.

**Codes the parser takes** (anything else: "Unsupported GCode"): G0,
G1, G4, G28, G90, G91, G92, G200; M2, M72, M82, M83, M104, M106, M107,
M109, M135, M140, M190, M206, M226, M605, M702, M800; T; and Sindoh's
`;` comment lines (22 kinds, one switches active leveling on).
- G90 and G91 do nothing: X, Y, Z are always absolute. M82/M83 switch
  E. G92 only takes E (and A, B).
- Letters E and A are extruder value 1, B is value 2.
- F is mm/min, kept from line to line, start value 200 mm/s.
- Steps per mm in the parser: X 80, Y 80.402 (2X: 80.16 on newer
  units), Z 2560, E 458.83.
- **Clamps:** X 0..228 (the two park values -38.2 and 262.7 pass),
  Y 0..200, Z 0..302 (189 on the short model), F at most 200 mm/s.
  Each clamp raises a parser error.
- A line with more than 200 mm of retraction, or with far more
  extrusion than travel, is an error (409, 407).
- The first line that moves Z together with X or Y switches "spiral"
  mode on for the rest of the file (and active leveling off, below).

**Speeds.**

| Axis | Stock | Ours (1X) |
|---|---|---|
| X/Y | table top 197.7 mm/s, feed clamp 200 | `max_velocity: 197` |
| Z in a print | always 2.0 mm/s, no ramp | `max_z_velocity: 12` (the table's top; homing and jogs) |
| E with a move | follows the major axis by step ratio | same |
| E alone | table 20..86.7 mm/s; at or below 20 no ramp | `max_extrude_only_velocity: 86` |

**Acceleration.** The planner has no acceleration number. Speeds are
indexes into a fixed table of the major axis's speed after n ramp
steps (`XYAccelSpeedmm`, 647 entries from 2.34 to 197.7 mm/s; the
same bytes in the 2X program); the FM core runs the ramp from the
table's step periods. As an acceleration that is about 400 mm/s² up to
22 mm/s, 2400 to 2500 between 43 and 142 mm/s, and up to 4500 near
the top; from rest to full speed the average is 2420. Ours:
`max_accel: 2500`. E alone: about 1100 mm/s² (ours 1100). Z table:
100 to 160 mm/s² (ours 100).

**Corners.** Jerk XY 20, Z 0.1, E 5 mm/s (`CONF_ENGINE_JERK`, row 4;
the program's defaults are the same).
- Start and end of a path: half the jerk, 10 mm/s.
- Between two moves: if the change of the XY velocity vector is over
  20 mm/s, the corner speed is scaled down by 20 / change.
- So a 90 degree corner is taken at 14.1 mm/s, and a corner under
  about 6 degrees at 197 mm/s is not slowed at all.
- **Ours:** `square_corner_velocity: 14` since 2026-12-11 (owner's
  decision; Klipper's default is 5). Under Klipper it also sets how fast
  Z may start out of an X/Y move, and the 2X's Z motor slips at 14
  (hardware_notes.md, "Z slips on lifts"; TODO 73).
- Look-ahead: a block goes out when 14 are waiting.
- `AccelE` / `DecelE` (both 0 in the database) do nothing: the setter
  stores nothing and the getters return 1.0.

**Active leveling: stock tilts every print move.** Not in the
planner but in `printing_thread`, per block:
- On when the file asks for it or `CONF_ENGINE_LEVELING.ifActiveLevel`
  is 1. **It is 1 on our 1X** (row 4) and 0 in the 2X database we
  hold.
- Before the print stock touches the three notches
  (`engine_leveling_L`) and keeps the three heights.
- `getActiveLevelingCalc` is the plane through (114, 200), (-3, 0)
  and (231, 0) mm, plus 0.6 mm ("PEICoating", 1536 pulses: the
  notches sit that far below the print surface, as we measured on the
  2X).
- For each move block the Z steps are set to the plane's difference
  between the block's start and end, so the bed follows the tilt
  while X and Y move. Layer changes go out unchanged. There is no
  mesh. Off in spiral mode.
- **Ours** (since 2026-12-11): `PRINT_START` measures the same three
  notches before every print and Klipper's `bed_tilt` follows the
  plane, set by `_LEVEL_TILT` with the fork's `SET_BED_TILT`. Unlike
  stock, the correction is zero at the bed center and the 0.6 mm is
  not used: the notches give the tilt only, never Z zero. Not run with
  motion yet (TODO 74). The 2X config has the same option, measured
  with head 1, on by default since 2026-12-19 (owner; its stock database
  has it off).
- `CONF_ENGINE_ACTIVELEVELING` (ten factors, all zero) has no reader
  that we found.

**1X only:** T0 is cartridge index 1 and T1 index 0
(`swapExNoFor1X`); the parser starts at X -38.2.

**The other M codes** (2026-12-29, 1X program, read twice; not tried on
a machine). On a 1X none of the first nine steps a motor:

| Code | Handler | What it does |
|---|---|---|
| M2 | 0x1425c4 | end of file: every later line is refused |
| M72 P1..4 | 0x13ebfc | plays a tune; P2 is empty, any other P or none plays four notes |
| M104 S T | 0x13ee1c | nozzle target, no wait; above 0 it also sets that nozzle's fan to 100 % |
| M109 S or R, T | 0x13fd94 | the same, then waits. R: until the heater core reports at temperature. S: until that, or until the reading is above S, whichever comes first. After about 300 s an emergency stop, error 308 |
| M140 S | 0x140090 | bed target, no wait, no limit check |
| M190 S or R | 0x140248 | bed target, then waits as M109 does, with no time limit |
| M106 S T | 0x13f014 | part fan: S below 1 is a fraction, from 1 up it is out of 255; no S or a negative S is 100 %; 1 to 7 % becomes 8 % |
| M107 T | 0x13fc40 | part fan off |
| M135 T | 0x13f9c4 | the same as T; the engine ignores it on a 1X |
| M206 X Y Z | 0x1420d0 | adds the values to the current position and moves there, but does not store the new position: all later moves are shifted by it |
| M226 | 0x13f58c | pause; the pause itself moves |
| M702 | 0x13fb88 | pause, then unloads the filament |
| M605, M800 | 0x13f2e4 | S2 **or no S**: tandem mode and a move to the ready position, with no 1X check there; any other S only prints "Single MODE" |

In the 2X program M2, M72, M140, M190, M206, M226, M605 and M702 are
the same instructions; M104, M106, M107, M109 and M135 differ in size
and are not read.

**Not read:** the comment kinds, what the FM core does with a block
whose longest axis is E, and the 2X's tool change handler; what M109 R
does with a nozzle above its target.

## Stock's factory test (2026-12-11, PC only)

Read from the 1X and 2X motion programs (source file name
`engineJigFT.c`). The entry through a USB serial adapter, the mode
list and FM commands 63 and 64 were checked a second time against the
program. The full write-up, with every serial command and address, is
public in the research repository:
[factory_test_mode.md](https://github.com/catawalks/sindoh/blob/master/docs/factory_test_mode.md).
The stock kernel has only the `ftdi_sio` USB serial driver, so the
adapter that triggers the mode is an FTDI one (checked on both
printers 2026-12-11).

**Three things worth knowing.**
- **A USB serial adapter in the printer at start puts stock into
  factory test mode.** `engine_thread` opens `/dev/ttyUSB0`; if that
  works it sets test mode 9 and skips the normal start-up.
- The mode is otherwise `CONF_ENGINE_GENERAL.jigMode` (0 on both our
  printers). Stock's console command `jigset N` writes it, and the
  printer then starts in that mode at every boot.
- FM commands 63 and 64 are the test's "rotate" and "find home"; the
  motion program only sends a motor mask. What the FM core does with
  them was run in the command probe on 2026-12-29, twice, with the same
  result on the 1X and 2X programs (table below). **Command 63 has no
  sensor stop and must never run on an assembled printer.** Not tried
  on a machine.

| | Command 64, "find home" | Command 63, "rotate" |
|---|---|---|
| Moves | one pass, direction bit 1 | direction bit 1, then back |
| Length | at most 3,200 pulses (C 1,536): X 40 mm, Y 39.8, Z 1.25, E and C 7.0 | 16,000 pulses (C 7,680): X 200 mm, Y 199, Z 6.25, E and C 35; half for E and C when all eight motors are in the mask |
| Rate, no ramp | X, Y, Z 9,900 pulses/s, E 12,376, C 6,188 | 3,094 pulses/s |
| Ends | at the first change, either way, of a masked motor's own input, or when one motor has gone its length; the first motor ends it for all | only when the length is done |
| Result bytes | +1 for the motor whose input changed | changes on 10 inputs and 4 encoder counters, each counted after 11 passes away from the last accepted value; the bytes wrap at 255 |

- The rates are upper limits: all masked motors step together, at the
  pace of the slowest one.
- By the direction bit (inferred from stock's homing and our configs)
  X goes toward home, Y and Z go away from it, and E and C pull back.
  So 64 is a bench check, not a homing move.
- Command 64 with mask 0 never ends.
- Neither switches a motor's enable line. The motion program does that
  first with command 36; on the 1X that call leaves X1, E1 and C1 off.

**Modes** (`engine_doJigJob` switches on the mode):

| Mode | Name | What it does |
|---|---|---|
| 1 | Extruder | feeds and retracts forever |
| 2 | Bushing | X/Y home cycle forever (FM commands 24, then 23) |
| 3, 4, 5 | XMove | head 1 back and forth between fixed positions |
| 6 | UPCs | nozzle 1 to 220 C and reads status forever |
| 7 | LEVELING 1 | heater and extruder jig run from the screen: heat to 200, cool to 110, feed, with a fan lock watch |
| 8 | LEVELING 2 | level sensor distance: five Z homes with FM command 37, middle three averaged; pass 2.0 to 4.5 mm |
| 9 | FTMODE | a command interpreter on the USB serial port (below) |
| 10 | XMove for Prime | both heads at 80 C with fans, fail on a fan lock |
| 11 | NOZZLE_WRITE | writes and checks the nozzle's memory chip |
| 12 | YMOVE | Y back and forth |
| 13, 14 | 2X only | another Y cycle; "RHEA" extruder mode: heaters to 270, both X motors running |

The cycle modes count each cycle in the database
(`RECORD_ENGINE_JIG_COUNT`).

**FTMODE** (115200 baud, commands like `&x1motor&`, answers `$OK$` /
`$NG$`). It first turns 40 pads into plain GPIO, then tests by
loop-back: it drives one line and reads another on the test jig.
- RAM size, MAC address (read and **set**: it writes the U-Boot
  environment), Wi-Fi, camera, audio, Ethernet (it **overwrites
  `/etc/network/interfaces`** from the backup copy), touch screen,
  the two cartridge chips, the firmware version script.
- Motor drivers: every driver must answer on the UART. The 1X
  command skips motors 0, 4, 6, which again says the 1X has X2, Y, Z,
  E2, C2.
- Motors: "find home" per motor (FM 64) and "rotate" (FM 63), which
  counts the touches of 14 inputs: the eight home inputs, two
  pressure release homes, two front and two rear filament encoders.
  Pass: more than 17 touches each.
- Thermistors: bed 20 to 30 C at room temperature.
- `&heateron&` switches bed and nozzle full on (targets 150 and 280)
  and nothing in the test switches them off.

**Lines the test names** (GPIO number; "back" is the jig's loop-back
input):

| Name | Line | Back |
|---|---|---|
| Level sensor enable | 153 (and 185 driven low) | 81 |
| Bed heater | 73 | 14, 15 (202, 203 must read 0 first) |
| Nozzle heater 1, 2 | 106, 218 | 97, 209 |
| Lamp | 108 | 104 |
| Amplifier shutdown | 180 | 157 |
| Clutch 1, 2 | 174, 177 | 167, 159 |
| Pressure release 1, 2 | 191, 148 | 192, 85 |
| Solenoid 1, 2 | 109, 211 | 84, 160 |
| Nozzle fan 1, 2 | 188, 225 | lock 224, 216 |
| Cooling fan 1, 2 | 215, 103 | lock 217, 161 |
| Power supply fan | 183 | lock 210 |
| Main fan 1 | 213 | lock 175 |
| Main fan 2 | 112 (2X NAND board: 126) | lock 114 (128) |

Motor masks of FM 63 and 64: X1 0x1, Y 0x2, Z 0x4, E1 0x8, E2 0x10,
X2 0x100, C1 0x100000, C2 0x200000 (the enable command's bits).

**What it writes that stays:** the database (`jigMode`, the cycle
counts, `CONF_ENGINE_JIGPARAM.JIG_PARAM1`), the U-Boot environment
(MAC), `/etc/network/interfaces`, the nozzle chip (mode 11). No fuse,
NAND partition or cartridge chip write was found in the test code.

**`testParam`:** a 224-byte block the motion program copies into the
FM core's memory at every start with one value set (double 0 = 0.1,
"autoleveling final threshold"); the console can change fields.

**2X:** the same test, pads and limits. Two more modes, the screen's
control codes shifted by one from 3 up, and the first pad set-up
depends on the board (NAND or eMMC).

**For us:** nothing of this runs under our system (stock's program is
stopped). Two cautions for a printer on stock: no USB serial adapter
in its port at power-on, and never `jigset`.

**Not read:** the FM core's side of commands 23, 24, 37 and 18; the
extruder inputs of command 64 on the 2X's other board revision; the
unit of the nozzle thermistor window (1.965 to 1.985); the names of
fans 8, 9, 11, 12; the screen app's side of the jig pages.

## Other answers the procedure's steps used to carry

- **Device trees:** the 2X's `mv6270-Prime-r2.dtb` is the 1X's
  `mv6270-1X.dtb` byte for byte.
- **Stepper block registers:** two layouts known, the DP200's and the
  1X's, which is the DP200's moved up by 0x28.
- **Database row:** on the 1X `NO=4` for `CONF...` tables, `NO=1` for
  `INST_`, `MCONF_` and `HIST_` tables, a row per material or channel
  where the read is by row ID (read from the program in the first
  blind run). The DP200 and 2X engine tables are read at `NO=4` too.
- **Databases we hold** (local only): four, from three models (two
  DP200, the 1X, the 2X). They share 49 tables; 16 engine tables with
  290 columns are in all four; the 1X adds
  `CONF_ENGINE_ACTIVELEVELING`, the 2X that and
  `CONF_ENGINE_GEAR_RATIO`. No update package carries a database
  (checked on the 7X and 2X packages).
- **Database defaults:** on the 1X `update.sh` runs the motion program
  with `--run-initialize-db`; about 180 values are written by
  `db_set_var` calls.
- **One-way writes:** the 1X's `run.sh` and `update.sh` write a key to
  `/sys/class/efuse/efuse_op/rkek` when `/proc/cpuinfo` does not show
  exactly four processors. The same block is on the owner's 1X and in
  the 2X's card image.
- **Leveling points** on the 1X and 2X are notches below the print
  surface.
- **Stock screen app:** the 1X's is the 2X's with parts commented out.
- **A line on one board only:** GPIO 69 on the 2X.
- **Reads the unit's database at install:** `install/x1/x1_machine_cfg.sh`
  (the 1X's motor currents).

## Where each carry-over rule was first seen

| Rule (short) | First seen |
|---|---|
| Parked head inside its home sensor's zone | 1X, 2X |
| Z homes upward: bed-empty answer first | DP200, 1X, 2X |
| Power supply fan with any heater | 1X |
| Nozzle-contact points are notches: leveling only | 1X, 2X |
| A line of one board must not be defined on another | 2X |
| Freeze stock's watcher first; never `/` read-only; never `watchdog_reason` | 1X, 2X |
| Stock writes fuses when the processor count is not 4 | 1X (blind run 2026-11-29) |
| The one head can be head 2 of the two-head program | 1X |
| Stopping the stock app before Wi-Fi is up | 3DWOX 1 |
| TMC drivers at power-on defaults without the stock program | 3DWOX 1, 1X |
| Holding current ignored with stock's driver settings | 2X |
| Shared step engines, enable lines switched by the tool change | 2X |
| Each head reaches its bin from its own wall side | 2X (owner) |
| Motor current offsets are per printer | 1X |
| No digit in the middle of a command or macro name | Klipper |

## Test runs

Order (owner, 2026-11-29): the 1X first, because it is the model we
know best, so a difference is most likely the procedure's fault; then
the 2X: does it find what we are still missing, and does it agree with
what we have.

### Run 1: the 1X, 2026-11-29

A fresh session, the package `ROD1X_190917_1` only, one sitting.
Output (local): `D:\DP200\backup\intake_runs\intake_test_1x\` (sheet, routines,
lookup, draft config, Unknown list, feedback on every step, and the
readers it wrote in `scripts/`).

| Item | Result |
|---|---|
| Identity, model IDs, boards, storage, boot chain, guards | right; found the fuse write and the database's default code, which we had not |
| Steps per mm | right: X 80, Y 80.4, Z 2560, E 458.83, feed 220.2 (ours 220.35) |
| X home, soft limits | right: sensor at -17.85 mm, minimum -38.2, maximum 232.5 (our config, to the digit) |
| Y home | sensor trips 5.31 mm before the rest point, then a 5.5 mm move; ours has 5.5 as the endstop position: explained above ("Y home: explained") |
| Z home | trips 3.1 mm above the program's zero, then 6.9 mm down; ours measured 7.24 mm down: explained above (overrun) |
| Parked head in the sensor's zone | right, with stock's own move off (X 35 mm, Y 10, Z 10) |
| Driver type and register set-up | right (TMC2224, values as in our set-up page) |
| Database lookup | done for the motion program: 338 table and column pairs, the row rule, the defaults |
| Motor, sensor, heater, fan pins; ADC channels | **missing, all of them** |
| Speeds and accelerations | missing |
| Routines | homing complete; leveling and cleaning outlined; about ten not reached |
| Thermistor tables | right (nozzle points compared) |

Why the pins are missing: they are in the core programs' commands, the
emulator runs their start-up only, and the page had claimed the
emulator gives the pins. That was our mistake, not the session's. The
core programs themselves were there (inside the motion program).

Why the routines stopped at homing: the run was one sitting, and about
a third of it went into writing readers the page had not named
(`elfcalls.py` shows calls without arguments). The routines it did
not reach are readable in the motion program with those readers:
order, distances, waits and database values. Only speeds need the
core programs.

Leaks found by the session (it took no value from any, and listed
each): the key table sat in `other_models.md` among model facts; the
procedure's own examples and the "first seen" column; the probe's
default checksum offset; `tools/README.md`'s bring-up notes;
`tmc2224_setup.md`'s second column. Fixed 2026-11-29: this page, the
key page (sindoh `docs/update_packages.md`), the probe's `--sum` made
a required argument. Still open: the two tool pages (the brief tells
the session how to treat them).

Changes made to the procedure from this run: the two layers; inherit
pins only on equal core programs; steps 1, 5, 6, 8 to 11, 13 to 15;
the tools notes; the carry-over list; the gaps; the test rules
(several sittings, a "not reached" list, checksums delivered).
