**Status:** HISTORY. PROJECTS.md as it stood on 2026-12-05, before the cleanup of that day (finished work, test results and dated notes were taken out of the live file). The live file: `PROJECTS.md`. Folder names in it are the ones before the PC folders were regrouped that day (see the changelog).

# DP200 - larger projects and decisions

One entry per project: goal, status, the decisions that stand, what is
next, and where the detail lives. Day-to-day open items are in
[TODO.md](TODO.md); the state of the printers is in
[docs/STATUS.md](docs/STATUS.md). Keep entries short: background and
options that were weighed go to `docs/history/` (the earlier, longer
version of this file is
[docs/history/PROJECTS_archive_2026-11-13.md](docs/history/PROJECTS_archive_2026-11-13.md)).
The numbers are stable; other documents refer to them.

**Rules for anyone picking one up:**
- No heat and no motion unless the owner is at the printer and agreed.
- Never write the NAND, the cartridge chip or the user's `printer.cfg`
  without the owner's OK. NAND rules: [docs/nand_layout.md](docs/nand_layout.md).
- Downloaded files are untrusted: own directory, read with `python -I`.
- Where to write things down: [docs/README.md](docs/README.md).

| # | Project | Status |
|---|---|---|
| 1 | Kernel | Mainline 6.18 runs on the dev printer from NAND; work printer on stock 3.2 |
| 2 | SD-card boot by DIP switch | Low priority, after the release |
| 3 | Internal NAND install | USB stick install done; end-goal stages 1-5 of 9 done |
| 4 | Object-on-bed camera check | Planned, not started |
| 5 | Faster stepping | Done 2026-11-03 |
| 6 | Other Sindoh models | Research; firmware decrypted except the 30X |
| 7 | Spaghetti / failure detection | Idea: document an external host |
| 8 | Cartridge chip read/write | Low priority; read-only so far |
| 9 | JTAG | Parked |
| 10 | Before a release | v0.1.0 beta pre-release out 11-20; open: the checklist's hardware tests (docs/release_checklist.md) |
| 11 | G-code and log storage | Decided; to build with the end-goal install |
| 12 | Wi-Fi chip firmware study | Low priority; a side session has started |
| 13 | Portable version on a USB stick | **Next project** (owner 12-02): one stick for the DP200, 3DWOX 1, 1X, 2X and 7X/5X; starts after the weekly usage reset, on a Fable model |
| 14 | Taking in a model without the hardware | Procedure written 11-29 (docs/model_intake.md); to be tested blind on a known model |

---

## 1. Kernel

**Goal:** get past the vendor 3.2 kernel's limits (no Thumb, so Debian
armel; no swap, no devtmpfs, no USB CDC-ACM).

