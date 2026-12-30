# Taking in a model or board revision from its stock firmware

**Status (2026-11-30): run blind three times on the 1X, the third by
another model than the one that wrote it; corrected after each run.**
The tool changes and the notes at steps 14 and 15 of 2026-12-30
(`--heads`, `--moves` from the program, `sends.py`, `gcodes.py`,
`kodis.py --strings`) were tried on the PC on the four programs we
hold; no blind run has used them yet, and nothing in them was run on
a printer.
Project entry: [PROJECTS.md](../PROJECTS.md) #14.

**This page holds no model's answers.** It names sources, methods and
tools only. What the models we know turned out to be, the checksums,
the first-seen column of the carry-over list and the results of the
test runs are in [model_intake_results.md](model_intake_results.md).
A session doing a blind test must not open that page; anyone editing
this one keeps results out of it.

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

The firmware is two layers, and they hold different things.

- **The motion program** (the big ELF, with names) holds positions,
  distances in pulses, the order of every routine, the database
  values, the model and board tests, and the few GPIO lines it opens
  itself. It talks to the motors, heaters and fans by **command
  number** only.
- **The two core programs** (IO and FM) are in the update package
  too: they are two data blocks inside the motion program's file
  (`io_ucode_data_*`, `fm_ucode_data_*`), which the motion program
  loads into the SoC's two small cores at start. They have no names in
  them. They hold every motor pin, sensor pin and level, PWM and ADC
  channel, every speed and acceleration, and the safety limits.

Nothing is missing from the package. What limits us is our tools.
`x1_ucode_probe.py` runs a core program's **start-up** on the PC and
nothing after it. `x1_cmd_probe.py` (first version, 2026-11-29) sends
**commands** to the FM and IO programs in the emulator, the way the
motion program does, and logs what each one switches: the enable
command's bit-to-pin table, which stepper block each motor bit of a
move drives, the PWM channel of each fan number and of each heater,
the ADC input each heater's control reads, the input bit each homing
command watches, which input sets which bit of the status the
host reads, and the pulse rates of any move. Steps 8, 10, 11, 12 and 14
are finished only as far as the commands have been run or read. For
what the probe does not cover yet:

- Compare the core programs' checksums with those of the models we
  have on the bench (the list is in the results page; in a blind test
  the session reports its checksums and the comparison is made
  afterward). The same bytes: pins, channels and speeds are inherited
  (tag `I`, proof: the checksums).
- Other bytes: the intake delivers everything of the motion program's
  layer, and the pin tables, channels and speeds go in the "Unknown"
  list. A draft config without pins is then the honest result.
- All routines are still to be read in full (step 14): their order,
  distances, waits and database values are in the motion program and
  do not depend on the core programs. Only speeds and accelerations
  wait for the probe.

## What you start with

