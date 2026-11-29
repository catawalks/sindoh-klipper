# Taking in a model or board revision from its stock firmware

**Status (2026-11-29): first written version, not yet tried as written.**
The steps are the ones that were done by hand for the 1X and the 2X,
put in one order. The first test is a fresh session running it on a
model we already know and comparing the result (last section). Project
entry: [PROJECTS.md](../PROJECTS.md) #14.

**For a session picking this up as a side project:** this page is the
whole job. Read "Rules" and "The principle" first, then work through the
steps in order and fill in the model sheet. You need no printer.

## The principle

Sindoh's own software does everything the printer can do, on every
board it was sold with. Whatever it does, it wrote down as code,
scripts, a device tree and a database, and all of that can be read. So:

- **No guessing.** Every value in the model sheet names where it was
  read (the source tags below). What cannot be read goes in the
  sheet's "Unknown" list with what was tried. An empty cell is fine;
  a plausible number without a source is not.
- **Follow stock's own branches.** Where stock tells models, boards or
  options apart, write down the test it uses and each path it takes.
  That is how we learn what each one needs from our side, and how our
  installer can make the same test on the unit.
- **Carry over what a sibling already taught us.** Same board, same
  rule. The carry-over checklist (step 17) is not optional.
- **A machine confirms; it does not explore.** What is left for a real
  printer is listed at the end and is short.

Source tags, one per value:

| Tag | Read from |
|---|---|
| `C` | the motion program's code (function named) |
| `U` | a motion-core program run in the emulator (register log) |
| `D` | the settings database (table, column, row) |
| `S` | a stock script (file, line) |
| `T` | the device tree (node) |
| `K` | a kernel module (function) |
| `P` | the update package itself (file names, layout) |
| `I` | inherited from a sibling model, with the proof that the part is the same (same board name, same device tree md5, same code) |
| `M` | a real machine (survey report, recording); never needed for a first draft |

## Rules

- **Read, never run.** Stock programs and scripts are opened, unpacked,
  disassembled and emulated on the PC. They are not executed, on the PC
  or on a printer. Never run a vendor script unread; never run
  `/snapshot_version.sh` (it writes the U-Boot environment): read it as
  text.
- **Downloads are untrusted:** each in its own folder, our scripts
  elsewhere, Python with `-I`.
- **Sindoh's files stay local.** Binaries, scripts, images, the
  database and disassembly never go into a repository. What is
  published is our own text and tables about them. The database has
  private tables (network, accounts, serial numbers): never print or
  publish them; keep serial numbers out of reports.
- **Nothing here touches a printer.** No motion, no heat, no writes.
  Anything that would is "left for a machine" and the owner's call.
- **One home per fact** ([README.md](README.md)): model facts go in
  the sindoh repository, our port's plan and config here.
- American English.

## The two layers (88PA6270 models)

The first blind run (1X, 2026-11-29) showed what the page did not say:
the firmware is two layers, and they hold different things.

- **The motion program** (the big ELF, with names) holds positions,
  distances in pulses, the order of every routine, the database
  values, the model and board tests, and the few GPIO lines it opens
  itself. It talks to the motors, heaters and fans by **command
  number** only.
- **The two core programs** (IO and FM, no names) hold every motor
  pin, sensor pin and level, PWM and ADC channel, every speed and
  acceleration, and the safety limits.

Steps 8, 10, 11, 12 and 14 are finished only when the core programs'
**commands** have been run or read, not just their start-up. Today
only the start-up can be run (`x1_ucode_probe.py`). So, for now:

- If the model's core programs are **byte for byte** those of a model
  we have on the bench, its pins, channels and speeds are inherited
  (tag `I`, proof: the checksums). Compare first; it takes a minute.
- If they are not, the intake delivers everything of the motion
  program's layer, and the pin tables stay in the "Unknown" list until
  the command probe exists (see "Gaps today"). A draft config without
  pins is the honest result, not a failure of the session.