**Status:**
- **Mainline 6.18.59 with our device tree and drivers runs on the dev
  printer from NAND**: two CPUs, NAND root, Wi-Fi, motion (2026-11-12).
  No vendor source was needed: [docs/no_gpl_plan.md](https://github.com/catawalks/sindoh-kernel/blob/main/docs/no_gpl_plan.md).
  The two-CPU freeze and its fix:
  [sindoh-kernel docs/smp_freeze_summary.md](https://github.com/catawalks/sindoh-kernel/blob/main/docs/smp_freeze_summary.md).
- **Modules for the stock 3.2 kernel** can be built without Marvell's SDK
  (`install/kernel_modules/`): `cdc-acm.ko` loads and a USB accelerometer
  appears as /dev/ttyACM0 (2026-10-30). The same recipe works for other
  missing modules (ch341, cp210x).
- The GPL source request to Sindoh/Marvell was drafted and not sent; the
  main path no longer needs it.

**Decision:** the work printer and the USB stick stay on stock 3.2 until
the end-goal install (#3).

**Next:** the kernel items in TODO; then #3.

## 2. SD-card boot (low priority: after the end-goal release)

**Goal (owner, 2026-11-03):** boot from the SD card by the DIP switch,
without the NAND: a recovery path for a fully corrupted NAND.

**Status** ([docs/sd_boot_plan.md](https://github.com/catawalks/sindoh-kernel/blob/main/docs/sd_boot_plan.md)): U-Boot from
NAND reads the card once two SD pin selects are set (RAM only) and boots
our kernel from raw card sectors (`tools/sd_raw_boot.sh`); that is how new
kernels are RAM-booted. The DIP-switch boot (the boot ROM loading U-Boot
from the card) hangs silently. Open lead: the SD pad settings the ROM uses
in mode 6.

**Decision:** not the daily boot path; that is our kernel in mtd0.

**Later option it would open:** merging mtd5 + mtd6 (about 330 MB free
instead of about 150). It needs the recovery set saved to the user's stick
first, and a recovery card for the way back. The numbers and conditions
are in the archive, section 2.

## 3. Internal NAND install (stock printers have no SD card)

**Goal:** install from a USB stick, with no added hardware, revertible to
stock.

**Status:**
- **USB stick install: done 2026-11-02**
  ([docs/usb_installer.md](docs/usb_installer.md)): our runtime in
  `/klipper` on the stock root (mtd6) under the stock 3.2 kernel. Install,
  upgrade, cancel and remove are tested on both printers.
- **End goal** (our kernel in mtd0, our root in mtd6, mtd5 untouched):
  [docs/end_goal_install_plan.md](docs/end_goal_install_plan.md). All 9
  stages were approved 2026-11-03. Stages 1-5 are done on the dev printer.

**Decisions:**
- No U-Boot or environment change. mtd5 (the factory recovery set) is
  never written.
- **Revert = plug in a Sindoh update stick** (2026-11-03): our system
  restores stock from mtd5, then Sindoh's update runs
  ([sindoh-kernel docs/revert_to_stock_plan.md](https://github.com/catawalks/sindoh-kernel/blob/main/docs/revert_to_stock_plan.md)).
- No per-printer backup is required: karas.db rebuilds from mtd4.
- Accepted risk: a power cut during the mtd0 write needs the serial
  console, as with Sindoh's own updates.

**Next:** stage 6, installer v2 (TODO).

## 4. Object-on-bed check with the camera

**Goal:** before a print, warn or stop if something is still on the bed.

**Plan:** lamp on, a snapshot from ustreamer, compare it with a reference
of the empty bed in a small Klipper extra. PRINT_START stops and the
screen offers CONTINUE / CANCEL.

**Constraint (2026-10-28):** the check must run before G28, because Z
homes upward. So prints, cancels and the dryer end with the bed at a known
pose (bottom, fixed Y), saved in save_variables, and the check runs at
that pose. For an unknown pose: find the plate's edges in the picture, or
ask on the screen.

**Needs the owner for:** the pose, the reference picture, and tests with
real leftovers (thin first layers are the hard case).

Until it exists, BED_CLEAR asks before every Z homing.

## 5. Faster stepping in the UPC firmware

**Done 2026-11-03**
([docs/faster_stepping_plan.md](docs/faster_stepping_plan.md)):
`CONFIG_UPC_STEP_BATCH` (constant-rate blocks as engine moves) is the
default. A batching bug found on the work printer was fixed in the fork
(8d4fb4d8, 2026-11-06). The UPC load shows in Mainsail's MCU panel since
2026-11-09.

**Open:** what step-engine registers +0x10 / +0x14 / +0x2c mean (the
values are copied from the stock app).

## 6. Other Sindoh models

**Goal:** the same port on the 3DWOX 1X, 2X (dual extruder), 3DWOX 1
and 30X, with one installer and one screen app for every model
(owner 2026-11-20, TODO 38).

**Status (2026-11-22):**
- **1X:** Klipper prints on the owner's 1X, started from an SD card
  beside the stock system ([docs/1x_port_plan.md](docs/1x_port_plan.md),
  stage 6 of 7; state in [docs/STATUS.md](docs/STATUS.md)). Not
  installed on its eMMC yet.
- **3DWOX 1:** a config in our layout from Fredrik Gustafsson's values
  (`klipper/config/3dwox1/`); no printer of ours to test on (TODO 45).
- **2X:** one is on its way to the owner; the 1X config is written as
  the one-head case of the 2X.
- Model facts: [sindoh: other_models.md](https://github.com/catawalks/sindoh/blob/main/docs/other_models.md).
  The OEM firmware is decrypted for all models except the 30X (key
  unknown).

**Decisions:**
- 2026-11-22 (owner): the fork branch gets a model-neutral name,
  `sindoh-upc`, after the work printer's v0.1.1 test (TODO 43).
- 2026-11-22 (owner): the 1X's nozzle-touch points are below the print
  surface: leveling only, never Z zero or a mesh, on the stock bed.

**Next:** finish 1X stage 6 (TODO 41), its cold start and install
(stage 7); the 2X's second head; the 30X key.

Answered 2026-11-22 (the owner's note of 11-06 about the 1X's shutdown
screen): its power key program is described in
[sindoh: 1x.md](https://github.com/catawalks/sindoh/blob/main/docs/1x.md),
"Shutdown, reboot and the recovery boot".

## 7. Spaghetti / failure detection

Not on the printer (CPU and RAM). To do: document how a separate host
running Obico or similar watches this printer through its Moonraker.

## 8. Cartridge chip read/write (low priority)

Independent of everything else: never wait on it unless the owner makes it
the current task. Read-only so far
([docs/cartridge_chip.md](docs/cartridge_chip.md)). Any write, such as
resetting the remaining length, needs the owner's explicit OK. The
cartridge sensing does not work on the dev printer, so a "no cartridge"
reading there means nothing.

## 9. JTAG

The CN3 header is prepared; no TAP answered (likely fused off).
[docs/jtag_prep.md](https://github.com/catawalks/sindoh-kernel/blob/main/docs/jtag_prep.md). Parked.

## 10. Before a release

**Decisions:**
- **The first public release is the USB stick install** (stock kernel,
  `/klipper` on mtd6), but not yet: the screen app and features are still
  being refined (owner, 2026-11-03). The end-goal install is a later
  release.
- **Updates (2026-11-03):** NAND only: Mainsail and Moonraker from
  upstream, Klipper (host and UPC firmware) from our releases. With a
  storage card: everything from upstream, built on the card and copied to
  NAND (#11). Our Klipper fork is public, so anyone can build the images.
  The options that were weighed are in the archive, section 10.
- The root stays **armel** through the end-goal release, so the stick
  install and our kernel share one root (owner, 2026-11-06).
- Never publish a payload that contains Wi-Fi networks, or Marvell or
  Sindoh images.

**Open before a release:** every line of
[docs/release_checklist.md](docs/release_checklist.md) (written 2026-11-20),
starting with its decisions. Owner, 2026-11-20: get release 1 going; the
next payload and a real print on it come with the next work-printer
visit. The Wi-Fi network fallback is no longer a blocker: put down to the
dev printer's home network (owner, 2026-11-20; TODO 26).

## 11. G-code and log storage

**Problem:** long prints are 15-200 MB of G-code, and NAND has about
140 MB free with our root. The microSD slot is inside the case.

**Decided 2026-11-03: optional storage, in tiers.** No card is needed to
install.
- **NAND only:** managed G-code space (refuse uploads that don't fit,
  delete the oldest finished jobs, show the free space), logs in RAM.
- **SD card inside, or a USB stick:** G-code and logs on it, full upstream
  updates, timelapse, swap, backups. The screen offers to format one.
- **The card is storage, never the root** (owner, 2026-11-07). mtd6 is
  always the root, so a dead or pulled card can't stop the boot. The
  `/.dp200-root` marker (a card that is the system) is for development
  and recovery only; storage gets its own marker.
- **Updates with a card (direction set 2026-11-07, to discuss again):**
  build on the card, copy the result into NAND, keep the previous version
  until the new one starts. Open: A/B space, how a pending deploy is
  shown, rollback.

**Next:** build it with the end-goal install. The alternatives that were
considered (NFS, a separate host) are in the archive, section 11.

## 12. Wi-Fi chip firmware: decompile / clean-room rewrite (low priority)

The owner's idea (2026-11-07): take apart the 88W8782's firmware and maybe
write a clean-room replacement. It is a "fun path", not a fix for
anything: the boot and reload failures were in the host driver and are
solved ([sindoh-kernel docs/wifi_88w8782.md](https://github.com/catawalks/sindoh-kernel/blob/main/docs/wifi_88w8782.md)).

**Status:** a side session on the build box has started on the decompile.
- It covers only the 8782; other DP200 batches may have another module.
- A decompile for understanding is the realistic first step. A full
  rewrite (RTOS, 802.11 MAC, radio calibration) is a research project.
- Nothing from the vendor binary gets published.

## 13. Portable version on a USB stick (future, near v1.0)

**Goal (owner's idea, 2026-11-29):** offer two forms of the same
payload, as other software does: the **installer** (our system inside
the printer, the front USB port free, nothing sticking out to be
knocked off: the main direction, unchanged) and a **portable** one that
lives on a USB stick and writes nothing to the printer, so that an owner
can try it like a Linux live system and install later.

**Status:** the 1X stick exists and ran on the owner's 1X; the 7X/5X
start is written (not run). **Next project (owner, 2026-12-02):** one
run-from-USB stick for every model with readable firmware. The owner
expects the DP200 (our stick release exists, as an installer), the
3DWOX 1 (Fredrik Gustafsson's portable release is the reference) and
our 2X (its system already runs from a card partition with the same
scripts) to be the easy part. **The owner wants it worked out and run by
a Fable model, after the weekly usage reset** (the Fable credits for this
week are used up): do not start it before then. Out of scope, no
firmware to read: the 30X, the Myron boards, the F1 ECO (TODO, blocked
models). What it involves, from the review of 2026-12-02: the 2X in the
stick's start script (only `1X_r1` and `H_r1` today), a portable start
for the DP200 and the 3DWOX 1 (both only have installers or someone
else's stick), the per-printer settings folders, and `printer_data`
kept apart from the system so that a new stick image or an A/B update
does not lose the calibration (the update direction of project 11,
applied to the stick).

**Where we stand:**
- Our DP200 stick is an installer, not a portable version: it puts our
  system on the NAND and removes the stock app. The work printer runs
  from its NAND.
- The portable route exists in Fredrik Gustafsson's
  `klipper-sindoh` (read 2026-11-20, sindoh `docs/3dwox1.md`): a
  Debian image file on the FAT stick, loop-mounted, nothing written to
  the flash; stock's update hook starts his script at boot, the script
  waits until stock has set the machine up (on his unit until Wi-Fi has
  an address, up to 60 s: stopping the stock app earlier left the radio
  half set up), then stops the stock app and starts ours. His start
  script is the first thing to read when this is picked up.
- On the 1X and 2X our system is already one folder that the start
  scripts are pointed at (`X1_ROOT`), run by a warm takeover beside
  stock.

**What it takes:**
1. A start from the front port at power-on on every model. Expected to
   be the same stock update hook as on the DP200; quick to test per
   model.
2. Model detection at start: one stick finds out which printer it is in
   and picks the config and firmware.
3. Settings kept per printer on the stick (Z offset, PID, mesh, nozzle
   offsets): a folder per printer named by its MAC address, as the
   installer's stock backups are.
4. Stick layout (owner, 2026-11-29): a disk image with two partitions
   on every model, FAT for stock's hook and ext4 for our system. The
   1X's stock kernel has no loop driver, so Fredrik's loop-mounted
   image file cannot work there; one form for all models is simpler
   than two.
5. A rule for portable mode: nothing is written to the printer, checked
   per model. Pull the stick, power cycle, and it is stock again.
6. "Install to this printer" from the running portable system, taking
   every config and calibration along so the change is smooth.

**A tester asked about a 1X (owner, 2026-11-29).** Neither form is
packaged for the 1X today: the owner's 1X runs our system from a
folder (about 1 GB) started by a boot hook that was put in by hand.
Assessment: a run-from-USB stick is the quicker and the safer thing
to hand to someone else, because it writes nothing to their printer
and pulling the stick and a power cycle gives stock back; an
installer writes their eMMC with no way for us to repair it and has
no tested uninstall. What a 1X stick needs: (1) our root as a second,
ext4 partition on the stick (the 1X's stock kernel has ext4 and vfat
and no loop device was seen, so an image file on FAT is out); the
tester writes one disk image; (2) a start through stock's USB update
hook on the FAT partition, calling the boot scripts we have with the
root pointed at the stick; (3) no SSH key, no network settings of
ours in it; (4) their unit's values read from their database at
start; (5) one full test on the owner's 1X from a blank stick,
including pulling the stick; (6) a short instruction page. Not known:
the tester's firmware version, and whether stock's hook runs at
power-on with the stick in on every version. **Written the same
day:** the start file, its packer, the clean-root maker and checker,
the image builder and the tester's README (`install/x1/usb/`,
[docs/1x_usb_stick.md](docs/1x_usb_stick.md)); not yet run on a
printer, no image built (TODO 72).

**Decisions (owner, 2026-11-29):**
- Both forms run on the stock kernel. Our kernel is on the dev DP200
  only; it needs more stability testing and a build for the 88PA6270
  machines first, and stays out of both until then (project 1).
- Pulling the stick during a print is the user's mistake and a matter
  for the documentation. Our part: the system must survive the pull
  (heaters off, no damage).
- **The payload never assumes where it lives** (agreed 2026-11-29):
  every script and config takes its root from one setting, as
  `X1_ROOT` does on the 1X and 2X. Kept to from now on, so that the
  portable form needs no rework later.
- Future release work; it must not slow down the current lists.

## 14. Taking in a model without the hardware

**Question (owner, 2026-11-29):** we have no 7X and may get no survey
for one; testing every item on every model and board revision is too
much for one person with a few printers. With every firmware version,
the database that all these machines share and the shared apps, can a
machine be taken apart and taken in without having it?

**Answer: most of it, yes.** The 2X showed it: a large part of its
config was written before the printer arrived or without moving it.

From the firmware alone:
- The two motion-core programs' start-up, run in the emulator on the
  PC: PWM periods, ADC set-up, GPIO directions and start levels. Not
  the pins per motor or anything a command does: the emulator runs no
  commands yet. (An earlier version of this entry claimed the pins
  came from the emulator. They did not: the 1X's came from the
  machine, and the 2X's were taken over because its start-up matched
  the 1X's write for write.)
- The database: lengths, speeds, temperatures, positions, limits.
- The motion program read as code: homing, stations, leveling, tool
  change, load and unload sequences (sindoh `docs/2x_stock_routines.md`).
- The apps and scripts: model IDs, board checks, the update hook, the
  storage layout.

**What looked like "only the hardware shows it", and was not (owner,
2026-11-29):**
- *A parked head stands inside its home sensor's zone* (2X,
  `homing_retract_dist` 25). Known from the 1X, which has the same
  board and the same rule (`home_off_x`, `_SINDOH_HOME_AXIS`), and
  readable in stock's homing and parking routines: the moves and the
  signals they wait for give where each sensor trips and how wide its
  zone is. We missed carrying it over; the printer only reminded us.
- *Which enable line picks which head.* Recorded under stock because
  that was quicker; the tool change routine writes those lines and
  could have been read.
- *Z 0.* Stock's database on the printer holds that unit's own value
  (1.255); the paper test's 1.420 is the same point in our convention
  (the drag point is Z 0.1). A unit's calibration is read from its own
  database at install, not worked out by us.
- *Board revisions.* Stock's install scripts and apps tell the boards
  apart and take a separate path for each (the 3DWOX 1's board-select
  pin and its TMC set-up, for one). Following those paths gives how to
  detect each board and what each one needs from us; the installer and
  the start script then do the same detection on the unit.

**What is left for a real machine:**
- **Our own code on that board.** Our firmware replaces stock's motion
  programs (the six-engine build for the 2X is ours), and Klipper's
  homing, timing and heater control are not stock's. This is what a
  first run tests: our software, not Sindoh's hardware.
- **Our reading mistakes** and what we failed to carry over from a
  sibling model (see above): a checklist per model family in the
  extraction, so that every rule known for a board is applied to every
  model on that board.
- **What no code describes:** noise, wear, missing screws, the click
  size of a leveling wheel, a fault on one unit.
- **Tuning that Klipper does its own way:** PID values, input shaping.
  Run by the owner at bring-up.

**Proposal (owner 2026-11-29: keep it here and update it as we talk;
not decided):** shift the hardware work from exploring to confirming,
and from the owner's bench to the owner of that model.
1. **One repeatable extraction** per firmware: a tool that produces the
   pin table, the database values, the decoded homing, parking and
   station moves (with each sensor's trip point and zone) and a draft
   config for a model, plus the board paths stock takes for it, so
   that taking in the 7X is running it on the 7X's firmware. Today
   these steps are done by hand per model.
2. **Three marks per model**, shown in the docs and by the installer:
   *derived* (from firmware only), *surveyed* (the read-only survey
   stick confirmed board, IDs and values on a real unit), *proven* (an
   owner ran the bring-up).
3. **A guided bring-up for the model's owner:** a fixed sequence on the
   screen, one thing at a time (each fan, each heater a few degrees,
   each motor a few millimeters with "which way did it move?", each
   sensor by hand), that writes a report to send back. That replaces
   open-ended testing here with about half an hour there.
4. **A recorder in the survey** for volunteers: run a stock load, unload
   or tool change while it logs the pins, as was done on the 2X.

**The procedure (owner 2026-11-29):** written out step by step in
[docs/model_intake.md](docs/model_intake.md), so that a new session
can take a model in as a side project with no guessing: every value
names where in stock's files it was read. Not yet tried as written.

**The database (owner 2026-11-29):** the update package has no
`karas.db`, and none is needed. The database is on every printer and
nothing of ours ever writes it or its partition, so it is there under
stock and under our system. The intake therefore produces a
**lookup** (which table, column and row holds each value we need, and
its conversion), and our system reads the values on the machine. We
hold four databases from three models (two DP200, 1X, 2X; 16 engine
tables with 290 columns are in all four) to build and test the lookup
with. Not built yet beyond the 1X's motor currents
(`install/x1/x1_machine_cfg.sh`).

**First blind run (1X, 2026-11-29):** a fresh session with the 2019
package only. Right, to the digit, where the motion program holds the
answer: steps per mm, X home and limits, the parked head in its
sensor's zone, driver set-up, model IDs, storage, boot chain, guards,
and a database lookup of 338 table and column pairs. It also found
two things we did not have: where stock creates the database defaults
(the motion program, `--run-initialize-db`), and that stock's
`run.sh` and `update.sh` write the SoC's fuses when the processor
count is not four. **Missing: every motor, sensor, heater and fan
pin, and all speeds.** Those are in the two core programs' commands,
and we can only run their start-up. The 1X's and 2X's pins came from
the machines and from the 2X's core programs matching the 1X's; the
7X's core programs are different ones (checked by checksum), so a 7X
intake today gives everything but the pins. The table and the
corrections are in the procedure.

**Command probe, first version (2026-11-29):** `tools/x1_cmd_probe.py`
sends commands to the FM program in the emulator as the motion
program does. On the 1X it gives the enable table and which stepper
block each motor drives, the PWM channel of each heater and fan and
the ADC input of each heater, the input each homing command watches
and the input behind each status bit, and every point agrees with our
config. The 2X's programs give the same agreement with the 2X's
config (both heads, shared engines and their enable lines, heaters,
fans, switches), plus four lines our config does not have (TODO 66).
Motor currents, latch, lamp and beeper match too, and the probe's
homing speeds are within 2.1 % of the ones measured on the 1X. It
also showed a fan stock runs that neither config drives (TODO 66).
A coverage table for the 1X config (results page) shows what can
now come from firmware alone: everything but the filament motion
pick-ups' inputs and the second bed sensor input.

**State on 2026-11-30:** the three machines we own run through the
readers and the probe, both chip families (1X and 2X: 88PA6270;
DP200: 88PA6170), and what comes out agrees with their configs: pins,
motors, sensors, heaters, fans and fan rules, motor currents, the
shared memory map, and the filament sequences with their stages,
limits and error numbers (results page). The filament sensor lines,
which were the last "needs a machine" item for the 1X, come out of
the FM program.

**Order from here (owner 2026-11-30):** the third blind run on the 1X
(TODO 64; the first run by another model than the one that wrote the
page and the tools), then a blind run on the 2X, then the first model
we do not own (the 7X's package is on the PC). The 30X stays out: its
firmware key is unknown. Before that: the procedure's coverage list
(owner 2026-11-30: how to know an intake is complete without the
machine) and two agreeing blind runs per model.

**7X and 5X taken in (2026-11-30):** two independent runs, every
must-item of the coverage list agreed; results page, "The 7X and the
5X". Mark: derived. The 5X is the 7X's firmware with a smaller print
area (20-370 x 20-370 x 352.5 mm). Port plan
[docs/7x_port_plan.md](docs/7x_port_plan.md); config draft
`klipper/config/x7/` (7X and 5X files pass Klipper's batch mode,
2026-11-30) and its firmware in the fork (engine layout option, ADC
inputs 8 to 15), the landscape screen layout, and the run-from-USB
stick's scripts (look-only first). Next: the stick image, a tester.

**7X, what is known without the firmware** (owner 2026-11-30; an
auction listing from 2024, https://psauction.com/item/view/1130776/3d-printer-sindoh-3dwox-7x,
18 photos, specifications from the seller): a floor-standing
machine on wheels, 864 x 810 x 1690 mm, about 170 kg; build volume
370 x 390 x 450 mm; two independent nozzles (0.4 mm); 1.75 mm
filament, cartridges and open material; flexible metal heated bed;
fully automatic leveling ("active leveling"); four HEPA filters;
USB 3.0 device and 2.0 host, Gigabit Ethernet, Wi-Fi; **a 10.1 inch
color touch screen in landscape** (ours are portrait and much
smaller): the screen app has a landscape layout for it (2026-11-30).
 Open tool points: TODO 59, 61, 69.