1. **The model's update packages**, every version that can be found
   (the newest, and the oldest, since board support was added over
   time). Sources: sindoh `docs/other_models.md`. The cipher and key per
   firmware line and the unpack commands:
   [sindoh: update_packages.md](https://github.com/catawalks/sindoh/blob/main/docs/update_packages.md)
   (a page with nothing else on it).
   Local copies: `D:\DP200\backup\oem_models\<model>\` with `dl/` (the
   zip), `x/` (unpacked), `dec/` (decrypted scripts and archives, with
   file lists), `app/` and `root/` (files pulled out).
2. **The sibling models' pages and files**, for comparison:
   the sindoh repository's `docs/` (one page per model, a stock
   routines page per model, `model_ids.md`, `tmc2224_setup.md`) and
   the local `<model>_files/` folders. In a blind test the brief says
   which of them are open.
3. **The tools** in `tools/` (table in [tools/README.md](../tools/README.md)):

   | Job | Tool |
   |---|---|
   | Disassemble functions of the motion program by name, with strings and symbols resolved | `elfdis.py`, `armdis.py` |
   | Outline of a function: its calls, strings and globals in order | `elfcalls.py` |
   | The GPIO lines the motion program opens | `sindoh_engine_gpio.py` |
   | Run a motion-core program's **start-up** in the emulator and log every register access (no commands: see "The two layers") | `x1_ucode_probe.py` (88PA6270), `fmprobe.py`, `pwmprobe.py`, `fmseq.py` (88PA6170) |
   | Disassemble a kernel module's functions | `kodis.py` |
   | Read the settings database | `dbdump.py`, `dbcols.py`, `stockparams.py` |
   | Thermistor tables from Sindoh's lookup tables | `gen_thermistors.py` |
   | Check a draft config: pin names, every macro compiles, Klipper's batch mode | `cfgcheck.py`, `cfglint.py`, `klippy_batch_check.sh` |
   | Our firmware in the emulator | `kemu.py`, `pemu.py` |

   Needs `pyelftools`, `capstone`, `unicorn`. The motion program keeps
   its dynamic symbol table, so functions and variables have names.

   **The readers written for the intake** are in
   [tools/intake/](../tools/intake/README.md): `untar.py`, `syms.py`,
   `cutsym.py`, `fn.py` (disassembly with strings and globals
   resolved), `calls.py` (a function as its calls with arguments),
   `args.py` (every call of a function in the program with its
   constants), `sends.py` (the command block a routine really builds,
   by running it), `gcodes.py` (the codes the print file parser
   knows), `callers.py`, `xref.py`, `dbcalls.py`, `dblookup.py`,
   `fdt.py`, and `run.py`, the wrapper for the tools one level up.
   The probes, `kodis.py`, `sends.py` and `gcodes.py` print their
   usage with `--help`; every reader has it in its first lines.
   Their README says how the three modules are found under
   `python -I`.

   Limits of the older tools:
   - `sindoh_engine_gpio.py` needs a listing made with
     `arm-linux-gnueabihf-objdump -d` (in the WSL Debian).
   - `elfdis.py` does not resolve strings in the 6270 motion program
     (position-independent code): use `fn.py`. `elfcalls.py` shows
     calls without their arguments: use `calls.py`. `stockparams.py`
     needs a decompiler snapshot and DP200 names: use `dbcalls.py`.
     `dbdump.py` and `dbcols.py` print whole tables, so not for
     private ones. `gen_thermistors.py` has the DP200's table sizes
     built in: check them against the new program's symbols.
   - `x1_cmd_probe.py` knows two chips: the 88PA6270 by default and
     the 88PA6170 with `--soc=6170` (both core programs; enable lines
     there are bits of the stepper blocks, and the inputs are the
     local words at 0x1658 and 0x165c, so `--scan` and `--status-map`
     take those addresses: `--inputs=0x0800165c,0x08001658`). It reads
     the command block's place from the motion program by itself.
   - The readers in `tools/intake` read both code styles of the
     motion programs (addresses through a table on the 88PA6270,
     absolute on the 88PA6170) and tell them apart themselves.

## Steps

Each step says what to read, how, and what goes into the sheet. Do them
in order: later steps lean on earlier ones.

### 1. Unpack

- Unzip into `x/`. Note the update folder name (`_update_rodin_...`)
  and the files in it: always `update.she`, `image.app`,
  `snapshot_version.sh`; depending on the model and version also
  `image.recovbase`, `image.recovbase.sum`, `image.bin`, `image.logo`
  and `.md5` files.
- Decrypt with the line's cipher and key (update_packages.md):
  AES-256-CBC, the key's bytes as the IV and, padded with zeros, as
  the key (`openssl aes-256-cbc -d -K <key hex + 32 zeros> -iv <key
  hex>`). `/app/crypto_key.dat` is inside the encrypted archive: it is
  a check afterward (`openssl aes-256-cbc -d -salt -k "" -md md5`),
  not a way to the key.
- `image.recovbase`, where present, is a complete base root file
  system: the kernel modules (the stepper module of step 7 among
  them), `/boot` with the device trees of several boards. It is not
  the recovery partition's scripts.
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
  the strongest `I` there is. (There are no md5 lists per model yet:
  see "Gaps today".)

When no sibling on the same chip is among the inputs, say so and
skip the md5 comparison; do not take one from a hint.

### 3. Model IDs and variants

Method and the lists so far: sindoh `docs/model_ids.md`.
- `engine_getMachineModel`: the list of IDs (TLI) and the 32-bit model
  code each gets (the codes are constants stored to locals: read them
  with `fn.py`, `calls.py` does not show them). `C`
- Start the variant list with `fieldtst.py ENGINE.elf
  machine_Constraints` and `args.py ... --tst=` on the family bits.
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
  `gp_boardRevision`, a board-select pin,
  flags passed to the core programs ("FM-BRev"). `S` `C` `U`
- Model logic also sits in functions and strings that carry a
  model's name, and in heads or carriages that only have stubs.
  Record what the program does with an **unknown** machine ID (it
  may fall back to another model's code): our installer must never
  rely on that default.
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
  `nandwrite`, `dd of=`, `mkfs`, `mke2fs`, `luksFormat`, `rkek`, `devmem`,
  and list each with its condition
  (what must be true for the write to happen).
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
- Record what this version's checks really do, and keep a stricter
  sibling rule anyway.
- Sheet: the list of "before stopping stock" rules for this board.

### 7. Kernel side

- Device tree: node list with addresses and status, compared with the
  sibling's (`dtsum.py DTB nodes`: one line per node with address,
  status and pin group; `fdt.py` prints the whole tree). Stepper blocks, UPC cores, PWM, ADC, sensor blocks, I2C,
  UARTs, SD and NAND hosts. `T`
- The UPC module's ioctls against the known ones (`kodis.py
  upc_ioctl`; `--strings` adds the text each line loads, and
  `kodis.py MODULE --strings` alone lists the module's strings). `K`
- The stepper block's register layout (`kodis.py ...
  dbg_print_reg --strings` on the stepper module: name and offset of
  each register side by side) against the known layouts (sindoh
  `docs/`, the stepper block sections of the model pages; in a blind
  test: report the layout, the comparison is made afterward). `K`
- **Pin groups to GPIO numbers:** the device tree's `pinmux_*_pins`
  groups list pin-mux offsets. Stock's `pinconf.sh` holds the rule
  from GPIO number to offset (`gettargetaddr`: the letter and number
  of a pad, the offset, and the two steps in it); read it there for
  this model and turn every group into GPIO numbers
  (`dtsum.py DTB pins`). **The pin script overrides the tree at
  boot:** read which pads it really puts on each function (it may use
  pairs only, and pads the tree does not list). The tree and the
  script together give the step and direction pads of each stepper
  block and the pads of the sensor, PWM and ADC groups; which of a
  pair is step and which direction may stay "Unknown". `S` `T`
- The stepper module is in the base root (`image.recovbase`,
  `lib/modules/<version>/extra/`), not in the app archive.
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
  the offset of the parameter table's checksum (`--sum=`; run it with
  `--find-sum` first, which lists the shared-memory reads before the
  "TABLE Corrupted" halt) and it loads an all-zero table: the log is the **start-up path only**, not what the
  real tables or any command set.
- Diff the log against the sibling's, write for write.
- **Commands, FM program** (`x1_cmd_probe.py ENGINE.elf`, `U`):
  - First read from the motion program what the probe needs (it
    differs between models that otherwise look the same): the
    preload layout (`upc_driver_init`: each table's offset, symbol and
    size, and where the checksum goes), the command block's offset
    and size (`upc_start_new`: the first ioctl's argument and the
    write's length), and the number of the enable command
    (`StepperMotorHolding`) and of the moves (`StepperRelativeMove*`,
    `StepperHome*`), with the block fields each one sets. Give the
    probe a layout file if they differ from its defaults.
  - **Block fields** of a command: `blk.py ELF FUNC...` prints what a
    sending function stores into its FM block (`ioblk.py` for the IO
    block). Then check what `upc_start_new` writes over: it stores the
    command number into the block's first word after the caller has
    filled it, so fields that share that word are lost.
  - **The status the host reads:** find where `receive_UPC_status`
    reads from (DTCM offset and length); a DTCM offset the probe
    prints, minus that offset, is the field of `machine_status`.
    `fieldtst.py ELF machine_status` lists which routine tests which
    mask: that names the bits.
  - `--enable-table`: the enable command with one mask bit at a time
    gives bit to GPIO. Note the level: which way a set bit drives the
    line, and what the command does to the other enable lines. That
    decides the `!` in a config.
  - `--moves`: a move with one motor bit at a time gives motor bit to
    stepper block. The blocks are the ones the program's own
    `StepperRelativeMove<axis>` routines build (the probe runs them in
    an emulator), so each line names the motor, and a carriage field
    gets a line per value. The head of an extruder move comes from a
    global of the program, so only head 1's line is shown; run the
    other head's block by number (`blk.py` shows both values). A line
    marked "no routine of its own" is a bit no such routine sends: its
    fields are a guess, so read nothing into it when nothing moves.
    The step and direction pads of a stepper block come from the
    device tree's pin groups (step 7).
  - `sends.py ENGINE.elf ROUTINE,ARG...` prints the block any routine
    sends for given arguments. Use it to check a `blk.py` reading with
    branches or masks in it. The database values are 0 there, so a
    routine that checks a limit first may send nothing.
  - **A core program that works from its main loop:** the probe says
    "main loop: head at ..." at the start when a program queues its
    commands in the interrupt and runs them from the loop, and then
    runs the loop after each command. "start-up not finished" means it
    stands in a wait before that, on a sensor that reads wrong in the
    emulator for one, and then refuses commands: the console text at
    the start names it; turn the check off or give it its value
    (`--pre`, `--sense`, `--adc-set`) and run again. If it says
    nothing and every command ends in "still running" at nearly the
    same address, look at what the program does when idle before
    trusting any run.
  - Any other command by number shows its stepper block writes and the
    registers it keeps reading. For each move it prints the pulses,
    the direction bit and the pulse rate at the start, the fastest
    point and the end (clock / (2 x period x divider); the clock is
    in the results page with its check against measured speeds).
  - `--survey`: every command number with an empty block, each from a
    clean state. One line per command that does anything: the first
    map of a new program. Commands that need a field (a carriage, an
    index) show nothing or a console complaint until it is given.
  - `--currents`: the motor current command, one offset at a time,
    gives offset byte to PWM channel and the offset-to-duty rule.
  - The table of command numbers and the function that sends each
    (`args.py ENGINE.elf upc_start upc_start_new`) goes in the sheet;
    the same tool lists every constant a function is called with
    (every enable mask, every fan number and percent), which tells
    which probe findings the model's program really uses.
- **Commands, IO program** (`x1_cmd_probe.py ENGINE.elf --io ...`,
  `U`). Read first, from the motion program: the IO block's offset and
  size (the function that sends it: an `ioctl` with the offset, a
  write, a second `ioctl`), and the command numbers and fields of the
  fan command (`mech_fan_control_config`), the heater targets
  (`mech_extruder_target_config*`, `mech_build_plate_target_config*`)
  and full-on commands.
  - `--fans`: each fan number at 100 % and 0 gives fan number to PWM
    channel. Which fan a number is comes from the motion program
    (who calls the fan command with it, and when).
  - `--heaters`: the full-on and off commands per heater index give
    heater to PWM channel.
  - `--adc`: with a target set, one ADC input at a time is made to
    read "too hot" or "open"; the input that changes a heater's PWM
    writes is that heater's sensor.
  - Thermistor tables' base: the IO program's temperature display
    command (the one the motion program sends from its "temp show"
    function; `ioblk.py` gives its fields) prints the temperature it
    computes. Run it at two ADC levels (`--adc-level`), find both
    temperatures in the motion program's table: that gives table
    index as a function of the ADC value. For a sensor that command
    does not print, bisect an always-on limit (`--adc-level` stepped
    until its error appears); that leaves the base to within one
    step. The limit messages alone only fire at the table's ends.
  - PWM channel n is the register block at 0xf9304100 + 0x100 n on
    both chips (the device tree's `dec-pwmN`).
  - Heater full-on and full-off commands: read their numbers from the
    motion program's full-on and full-off functions and run them by
    number; `--heaters` assumes one program's numbers.
  - `--axis-moves` runs each one-axis move routine's own command with
    every field it sets, a carriage select too (any program): axis to
    stepper block. A routine that sends nothing (a `(UPC_FAULT)` stub)
    is left out and named.
  - Homing on a model with two carriages: take every field `blk.py`
    or `sends.py` prints for each homing function and run its command
    with them (`--seq`).
  - A board flag in the preload (`machine_Constraints`) can pick the
    pins: put each value in with `--pre` and diff the runs.
  - Fans that the motion program's fan function switches as its own
    GPIO lines never reach the IO program: read that function's
    switch first, then run `--io --fans` for the rest.
  - `-q` keeps the IO program's repeated control writes out of the
    output.
  - Temperature limits: drive every input out of range
    (`--adc-level` low and high, `--tick=60`) with a target set; the
    program prints an error number with the reading and the limit.
  - A sensor input that changes nothing when it reads wrong is one
    stock does not use (`--adc-set`).
  - The IO program does its control in interrupts of its own; the
    probe runs them after a command (`--tick`). It needs a sane
    reading on the ADC inputs or the program ends in a temperature
    error (`--adc-level`).
  - PWM channels are counted from 0 here, as the register blocks are;
    our Klipper pin names count from 1 (`pwm5` is channel 4).
- **Inputs** (`U`):
  - `--scan=0x080016e8 CMD ...` on the homing commands (long move and
    find-home per axis; the X commands take the carriage in a block
    field, read it from `StepperHomeX*`): the bit of the UPC input
    register each one watches, and the sense (a long move that ends
    early with the bit set is "set = at home").
  - `--status-map=CMD` with the status command's number (the one
    whose handler reads the input register bit by bit; on a new
    program find it by running each command with this option): every
    input bit and GPIO line that sets a bit of the status word the
    motion program reads. That ties the motion program's names for
    the status bits (step 11) to inputs.
  - A bit of the UPC input register is a pad of the SoC; the bit to
    pad rule is a property of the 88PA6270 and is in the results page
    with the points that prove it. In a blind test, report bits.
- Each ramp is printed with its length, time and average
  acceleration. Stock's ramps are not straight lines: give the three
  figures, not one fitted number.
- Moves whose parameters come from blocks and tables the motion
  program fills at run time (the filament sequences) are run in step
  14 with those blocks built on the PC. What the probe still cannot
  do goes in "Unknown": inputs that only the stepper hardware or the
  motion program watches (found by other steps, or not at all).
- **Names from the factory test:** the motion program's factory
  routine takes commands by name (home sensors, encoders, fans,
  pressure release, the motor list per model). Those strings are a
  naming source for inputs and outputs the probe shows without one.
- **Tie loose ends to stock's own sensor check page:** the screen
  app's service pages list every sensor by name, and the motion
  program packs the status bits for that page in a fixed order. An
  input the probe shows with no name can often be named by
  elimination there. Say when a name is by elimination.
- Read out: PWM channels and their periods (heaters 1000, others 100
  on the 6270), ADC channels and control words, GPIO directions and
  start levels, the motor driver pin groups, the enable command's
  bit-to-pin table, the parameter table check.
- Sheet: the PWM, ADC and GPIO tables, the driver groups, every
  difference from the sibling.

### 9. The motion program's own pins

- `calls.py ELF engine_initGPIO` prints every `gpio_open` with the
  handle's name, bank, bit and direction (GPIO number = 32 x bank +
  bit, bank 0 = A); no objdump listing is needed. The older way:
- `sindoh_engine_gpio.py` on `engine_initGPIO`, on each board branch
  from step 4, and on the factory jig routine (`engine_doJigJob`), which
  opens the lines the normal start does not. `C`
- The factory test goes on in unnamed functions after
  `engine_doJigJob`; its handles are local and the tool prints `?` for
  them. The pad names are strings right before each open ("E25",
  "C17"), and its command names say which motors and fans the model
  has. Pair them by hand.
- **The motion program's own PWM outputs:** `pwm_local_init` builds a
  table with one `pwm_config_construct(channel, ...)` per name
  (`pwm_by_name` strings such as the lamp's and the beeper's); who
  uses a name shows what it is (`SetLamp`, the beep thread). `C`
- Cross-check with `pinconf*.sh`, which names the pins. Its
  commented-out lines can be an older pin plan that the program
  contradicts. `S`
- Sheet: GPIO, direction, the program's name for it, per board.

### 10. Motors and drivers

- Which stepper engine is which axis; step, direction and enable pins;
  which enable bits each routine switches (`StepperMotorHolding` masks);
  engines shared between two motors and the line that picks one.
  `C` `U`
- Direction and home direction per axis: the motion program gives the
  sign in its own frame (it sends signed counts); the direction bit
  itself is set in the FM program. `C`, and `U` once the command probe
  exists.
- Steps per mm: the constants and database values the program uses to
  turn mm into pulses (`parseGcode_G0_G1_calcPulse`; it is a C++ method, so search the
  symbols for the name inside a longer one). Cross-check with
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
- The leveling probe's input: `--scan` on the commands the Z offset
  functions send (`StepperGetZOffset` and the like): the bit whose
  change ends them.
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
- Fan names: from the messages of the scheduler and of the function
  that sets the fans at print start; list every fan number with who
  sends it (`args.py`), and say when a fan line is opened but no
  routine ever sends its number.
- Sheet: one row per heater, sensor, fan and output.

**When each fan runs** is in the motion program, not in a core
program. `tools/intake/sites.py ENGINE.elf FAN_FUNCTION` lists every
call of the fan function with the outline lines before it: the fan
number, the value (a constant or a database column), the compare it
sits under and the message printed with it. Sort the calls into:
start-up, each print state (the state messages name them), load and
unload, leveling, idle, pause and resume, emergency stop; leave the
factory test routines out. The timed switch-offs: the routine that
queues a task by name holds one delay per name (a constant or a
database column), the one-second thread holds what each task does and
the guard it checks first. Read both with `calls.py -b` and `fn.py`.
Values that are columns: take them from the database lookup (step
13), per material where the column is in the material table.

### 13. The settings database: a lookup, not a copy

An update package does not carry `karas.db`, and it does not have to. The database is on
every printer; neither our installer nor a portable start ever writes
it or its partition, so it is there whether the machine runs stock or
ours. So the intake does not collect database **values**. It writes
the **lookup**: which table, column and row holds each value our
system needs, and how to convert it. Our system reads the values from
the unit's own database when it runs there (owner's decision,
2026-11-29). The pattern is a small script on the printer that reads the columns
and writes a config file (`install/` has one; in a blind test it is
off limits and not needed).

- What stock reads: every `db_get_var` call in the motion program
  (`engine_loadDBValue` and the routines), and the queries in
  `UIManager` (no method yet for that stripped C++ program). For
  each: table, column, row, the program variable it loads into, unit
  and conversion (`dbcalls.py`). **The row:** each table family
  has its own rule (a fixed `NO`, or a row per material or channel
  where the read is by row ID). Read it from this model's `db_get_var`
  code per family; never assume one row number for all tables. `C`
- Which of those our system needs: each value in the draft config,
  the macros and the screen app that stock takes from the database
  gets a lookup row: our item, table, column, row, conversion, the
  range stock accepts, and what we do when the value is missing or
  out of range (keep the config's default and say so). `C`
- Mark each row *per printer* (Z offsets, nozzle offsets, leveling
  points, motor current offsets, cleaning gaps: calibrated at the
  factory or by the owner) or *per model* (lengths, speeds,
  temperatures: the same on every unit, but still read, not typed in).
- Schema check against the databases we hold (local only; which
  ones, and what they share, is in the results page): a column the
  new model's program reads that is in all of them is very likely
  there under the same name; one that is in none is listed as "not
  seen in a database we hold". In a blind test the session delivers
  its column list and the check is made afterward. `D`
- Test the lookup against those databases on the PC: it must
  return the values we already use on those printers.
- Tables with private content (serial numbers, network, accounts,
  history) are never read by the lookup and never printed.
- **The defaults have three writers.** (1) The SQL text embedded in
  the motion program creates every table and row, by database
  version (`db_initialize`; `sqldefaults.py` runs the text on the
  PC). (2) An engine reset sets the model's own row with `db_set_var`
  calls: look in `engine_loadDBValue` for the function called when
  the stored engine version or machine type differs from the running
  program's (a "DB Reset" message); it can be an unnamed function,
  given to `dbcalls.py` as `0xADDR:SIZE`. It runs at the first start
  after an update, not in the update script. (3) A writer for the
  material table on the cartridge or open-material switch. A value
  is the model's default only after (1) and (2). **Per printer** is
  then a reading, not a judgment: a column the program reads and the
  reset never writes. The row rule itself is in `db_get_var` (by
  table name prefix).
- **The defaults (the second layer):** the motion program creates them itself when
  an update script runs it with an initialize option (look for the
  option in `update.sh` and for the `db_set_var` calls behind it).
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
one instruction at a time is too slow for routines of 5 kB). On both
chips most of a move is an FM command sent by number:
the sheet needs a table of the command numbers used and what each one
is for, and speeds and accelerations stay "Unknown" until the command
probe exists. Form: one table per routine, a row per move (axis,
distance or target, command number, what it waits for, source).

**Outline every unnamed function a routine calls** (`calls.py` and
`fn.py` take `0xADDR:SIZE`; the size is the distance to the next
symbol in `syms.py`'s list). The model-specific steps are often
there, and "(SKIP_FOR_...)" strings inside them carry their real
names. Arguments beyond the fourth are on the stack: read them with
`fn.py` around the call. The program's messages give the intent and
often the mm value of a pulse count. Also to be covered: the object
question before Z homing, the Z offset screen, nozzle change, bin
emptying, pipe emptying, feed recovery, the one-second scheduler.

Order, so that every run covers the same core first: homing,
stations and parking, cleaning, leveling, load, unload, print flow,
errors. The main loop and the printing thread are several sittings on
their own. Add the start-up heater test and what the end of a print
does with Z.

**Effort: plan at least two sittings.** The one that does steps 1 to
13 only gets a start on this step, which is the largest by far: about
80 routines and close to 9,000 lines of `calls.py -b` output on the
program where it was counted, 40 % of them the main loop and the
printing thread. What the runs that took it to the end reached:

| Sitting | Reached |
|---|---|
| The first, shared with steps 1 to 13 | homing, plus either the FM program's filament sequences or the stations, cleaning, leveling and parts of load, unload and print flow, not both; about 20 routines in a move table at best |
| The second, this step only | nearly every other routine; a handful left over, some of them in part |

- Do the core first, in the order above, and write each table as it is
  read: a session that stops then leaves finished routines and a list
  of "not reached", not outlines.
- The filament sequences are a job of their own: each head's counters,
  switch lines and mask take a few probe runs each. Start them with
  the parameter blocks and ramp tables built (below), not before.
- For the two long threads, do not read from the top. List their calls
  once (`calls.py`), then search the list for the state messages
  (pause, resume, finish, cancel) and the `Stepper...Move` calls: that
  gave every move of the print flow in one pass.
- When time is short, leave the page list of step 16 for last, never a
  **(must)** line of the coverage list.

- Homing: order of axes, per axis the back-off, seek and second
  approach, speeds, where it ends; with two heads, which goes first.
- Read the test in front of each `(SKIP_FOR_...)` and `(UPC_FAULT)`
  string: they mark what this model leaves out (an absent head).
- Limits and the frame: travel per axis, origin, where 0 is against
  the bed. **Which side is which is a rule, not a reading** (owner,
  2026-11-29): X 0, Y 0 is the front left corner, the industry's
  convention, on every Sindoh model. Tag it `I` with that rule; a
  sign that contradicts it in the routines is a finding to report,
  not a reason to drop the rule.
- Parking and the stations: where each head waits, how it reaches its
  bin and wiper and from which side.
- Nozzle cleaning and wipe; the bin's purge count and "empty bin".
- Tool change, and the second nozzle's X, Y and Z offsets (where they
  are stored and with which sign they are applied).
- Bed leveling: the probe (nozzle contact, a pin, a sensor), points,
  touches per point, tolerance, what it reports, wheel or automatic.
  Whether the points are on the print surface or below it (from
  the Z each touch is expected at).
- Z zero: how stock sets it and where it is stored.
- Load, unload, and any cartridge or latch handling: lengths, speeds,
  temperatures per material, the sensors waited for, the purge.
- Print start, pause, resume, cancel, end: what stock does around the
  file's own code.
- Power-off, and what happens on an error.
- Sheet: one table per routine.

**The filament sequences inside the FM program** (load, unload, pipe
cleaning) are commands like any other, but they only run as on the
printer when the probe holds what the motion program puts into the
shared memory first. Build that on the PC, then run the commands:

1. Parameter blocks: `tools/intake/paramblk.py ENGINE.elf DATABASE
   --out=param.txt`. It finds every routine that writes a block (place
   and size), the global each caller passes, and the database column
   the loader stores at each offset, one value or one per material
   row. DATABASE is a unit's file or the text from `sqldefaults.py`.
   Its list is also the map of the shared memory (command blocks,
   status block). Add the blocks the driver set-up copies from a
   global with `--global=SYMBOL@OFFSET:SIZE` (the machine settings). A block it reports as "not built" is filled by a
   routine: read that routine.
2. Ramp tables: tables the driver set-up copies from symbols that
   hold no data in the file are computed at start-up. Find the
   routine that fills them (`fieldtst.py ENGINE.elf SYMBOL` shows the
   writer) and run it: `tools/intake/runfn.py ENGINE.elf ROUTINE
   --dump=SYMBOL@OFFSET,... --out=ramps.txt`, the offsets from the
   layout. Read the routine too: its formula gives the clock constant
   and the distance per pulse of each motor.
3. The command numbers: `blk.py` on the motion program's filament
   routines. What the caller sends before (the enable mask of the
   motors it holds, the material's row number): `calls.py` on the
   callers. The FM program picks its sensor lines and the
   head by that mask, so a run without the enable command reads no
   sensor. Take the mask from the routine that adds the extruder and
   feed motor bits for a head, never from a guess, and follow it
   through the holding function, which clears and maps bits of its
   own before it sends: the mask the core program receives is the
   one after that. Run every filament command once per head with
   that head's mask (a one-head model can be head 2 of the program),
   and report which head the core program printed.
   `x1_cmd_probe.py ENGINE.elf --heads CMD...` does both: it runs the
   program's own holding routines for each head, prints the mask asked
   for and the mask sent, and runs the commands with each; where the
   two differ it runs both, so report both. The "enable command" line
   shows what the mask switched; "cannot accept" there means the runs
   under it had no mask. The tool says so when the enable
   command goes to the IO program: the FM program then cannot take the
   head from it. A program without the per-head routine needs the masks
   by hand (`--heads=MASK,...`).
4. Run: `x1_cmd_probe.py ENGINE.elf --heads CMD
   --pre=ramps.txt --mem=param.txt --poke=OFFSET=ROW,... --seq`.
   `--seq` lists console lines, moves and switched lines in order.
   `--memreads` names the counter words; they come per head (one
   pair per head in the status block). A stage that waits for a
   counter another core keeps (the filament
   encoders in the status block) needs `--countup=ADDRESS=N`; a
   sensor that trips on the way, `--sense=` for its resting level and
   `--after=REGISTER=N=VALUE`. Where a stage does not end and no
   register is polled, `--memreads` lists the shared-memory words
   the command keeps reading: the counter is one of them. An
   encoder runs backward in an unload (`--countup=ADDRESS=-N`) and
   stops when the filament has left it (`=-N:MAX`); a pick-up on an
   input line pulses (`--toggle`). Run each command at least twice: with
   nothing tripping (every stage then ends in its own error message
   after its pulse limit, which names the stage's limit and sensor)
   and with the inputs stepped so it runs through.
5. Per stage, record: motor, direction, pulses or the limit, speed,
   the input that ends it, the error number if it does not. The
   level registers the run polls are the filament sensor lines.

### 15. Print files

- The G-code the parser handles, what each model-specific code does,
  the coordinate frame of a print file, the start and end code the
  slicer writes, the model name it expects in the file. `C`
- **The parser's code list:** `gcodes.py ENGINE.elf EXAMPLE.gcode...`.
  `parsedDataC::parseGcode` calls one function per code
  (`parseGcode_M104` and so on); the tool follows its compares for
  every letter and number, because the function names alone are not
  the list: one function can serve a second code whose number is in no
  name. With the package's example print files it also counts their
  codes and marks the ones this parser does not know: it has only an
  "Unsupported" message for them, so either something takes the line
  before the parser sees it or nothing does; say which, or put it
  under "Unknown". What a code does: `calls.py` on its function, first
  for every code that is not in the common G-code dialect.
- The model limits (print area) can sit in the parser's
  `parsedData::initialize`, a method: search the symbols for the name.
- The comment lines of the file are parsed too: the `parseComment_...`
  callees of the same function name each header field stock reads
  (materials, dimensions, the machine the file is for).
- The example print files in the package (`/example`) show the start
  code, the header and the frame directly. `P`
- Sheet: the code list with one line per code (what it does, or
  "standard"), the codes of the example files the parser does not
  know, the header fields, and what our macros and slicer profile must
  accept.

### 16. Screen, network and the rest

- Panel size and pixel format, touch controller, the stock app's pages
  (the list of screens: the `SVN_GUI` HTML files and the router
  states in its JavaScript; and which parts are switched off for this
  model). `tools/intake/pages.py SVN_GUI` lists the pages, where each
  button leads and, with `--calls`, the functions a page's buttons
  call; the pages it reports as shown only by the scripts are the
  ones the motion program's messages bring up. `S`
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

In a blind test these rules are leads to check, not answers: say
for each what this model's firmware shows, also when it shows the
opposite.

| Rule |
|---|
| A parked head stands inside its home sensor's zone: move off by the zone's width before homing |
| Z homes upward: no Z homing without the bed-empty answer |
| The power supply fan runs whenever a heater is on |
| Nozzle-contact points are notches below the print surface: leveling only, never Z zero or a mesh |
| A line that exists on one board must not be defined on another |
| Freeze stock's watcher before stopping any stock program; never leave `/` read-only while it runs; never write `watchdog_reason` |
| Stock's `run.sh` and `update.sh` write the SoC's fuses when the processor count is not 4: never let them run under a kernel, or with a CPU switched off, that shows another count |
| The one head of a one-head model can be head 2 of the two-head program (`X2`, `E2`, the `_NZ2` columns): check which index it uses |
| Stopping the stock app before Wi-Fi is up leaves the radio half set up |
| A start without the stock program leaves TMC drivers at power-on defaults: set them up ourselves |
| Stock's driver settings differ per model (one sets `pdn_disable` and a holding current, another does not, and there the holding current is ignored): read the register writes for this model |
| Shared step engines: one stepper in Klipper, enable lines switched by the tool change |
| Each head reaches its bin from its own wall side |
| Motor current offsets are read from the unit's database, whether the model's reset writes them or not |
| Command and macro names with a digit in the middle cannot take parameters |
| Fields a caller stores in the first word of an FM block are lost: the command number is written over them |
| A `(UPC_FAULT)` stub in place of a function marks a head this model does not have |
| Two carriages have an engine each; the carriage is picked by a block field of the move, not by a motor bit |
| One flag in the preload can pick the board revision's pins in the core programs: run the probe once per value |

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
   `README.txt` saying what each file is: symbols, strings, disassembly, the two core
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

## Coverage list: when a model is done

A blind run can only be scored against a machine we own. For a model
we do not own, completeness is judged against this fixed list instead:
every line must end as a value with its source tag, or as "Unknown"
with what was tried. A line left blank means the run is not finished.
An "Unknown" in a line marked **(must)** stops the model from going to
a tester; the others become the tester's checklist.

| # | Item | |
|---|---|---|
| 1 | Package: line, cipher and key, firmware version, board names | (must) |
| 2 | Storage, boot, stock's guards and one-way writes (fuses, watcher, write protect) | (must) |
| 3 | Core programs: checksums, preload layout, block places, shared memory map | (must) |
| 4 | Every motor: stepper block, enable line and its mask bit, direction for a positive move, steps per mm | (must) |
| 5 | Shared step engines and the enable lines that pick the head; every carriage's own engine and block field | (must) |
| 6 | Motor drivers: chip, bus, select lines, and **every register value stock writes per motor** (GCONF, IHOLD_IRUN, CHOPCONF if written, PWMCONF, TPWMTHRS), with which motor gets which | (must) |
| 7 | Motor current outputs: channel per motor, offsets, which offsets cannot arrive | (must) |
| 8 | Every home input, its sense, the homing sequence, the home position in the frame, travel limits | (must) |
| 9 | Every heater: output, period, temperature input, table and base, limits | (must) |
| 10 | Every fan output and fan rule; the power supply fan's rule | (must) |
| 11 | Filament switches and pick-ups: input, sense, which head | (must) |
| 12 | Leveling probe: input, sense, supply line; points; whether they are on the print surface | (must) |
| 13 | Board revisions: what each changes (pins, flags), how the program tells them apart | (must) |
| 14 | Database lookup: every column, its row rule, per model or per printer | (must) |
| 15 | Filament sequences per head: stages, limits, inputs and counters, errors | |
| 16 | Tool change and the second nozzle's offsets with their signs | (must) on two-head models |
| 17 | Timed switch-offs and their delays | |
| 18 | Lamp, beeper, speaker, latch, clutch and other outputs | |
| 19 | Screen: size, orientation, input; what our screen app needs for it | (must) |
| 20 | Every routine of step 14 read or listed "not reached" | |

Two blind runs on the same model, by different sessions, that agree on
every **(must)** line are the confidence we can have without the
machine. Where they disagree, a third run or the readers decide, never
a guess. What still differs from the real machine then is the list in
"What is left for a machine" below: our software, our reading
mistakes, what no code describes.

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

Run it blind on a model whose answers we have, and compare. The runs
so far and their results: [model_intake_results.md](model_intake_results.md).

1. **Start a fresh session** with this page and the model's update
   package only. (The runs' working folders, `intake_*`, are local on
   the dev PC under `D:\DP200\backup\intake_runs\`.) Its brief (the first run's is the pattern, local:
   `intake_test_1x/BRIEF.md`; the newest, for the third run:
   `intake_test_1x_v3/BRIEF.md`) lists what is open and what is off
   limits: that model's and its nearest siblings' pages, plans,
   configs, install scripts and local files, our earlier unpack of the
   package, the results page, TODO, PROJECTS, STATUS and the history.
2. **Hints it cannot avoid** (its memory index, a tool's comments or
   defaults, a README): it takes no value from them, tags nothing with
   them, and lists each one it saw in its feedback.
3. **No printer, no commits, writes only in its own folder.**
4. **It delivers** the model sheet, the routines, the database
   lookup, a draft config, the "Unknown" list, its core programs'
   checksums, and feedback on every step: done, partly or not; what
   was unclear or wrong; which tool was missing or needed another
   invocation.
5. **It does not stop at one sitting.** Step 14 is the largest: every
   routine is read, in as many turns as it takes; a routine left out
   is reported as "not reached", never passed over.
6. **Compare, item by item,** against what we know. Score each item:
   right, wrong, missing, or right where ours was wrong. At least:
   identity and boards; storage and the takeover rules; every pin in
   our config; motors (engine, direction, steps/mm, shared engines and
   their enable lines); every sensor and its polarity; home positions,
   zones and back-offs; heater and fan channels and the fan rules;
   thermistor tables; limits; each routine in the stock routines page;
   a second nozzle's offsets; the database lookup run against our
   backup of that model's database.
7. **Every miss becomes a change to this page:** a step that was
   unclear, a source that was not named, a tool that is missing, or a
   new line in the carry-over checklist. Results go in the results
   page, not here.

Known limit: the package on the Drive can be older than the firmware
on the printer we compare with.

## Gaps today

- **The command probe (`x1_cmd_probe.py`) is a first version.** It
  runs on the PC only. Done: the FM program's enable table, motor bit
  to stepper block, the stepper block writes of any command; the IO
  program's fan and heater PWM channels and each heater's ADC input;
  home sensors and status inputs; motor currents, solenoid and clutch
  outputs; speeds of any move. Open:
  - the 1.1 % left between the probe's speeds and the measured ones
    (the clock constant now comes from the motion program's ramp
    table routine), and the ramp figures against the measured fit
    (results page);
  - the bit-to-pad rule of the UPC input register is fitted to known
    sensors (results page), not read from the SoC's documentation or
    the device tree;
  - the block fields of every command, taken from the motion program
    automatically: done for the moves and the enable command
    (`--moves`, `--axis-moves`, `--heads`), and for one routine at a
    time with `sends.py`; `--enable-table`, `--currents` and `--adc`
    still have fixed command numbers and fields (on a program with
    others, run the commands by number);
  - the filament sequences run in the probe (step 14), with the
    inputs stepped by hand: a model of the filament path that
    steps them by itself is not built;
  - `machine_Constraints` and the filtering block: build them with
    `paramblk.py --global=machine_Constraints@OFF:SIZE,sindoh_Constraints+SRC@OFF:SIZE
    --word=OFF=MODELWORD` (places from the layout; the model word from
    `engine_getMachineModel`) and load the file with `--pre`. Run
    `--survey --watch=OFF:SIZE` on both cores to see which words a
    core reads, then one run per value of each such word (a board
    revision, a "not used" switch). Results page, "The set-up blocks".
  - on 88PA6170 programs the readers and the probe work
    (`--soc=6170`; the block places and the fan command are read from
    the program). `runfn.py` runs there too; the three programs seen
    have their ramp tables in the file.
- Some tools carry a known model's values as defaults or in comments
  (`gen_thermistors.py`'s table sizes; `tools/README.md` has bring-up
  notes per model). A blind session reports what it saw.
- No md5 lists per model to compare shared files without the files
  (`oem_models/<model>/md5.txt`).

- No single extraction tool: the steps are run by hand with the tools
  above. The plan (PROJECTS #14) is to script them so that a model is
  one run.
- `x1_ucode_probe.py` and `sindoh_engine_gpio.py` were written for the
  88PA6270 programs; for the 88PA6170's start-up there are the older
  `fmprobe.py` and `pwmprobe.py` (`fmseq.py` is replaced by the
  command probe). A third SoC (the 30X is unknown, and its update key
  too) needs a look before any step here applies.
- Routines of the motion program are decoded by reading the outline
  (`calls.py`, `sites.py`); only the FM and IO commands they send are
  run (the command probe). There is no tool that turns a whole
  routine into a move list.
- The database lookup (step 13) is not built as a tool: the one
  install script that reads a database covers one model's motor
  currents. One reader for all
  models, tested against the four databases we hold, is to be written.
- The carry-over checklist is as complete as our memory of what the
  printers taught us; it grows with every model.