Checksums of the core programs seen so far (md5 of
`io_ucode_data_H` / `fm_ucode_data_H`, 2026-11-29): the 1X package
`ROD1X_190917_1` and the owner's 1X have the same FM program and IO
programs that differ by 16 bytes in length; the 2X's (`PRIME_210419_2`)
differ from the 1X's in both (IO 380 bytes longer, FM 60); the 7X's
(`RODNH_210602_1`) are other programs altogether (IO 25000 bytes
against 18428, FM 27281 against 32632). The 2X's start-up log matched
the 1X's write for write, which is why its pins could be taken over;
the 7X's will not be that easy.

## What you start with

1. **The model's update packages**, every version that can be found
   (the newest, and the oldest, since board support was added over
   time). Sources and the cipher and key per firmware line:
   [sindoh: other_models.md](https://github.com/catawalks/sindoh/blob/main/docs/other_models.md).
   Local copies: `D:\DP200\backup\oem_models\<model>\` with `dl/` (the
   zip), `x/` (unpacked), `dec/` (decrypted scripts and archives, with
   file lists), `app/` and `root/` (files pulled out).
2. **The sibling models' pages and files**, for comparison:
   sindoh `docs/1x.md`, `1x_stock_routines.md`, `2x.md`,
   `2x_stock_routines.md`, `model_ids.md`, `dp200_family_models.md`,
   `tmc2224_setup.md`, `prime_sd.md`, `3dwox1.md`; local `1x_files/`,
   `2x_files/`, `RE_analysis/`.
3. **The tools** in `tools/` (table in [tools/README.md](../tools/README.md)):

   | Job | Tool |
   |---|---|
   | Disassemble functions of the motion program by name, with strings and symbols resolved | `elfdis.py`, `armdis.py` |
   | Outline of a function: its calls, strings and globals in order | `elfcalls.py` |
   | The GPIO lines the motion program opens | `sindoh_engine_gpio.py` |
   | Run a motion-core program in the emulator and log every register access | `x1_ucode_probe.py` (88PA6270), `fmprobe.py`, `pwmprobe.py`, `fmseq.py` (88PA6170) |
   | Disassemble a kernel module's functions | `kodis.py` |
   | Read the settings database | `dbdump.py`, `dbcols.py`, `stockparams.py` |
   | Thermistor tables from Sindoh's lookup tables | `gen_thermistors.py` |
   | Check a draft config: pin names, every macro compiles, Klipper's batch mode | `cfgcheck.py`, `cfglint.py`, `klippy_batch_check.sh` |
   | Our firmware in the emulator | `kemu.py`, `pemu.py` |

   Needs `pyelftools`, `capstone`, `unicorn`. The motion program keeps
   its dynamic symbol table, so functions and variables have names.

   Found in the blind run:
   - Under `python -I` the three modules are not on the path of this
     PC's Python 3.15. Until they are installed properly, a wrapper
     that adds their folders works (`intake_test_1x/scripts/t.py`).
   - `sindoh_engine_gpio.py` needs a listing made with
     `arm-linux-gnueabihf-objdump -d` (in the WSL Debian).
   - `elfdis.py` does not resolve strings in the 6270 motion program
     (position-independent code); `elfcalls.py` shows calls without
     their arguments; `stockparams.py` needs a decompiler snapshot and
     DP200 names; `dbdump.py` and `dbcols.py` print whole tables, so
     not for private ones; `gen_thermistors.py` has the DP200's table
     sizes built in (they fit the 1X).
   - Readers written in that run, local in `intake_test_1x/scripts/`,
     to be cleaned up and moved into `tools/`: `calls.py` (every call
     of a function with its arguments followed back), `dbcalls.py`
     (every database read and write with table, column and target),
     `dblookup.py` (runs a lookup against a database, engine tables
     only), `fdt.py` (device tree reader), `fn.py` (listing with
     strings, globals and literals), `xref.py`, `callers.py`,
     `cutsym.py` (cut a data symbol out), `untar.py` (unpack on
     Windows: regular files, full list with link targets).

## Steps

Each step says what to read, how, and what goes into the sheet. Do them
in order: later steps lean on earlier ones.

### 1. Unpack

- Unzip into `x/`. Note the update folder name (`_update_rodin_...`)
  and the files in it: always `update.she`, `image.app`,
  `snapshot_version.sh`; depending on the model and version also
  `image.recovbase`, `image.recovbase.sum`, `image.bin`, `image.logo`
  and `.md5` files.
- Decrypt with the line's cipher and key (other_models.md):
  AES-256-CBC, the key's bytes as the IV and, padded with zeros, as
  the key (`openssl aes-256-cbc -d -K <key hex + 32 zeros> -iv <key
  hex>`). `/app/crypto_key.dat` is inside the encrypted archive: it is
  a check afterward (`openssl aes-256-cbc -d -salt -k "" -md md5`),
  not a way to the key.
- The images are nested: a tar that holds a `.tar.bz2`. On Windows
  `tar` cannot unpack them as they are (links, device nodes, names
  with `:`): unpack regular files only and keep the full list with
  link targets (`untar.py`). Keep a file list of each archive.
- Sheet: folder name, cipher, key source, archive names and sizes, the
  firmware tag from `snapshot_version.sh` (read as text). `P`

### 2. Identity

- Firmware line and tag, `RODIN_SUB`, SoC and kernel version, the UPC
  kernel module (`upc.ko` or `upc_6270.ko`), device tree files in
  `/boot`, the motion program's file name. `P` `S`
- Which sibling is nearest. Compare md5 of every shared file (device
  trees, modules, scripts) with the siblings' copies: an equal md5 is
  the strongest `I` there is (the 2X's `mv6270-Prime-r2.dtb` is the
  1X's `mv6270-1X.dtb` byte for byte).

### 3. Model IDs and variants

Method and the lists so far: sindoh `docs/model_ids.md`.
- `engine_getMachineModel`: the list of IDs (TLI) and the 32-bit model
  code each gets. `C`
- Every `engine_if...` test and every place the model code's bits are
  tested: for each, what the program does differently. This is the
  list of variants (no heated bed, open filament, OEM brands, market).
- Sheet: ID table, the variant table (test, bits, effect), the default
  when an ID is unknown.

### 4. Boards and revisions

- Every place stock asks which board it is on:
  `/sys/kernel/board_name` in scripts (`update.sh`, `run.sh`,
  `pinconf*.sh`, `powerkeyd.sh`, `screen_pwroff.sh`,
  `recovery.check.sh`), `engine_checkBoardRevision`,
  `gp_boardRevision`, a board-select pin (the 3DWOX 1's driver boards),
  flags passed to the core programs ("FM-BRev"). `S` `C` `U`
- For each board: how stock detects it, and every difference that
  follows: pins, drivers and their set-up, storage, recovery path,
  device tree.
- Sheet: one row per board with its detection and its differences. A
  board that appears in a script but in no model's files is still
  listed.

### 5. Storage and boot

- Partitions (`mtdparts` or the eMMC layout), what is mounted where,
  free space where it can be read, the recovery set and what it
  restores. `S` `T` `P`
- The start-up chain: `inittab`, `rcS` and the `S??` scripts,
  `/etc/profile`, `run.sh`, what loads the UPC module and starts the
  motion program, the UI and the browser. `S`
- The USB hook: `media.connect`, `auto_update.sh`, the version gates it
  applies, when in the boot it runs. `S`
- What U-Boot's environment and scripts do (`uboot-env.bin` read as
  data, `uboot-env-amend.sh` read as text). Never written by us. A
  `uboot-env.bin` in a package can be the reference board's default
  that no script ever writes: check which script uses it.
- **Every one-way or boot-critical write in stock's scripts:** grep
  them all for `efuse`, `force_ro`, `fw_setenv`, `flash_erase`,
  `nandwrite`, `dd of=`, `mkfs`, and list each with its condition. The
  1X's `run.sh` and `update.sh` write a key to the SoC's fuses when
  `/proc/cpuinfo` does not show exactly four processors (found by the
  blind run; see the carry-over list).
- Sheet: the layout, the chain in order, where a hook of ours could
  live and what that would write, what must never be written.

### 6. Stock's guards: what a takeover must respect

Read `recovery.check.sh`, `recovery_watchdog.sh`, `powerkeyd` and its
scripts, and anything else that watches the stock programs. `S`
- What is watched, how often, and what happens when it is missing
  (stamps written, file checks, a recovery boot, `watchdog_reason`).
- What triggers a recovery from a card or the recovery partition.
- The power button line and the power-off line; what a shutdown does.
- The recovery root (`/recovery/...`) is not in an update package
  unless it carries a recovery image: what its scripts do is
  "Unknown" then.
- Record what this version's checks really do (the 1X's 2019 file
  check reacts to read errors only), and keep the stricter sibling
  rule anyway.
- Sheet: the list of "before stopping stock" rules for this board
  (the 2X's: sindoh `docs/2x.md`, "Stock's self-repair").

### 7. Kernel side

- Device tree: node list with addresses and status, compared with the
  sibling's (a small FDT parser; `1x_files/dt_nodes_1x.txt` is the
  form). Stepper blocks, UPC cores, PWM, ADC, sensor blocks, I2C,
  UARTs, SD and NAND hosts. `T`
- The UPC module's ioctls against the known ones (`kodis.py
  upc_ioctl`). `K`
- The stepper block's register layout (`dbg_print_reg` in the stepper
  module) against the two known layouts (DP200, and the 1X's, which is
  the DP200's moved up by 0x28). `K`
- Sheet: memory map table, register layout, what differs from the
  sibling. This decides which of our firmware builds fits.

### 8. The two motion-core programs

- Cut `io_ucode_data_*` and `fm_ucode_data_*` out of the motion
  program by symbol. Sizes and the hardware addresses in their literal
  pools. `C`
- **First compare their checksums with the known models'** ("The two
  layers" above). The same bytes: inherit, and the rest of this step
  is a check.
- Run each in the emulator and log every register access. The console
  lines it prints must match the real boot's ("IO Ready", "#FM-Rdy"):
  that shows the start-up path is the real one. `U` The probe needs
  the offset of the parameter table's checksum (`--sum=`; find it by
  logging the reads before the "TABLE Corrupted" halt) and it loads an
  all-zero table: the log is the **start-up path only**, not what the
  real tables or any command set.
- Diff the log against the sibling's, write for write.
- The enable command's bit-to-pin table, which engine is which axis,
  and every per-command behavior need the command probe, which does
  not exist yet for the 6270. Without it they go in "Unknown".
- Read out: PWM channels and their periods (heaters 1000, others 100
  on the 6270), ADC channels and control words, GPIO directions and
  start levels, the motor driver pin groups, the enable command's
  bit-to-pin table, the parameter table check.
- Sheet: the PWM, ADC and GPIO tables, the driver groups, every
  difference from the sibling.

### 9. The motion program's own pins

- `sindoh_engine_gpio.py` on `engine_initGPIO`, on each board branch
  from step 4, and on the factory jig routine (`engine_doJigJob`), which
  opens the lines the normal start does not. `C`
- The factory test goes on in unnamed functions after
  `engine_doJigJob`; its handles are local and the tool prints `?` for
  them. The pad names are strings right before each open ("E25",
  "C17"), and its command names say which motors and fans the model
  has. Pair them by hand.
- Cross-check with `pinconf*.sh`, which names the pins. Its
  commented-out lines can be an older pin plan that the program
  contradicts. `S`
- Sheet: GPIO, direction, the program's name for it, per board.

### 10. Motors and drivers

- Which stepper engine is which axis; step, direction and enable pins;
  which enable bits each routine switches (`StepperMotorHolding` masks);
  engines shared between two motors and the line that picks one (the
  2X's extruders and feeds). `C` `U`
- Direction and home direction per axis: the motion program gives the
  sign in its own frame (it sends signed counts); the direction bit
  itself is set in the FM program. `C`, and `U` once the command probe
  exists.
- Steps per mm: the constants and database values the program uses to
  turn mm into pulses (`parseGcode_G0_G1_calcPulse`). Cross-check with
  the homing code's messages, which print the distance in mm beside
  the pulse count it sends. `C` `D`
- Driver type per board and its set-up: pin-strapped microsteps, or
  the TMC register writes (`engine_motor_config`; sindoh
  `docs/tmc2224_setup.md`). Motor currents: the PWM reference and the
  per-printer offsets in the database. `C` `D`
- Sheet: one row per motor: engine, pins, direction, steps/mm,
  driver, current, home sensor, limits.

### 11. Sensors and switches

- For each input, two things from two layers: the **status bit** the
  motion program tests, with its name and which routines wait for it
  (`C`); and the **pin and level** behind that bit, which for the
  motion sensors are in the core programs (`U`, or "Unknown"). Home sensors, filament switches at the bay and at the
  extruder, filament motion pick-ups, the leveling sensor and its
  enable line, door and cover switches, fan lock inputs, the power
  button. `C` `U` `S`
- **Trip points and zones:** from the homing, parking and station
  routines, the distance each move travels after or before a signal,
  the back-off before homing and its length. A parked head that stands
  inside its home sensor's zone shows here as a fixed move off the
  sensor before the homing move. `C` `D`
- Sheet: the sensor table, and per axis the home position, the zone
  width and the back-off.

### 12. Heat, air, light and sound

- Thermistor lookup tables (`gen_thermistors.py`), compared value for
  value with the known ones; ADC channel and select per sensor. `C` `U`
- Heater PWM channel per heater; maximum power; temperature limits and
  the checks that end in an error (ranges, rise time). `C` `D`
- Fans: enable pin or PWM channel each, lock input, and the rules that
  switch them (which fan runs with which heater, the hot end fan's
  threshold, the power supply fan). `C`
- Lamp, beeper, speaker and how each is driven. `C` `S`
- Idle and start-up behavior: what stock heats or runs with nothing
  asked. `C`
- Sheet: one row per heater, sensor, fan and output.

### 13. The settings database: a lookup, not a copy

The update package does not carry `karas.db` (checked on the 7X and 2X
packages, 2026-11-29), and it does not have to. The database is on
every printer; neither our installer nor a portable start ever writes
it or its partition, so it is there whether the machine runs stock or
ours. So the intake does not collect database **values**. It writes
the **lookup**: which table, column and row holds each value our
system needs, and how to convert it. Our system reads the values from
the unit's own database when it runs there (owner's decision,
2026-11-29). `install/x1/x1_machine_cfg.sh` is the pattern; today it
covers the 1X's motor currents only.

- What stock reads: every `db_get_var` call in the motion program
  (`engine_loadDBValue` and the routines), and the queries in
  `UIManager` (no method yet for that stripped C++ program). For
  each: table, column, row, the program variable it loads into, unit
  and conversion (`dbcalls.py`). The row rule read from the 1X's
  program: `NO=4` for `CONF...` tables, `NO=1` for `INST_`, `MCONF_`
  and `HIST_` tables, a row per material or channel where the read is
  by row ID; confirm it in this model's code. `C`
- Which of those our system needs: each value in the draft config,
  the macros and the screen app that stock takes from the database
  gets a lookup row: our item, table, column, row, conversion, the
  range stock accepts, and what we do when the value is missing or
  out of range (keep the config's default and say so). `C`
- Mark each row *per printer* (Z offsets, nozzle offsets, leveling
  points, motor current offsets, cleaning gaps: calibrated at the
  factory or by the owner) or *per model* (lengths, speeds,
  temperatures: the same on every unit, but still read, not typed in).
- Schema check against the databases we hold: four, from three models
  (two DP200, the 1X, the 2X; local only). They share 49 tables; 16
  engine tables with 290 columns are in all four; the 1X adds
  `CONF_ENGINE_ACTIVELEVELING`, the 2X that and
  `CONF_ENGINE_GEAR_RATIO`. A column the new model's program reads
  that is in all four is very likely there under the same name; one
  that is in none is listed as "not seen in a database we hold". `D`
- Test the lookup against those four databases on the PC: it must
  return the values we already use on those printers.
- Tables with private content (serial numbers, network, accounts,
  history) are never read by the lookup and never printed.
- **The defaults:** the motion program creates them itself when
  `update.sh` runs it with `--run-initialize-db` (found by the blind
  run on the 1X: about 180 values written by `db_set_var` calls).
  Extract that list. It gives a rule for the marks above: a value with
  a program default is per model unless a calibration routine also
  writes it; a column with no default comes from the factory's
  database image and is per printer or per material.
- Sheet: the lookup table, the per-printer marks, the columns not seen
  in a database we hold.

### 14. Every routine, move by move

For each routine: the moves in order, each with axis, distance or
target, speed and acceleration, and every signal or temperature it
waits for; where the numbers come from (constant or database column);
what ends it early. Read with `elfcalls.py` for the outline, then a
reader that shows each call with its arguments (`calls.py`; `elfdis.py`
one instruction at a time is too slow for routines of 5 kB); on the
88PA6170 `fmseq.py` runs the FM commands with the real database
blocks. On the 6270 most of a move is an FM command sent by number:
the sheet needs a table of the command numbers used and what each one
is for, and speeds and accelerations stay "Unknown" until the command
probe exists. Forms to follow: sindoh
`docs/1x_stock_routines.md` and `2x_stock_routines.md`.

- Homing: order of axes, per axis the back-off, seek and second
  approach, speeds, where it ends; with two heads, which goes first.
- Limits and the frame: travel per axis, origin, where 0 is against
  the bed.
- Parking and the stations: where each head waits, how it reaches its
  bin and wiper and from which side.
- Nozzle cleaning and wipe; the bin's purge count and "empty bin".
- Tool change, and the second nozzle's X, Y and Z offsets (where they
  are stored and with which sign they are applied).
- Bed leveling: the probe (nozzle contact, a pin, a sensor), points,
  touches per point, tolerance, what it reports, wheel or automatic.
  Whether the points are on the print surface (on the 1X and 2X they
  are notches below it: leveling only).
- Z zero: how stock sets it and where it is stored.
- Load, unload, and any cartridge or latch handling: lengths, speeds,
  temperatures per material, the sensors waited for, the purge.
- Print start, pause, resume, cancel, end: what stock does around the
  file's own code.
- Power-off, and what happens on an error.
- Sheet: one table per routine.

### 15. Print files

- The G-code the parser handles (the list of codes), what each
  model-specific one does, the coordinate frame of a print file, the
  start and end code the slicer writes, the model name it expects in
  the file. `C`
- The example print files in the package (`/example`) show the start
  code, the header and the frame directly. `P`
- Sheet: the dialect, and what our macros and slicer profile must
  accept. Pattern: [1x_slicer_profiles.md](1x_slicer_profiles.md).

### 16. Screen, network and the rest

- Panel size and pixel format, touch controller, the stock app's pages
  (the list of screens, and which parts are switched off for this
  model: the 1X's stock app is the 2X's with parts commented out). `S`
- Camera device and server, Wi-Fi module and its scripts, Ethernet,
  the ports stock listens on. `S` `T`
- Cartridge and nozzle chips: which I2C bus each, read-only. `C`
- Sheet: what the screen app has to offer on this model, and the
  devices our start scripts must handle.

### 17. Carry-over checklist

Go through every rule a sibling on the same board or family taught us
and write for each: applies (and where in the draft config it is),
does not apply (with the reason), or unknown. Add to this list
whenever a machine teaches us something that the firmware would have
shown.

| Rule | First seen |
|---|---|
| A parked head stands inside its home sensor's zone: move off by the zone's width before homing | 1X, 2X |
| Z homes upward: no Z homing without the bed-empty answer | DP200, 1X, 2X |
| The power supply fan runs whenever a heater is on | 1X |
| Nozzle-contact points are notches below the print surface: leveling only, never Z zero or a mesh | 1X, 2X |
| A line that exists on one board must not be defined on another (GPIO 69) | 2X |
| Freeze stock's watcher before stopping any stock program; never leave `/` read-only while it runs; never write `watchdog_reason` | 1X, 2X |
| Stock's `run.sh` and `update.sh` write the SoC's fuses when the processor count is not 4: never let them run under a kernel, or with a CPU switched off, that shows another count | 1X (blind run 2026-11-29) |
| The one head of a one-head model can be head 2 of the two-head program (`X2`, `E2`, the `_NZ2` columns): check which index it uses | 1X |
| Stopping the stock app before Wi-Fi is up leaves the radio half set up | 3DWOX 1 |
| A start without the stock program leaves TMC drivers at power-on defaults: set them up ourselves | 3DWOX 1, 1X |
| With stock's driver settings the holding current is ignored (needs `pdn_disable`) | 2X |
| Shared step engines: one stepper in Klipper, enable lines switched by the tool change | 2X |
| Each head reaches its bin from its own wall side | 2X (owner) |
| Motor current offsets are per printer: read from the unit's database | 1X |
| Command and macro names with a digit in the middle cannot take parameters | Klipper |

### 18. What our side needs

From the sheet, list what has to exist for this model:
- **Firmware:** which build fits (memory map, stepper block layout,
  number of step engines, pin bases); what has to change in the fork.
- **Config:** the draft files (`klipper/config/<model>/`), written from
  the sheet with the source tag kept in comments for anything
  non-obvious; checked with `cfgcheck.py`, `cfglint.py` and Klipper's
  batch mode against the firmware's dictionary.
- **Per-printer file:** what the installer reads from the unit's
  database.
- **Installer and start scripts:** the model and board tests (the same
  ones stock makes), the hook, the takeover order, the storage target.
- **Screen app:** model detection and the pages this model needs.
- **Slicer profile.**
- **Docs:** see "What comes out".

## What comes out

1. **The model sheet**, public text: sindoh `docs/<model>.md` (the
   machine: identity, boards, storage, boot, pins, database) and
   `docs/<model>_stock_routines.md` (the routines). Every value with
   its source tag; an "Unknown" list; a "Differs from <sibling>" list.
2. **Local working files**, never published: `<model>_files/` with a
   `README.txt` saying what each file is (pattern:
   `2x_files/README.txt`): symbols, strings, disassembly, the two core
   programs and their emulator logs, database dumps of non-private
   tables.
3. **A draft config** in `klipper/config/<model>/`, marked untested.
4. **A port plan**, `docs/<model>_port_plan.md`: what carries over,
   what differs, the order of work, the owner-only steps.
5. **The mark** for the model, in the plan's status line and
   [STATUS.md](STATUS.md):
   - *derived*: everything above, from firmware only;
   - *surveyed*: the read-only survey stick
     ([sindoh-model-survey](https://github.com/catawalks/sindoh-model-survey))
     confirmed board, IDs and database values on a real unit;
   - *proven*: an owner ran the bring-up on a real unit.

## What is left for a machine

Short, and all of it the unit owner's call:
- **Our own code on that board:** our firmware replaces stock's core
  programs, and Klipper's homing, timing and heater control are not
  stock's. A first run tests our software.
- **Our reading mistakes.**
- **What no code describes:** noise, wear, a fault on one unit, the
  click size of a leveling wheel.
- **Klipper's own tuning:** PID, input shaping.
- **The unit's own values,** read from its database by the installer.

## Testing this procedure

Run it blind on a model whose answers we have, and compare.

1. **Pick the model:** the 2X (newest, least folded into older notes)
   or the 1X.
2. **Start a fresh session** with this page and the model's update
   package only. It may read the tools and the DP200-family pages. It
   must not read that model's pages, plans, configs or local files
   (for the 2X: sindoh `docs/2x.md`, `2x_stock_routines.md`,
   `prime_sd.md`, `docs/2x_port_plan.md`, `klipper/config/x2/`,
   `2x_files/`; and for a strict test the 1X's as well).
3. **It delivers** the model sheet and a draft config, with source
   tags and its "Unknown" list.
4. **Compare, item by item,** against what we know. Score each item:
   right, wrong, missing, or right where ours was wrong. The items to
   check at least: identity and boards; storage and the takeover
   rules; every pin in our config; motors (engine, direction,
   steps/mm, shared engines and their enable lines); every sensor and
   its polarity; home positions, zones and back-offs; heater and fan
   channels and the fan rules; thermistor tables; limits; each routine
   in the stock routines page; the second nozzle's offsets; the
   database's per-printer values.
5. **Every miss becomes a change to this page:** a step that was
   unclear, a source that was not named, a tool that is missing, or a
   new line in the carry-over checklist.

Known limits of the test: an update package has no database, so the
test compares the **lookup** (step 13), run against our backup of that
model's database, with the values we use; and the Drive's 1X package
is older than the firmware on the owner's 1X.

Order (owner, 2026-11-29): the 1X first, because it is the model we
know best, so a difference is most likely the procedure's fault. If
that matches, the 2X: does it find what we are still missing, and does
it agree with what we have.

### First run: the 1X, 2026-11-29

A fresh session, the package `ROD1X_190917_1` only, one sitting.
Output (local): `D:\DP200\backup\intake_test_1x\` (sheet, routines,
lookup, draft config, Unknown list, feedback on every step).

| Item | Result |
|---|---|
| Identity, model IDs, boards, storage, boot chain, guards | right; found the fuse write and the database's default code, which we had not |
| Steps per mm | right: X 80, Y 80.4, Z 2560, E 458.83, feed 220.2 (ours 220.35) |
| X home, soft limits | right: sensor at -17.85 mm, minimum -38.2, maximum 232.5 (our config, to the digit) |
| Y home | sensor trips 5.31 mm before the rest point, then a 5.5 mm move; ours has 5.5 as the endstop position: to be looked at |
| Z home | trips 3.1 mm above the program's zero, then 6.9 mm down; ours measured "runs on about 1.5 mm, then 7.24 mm down": to be looked at |
| Parked head in the sensor's zone | right, with stock's own move off (X 35 mm, Y 10, Z 10) |
| Driver type and register set-up | right (TMC2224, values as in our set-up page) |
| Database lookup | done for the motion program: 338 table and column pairs, the row rule, the defaults |
| Motor, sensor, heater, fan pins; ADC channels | **missing, all of them:** they are in the core programs' commands |
| Speeds and accelerations | missing, same reason |
| Routines | homing complete; leveling and cleaning outlined; about ten not reached |
| Thermistor tables | right (nozzle points compared) |

What it means: the page works for the motion program's layer and for
the system side, and one sitting is not enough for step 14. It does
not give a loadable config for a model whose core programs are new,
and it had claimed it would. The corrections are in the steps above.
The sibling's answers also leaked into the test through this page's
own examples, `other_models.md` and tool comments; the session listed
each and took no value from them.

## Gaps today

- **No command probe for the 88PA6270 core programs** (the `fmseq.py`
  of this SoC): load the real parameter table, built from the
  database defaults the motion program contains, send each command the
  motion program sends (the enable mask, the moves, the heater and fan
  commands) and log the register writes. This is the tool that turns
  an intake into a config with pins. Until it exists, pins come from a
  model with the same core programs or from a machine. First test for
  it: the 1X, whose pins we know.
- The cipher and key table sits in `other_models.md` among model
  facts; a blind run needs it on a page of its own. The carry-over
  list's "first seen" column and the examples in the steps give
  results away too: a blind copy of this page would leave them out.
- No md5 lists per model to compare shared files without the files
  (`oem_models/<model>/md5.txt`).

- No single extraction tool: the steps are run by hand with the tools
  above. The plan (PROJECTS #14) is to script them so that a model is
  one run.
- `x1_ucode_probe.py` and `sindoh_engine_gpio.py` were written for the
  88PA6270 programs; the 88PA6170 has its own (`fmprobe.py`,
  `pwmprobe.py`, `fmseq.py`). A third SoC (the 30X is unknown, and its
  update key too) needs a look before any step here applies.
- Routines are decoded by reading disassembly; there is no tool that
  turns a routine into a move list on the 6270 (on the 6170 `fmseq.py`
  does part of it).
- The database lookup (step 13) is not built: `x1_machine_cfg.sh`
  reads the 1X's motor currents and nothing else. One reader for all
  models, tested against the four databases we hold, is to be written.
- Where stock creates the database's defaults is not established; that
  matters only for a damaged database.
- The carry-over checklist is as complete as our memory of what the
  printers taught us; it grows with every model.
