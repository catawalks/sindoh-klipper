# Sindoh Klipper port - larger projects and decisions

One entry per project: goal, status, the decisions that stand, what is
next, and where the detail lives. Day-to-day open items are in
[TODO.md](TODO.md); the state of the printers is in
[docs/STATUS.md](docs/STATUS.md). Keep entries short: background and
options that were weighed go to `docs/history/` (earlier, longer
versions of this file:
[PROJECTS_archive_2026-12-05.md](docs/history/PROJECTS_archive_2026-12-05.md),
[PROJECTS_archive_2026-11-13.md](docs/history/PROJECTS_archive_2026-11-13.md);
"the archive" below means the 11-13 one).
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
| 6 | Other Sindoh models | 1X and 2X print under Klipper on the owner's units; 7X/5X and 3DWOX 1 taken in from firmware (no unit); 30X blocked |
| 7 | Spaghetti / failure detection | Documented (docs/failure_detection.md), not tried |
| 8 | Cartridge chip read/write | Low priority; read-only so far |
| 9 | JTAG | Parked |
| 10 | Before a release | v0.1.0 beta pre-release out 11-20; v0.1.2 test payloads on the work printer; open: the checklist's hardware tests (docs/release_checklist.md) |
| 11 | G-code and log storage | Decided; to build with the end-goal install |
| 12 | Wi-Fi chip firmware study | Low priority; a side session has started |
| 13 | Run-from-USB stick (portable version): **current project** | **Next project** (owner 12-02): one stick for the DP200, 3DWOX 1, 1X, 2X and 7X/5X; starts after the weekly usage reset, on a Fable model |
| 14 | Taking in a model without the hardware | Works: blind runs passed on the 1X and 2X; 7X/5X and 3DWOX 1 taken in (docs/model_intake.md, model_intake_results.md) |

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

**Goal:** the same port on every 3DWOX model, with one installer and
one screen app that read the machine they are on (owner 2026-11-20,
TODO 38). Each firmware line (RODIN_, RODUP_, the 88PA6270 models) is
its own target.

**Status (2026-12-05;** per printer in [docs/STATUS.md](docs/STATUS.md)**):**
- **1X (owner's):** prints under Klipper; our system is installed on
  its internal storage and starts cold at power-on
  ([docs/1x_port_plan.md](docs/1x_port_plan.md),
  [docs/1x_install_plan.md](docs/1x_install_plan.md)).
- **2X (owner's, arrived 2026-11-27):** prints with both heads from
  the card's fourth partition, started by hand after a stock boot
  ([docs/2x_port_plan.md](docs/2x_port_plan.md)).
- **7X / 5X, 3DWOX 1 (Mimaki 3DFF-222 included):** configs derived from
  the firmware (#14), no unit of ours. The 3DWOX 1 config also carries
  Fredrik Gustafsson's values (TODO 45).
- **DP201 / DP203 / DP102:** model files built, untested (the DP102 is
  identical to the DP200; the DP201 has no heated bed).
- **30X, Myron boards, F1 ECO:** blocked, no firmware to read.
- Model facts: the [sindoh](https://github.com/catawalks/sindoh)
  repository (`docs/other_models.md`, `docs/model_ids.md`); what picks
  each config: [docs/model_variants.md](docs/model_variants.md).

**Decisions:**
- 2026-11-22 (owner): the fork branch gets a model-neutral name,
  `sindoh-upc` (TODO 43).
- 2026-11-22 (owner): the 1X's and 2X's nozzle-touch points are below
  the print surface: leveling only, never Z zero or a mesh, on the
  stock bed.
- Owner: the PSU fan must run whenever a heater is on;
  every 1X/2X config defines it.
- A unit's own values (motor currents, Z zero, per-printer factors) are
  read from its database at install, never copied from our printers.

**Next:** the all-models stick (#13); the 2X's start at power-on; the
owner's print tests (TODO, "Owner at a printer").

## 7. Spaghetti / failure detection

Not on the printer (CPU and RAM), but on another computer that reads
Moonraker and the camera: [docs/failure_detection.md](docs/failure_detection.md)
(written 2026-12-30; recommends PrintGuard, fully local). Nothing of it
has been tried. Next: the owner's choice of a computer, then one print
with "Alert only".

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

## 13. Run-from-USB stick (portable version) for all models

**Goal (owner, 2026-11-29 and 12-02):** two forms of the same payload.
The **installer** (our system inside the printer, the front USB port
free: the main direction) and a **portable** stick that writes nothing
to the printer, so an owner can try it like a Linux live system and
install later. **Next project (owner, 2026-12-02): one run-from-USB
stick for every model with readable firmware** (DP200, 3DWOX 1, 1X, 2X,
7X/5X). The owner wants it worked out and run by a Fable model, after
the weekly usage reset: do not start it before then.

**Status (2026-12-08): the all-models stick is designed, its image
built and checked on the PC, not yet run on a printer**
([docs/usb_stick_all_models.md](docs/usb_stick_all_models.md)): four
partitions (start files, armhf system, armel system, printers'
folders), the 2X in the start script, a portable start for the DP200
family, each printer's settings in a folder named by its MAC address.
Not in it yet: the 3DWOX 1 (its start file does nothing), "install to
this printer", one system for all. Before that: the 1X stick exists,
ran on the owner's 1X and is out as
pre-release `1x-usb-test-1` ([docs/1x_usb_stick.md](docs/1x_usb_stick.md),
`install/x1/usb/`). The 7X/5X start is written, not run, no image
built (TODO 64). The DP200 stick is an installer, not a portable
version. The 2X already runs from a card partition with the same
scripts.

**What the all-models stick still needs** (review of 2026-12-02):
1. The 2X in the stick's start script (only `1X_r1` and `H_r1` today).
2. A portable start for the DP200 and the 3DWOX 1. Reference: Fredrik
   Gustafsson's `klipper-sindoh` (sindoh `docs/3dwox1.md`): stock's
   update hook starts his script, which waits until stock has set the
   machine up (Wi-Fi has an address, up to 60 s), then stops the stock
   app. Read his start script first.
3. Model detection at start: one stick finds out which printer it is
   in and picks the config and firmware.
4. Settings per printer on the stick (Z offset, PID, mesh, nozzle
   offsets), in a folder named by the MAC address, and `printer_data`
   kept apart from the system so a new image or an A/B update does not
   lose the calibration.
5. "Install to this printer" from the running portable system, taking
   every config and calibration along.

**Decisions (owner, 2026-11-29):**
- Stick layout: a disk image with two partitions on every model, FAT
  for stock's hook and ext4 for our system (the 1X's stock kernel has
  no loop driver, so an image file on FAT cannot work there).
- Portable mode writes nothing to the printer, checked per model. Pull
  the stick, power cycle, and it is stock again.
- Both forms run on the stock kernel; our kernel stays out until it is
  proven and built for the 88PA6270 machines (#1).
- Pulling the stick during a print is the user's mistake and a matter
  for the documentation; the system must survive it (heaters off, no
  damage).
- **The payload never assumes where it lives:** every script and config
  takes its root from one setting (`X1_ROOT`).
- No SSH key and no network settings of ours in any stick image.
- Out of scope, no firmware to read: the 30X, the Myron boards, the
  F1 ECO (TODO, blocked models).

## 14. Taking in a model without the hardware

**Question (owner, 2026-11-29):** can a machine we do not have be
taken in from its firmware alone? **Answer: yes, nearly all of it.**

**Status (2026-12-01):** the procedure is
[docs/model_intake.md](docs/model_intake.md) (it holds no model's
answers); what it has produced per machine, with the blind runs and
their scores, is [docs/model_intake_results.md](docs/model_intake_results.md);
the tools are `tools/x1_cmd_probe.py` and `tools/intake/`. The three
machines we own (1X, 2X: 88PA6270; DP200: 88PA6170) run through the
readers and the probe and what comes out agrees with their configs.
Blind runs passed on the 1X (three) and the 2X (two). **Taken in
without hardware: the 7X and 5X** (two agreeing runs; config draft
`klipper/config/x7/`, [docs/7x_port_plan.md](docs/7x_port_plan.md)) and
**the 3DWOX 1** (two runs, scored against a real unit's values). Every
ID and board with what picks its config: [docs/model_variants.md](docs/model_variants.md).

**What comes from the firmware:** pins, motors, sensors, heaters, fans
and their rules (the command probe runs the motion-core programs in an
emulator); homing, stations, leveling, tool change, load and unload
sequences (the motion program read as code); model IDs, board checks,
the update hook, the storage layout (apps and scripts).

**What comes from the unit at install, never from us:** its
calibration (Z zero, motor current offsets, per-printer factors) is in
its own database, which nothing of ours writes. The intake produces a
lookup (table, column, row, conversion) and our system reads the values
on the machine (TODO 61).

**What is left for a real machine:** our own code on that board (our
firmware and Klipper's homing, timing and heater control are not
stock's); our reading mistakes; what no code describes (noise, wear, a
fault on one unit); Klipper's own tuning (PID, input shaping).

**Decisions and rules (owner, 2026-11-29 to 12-03):**
- Three marks per model, shown in the docs: *derived* (firmware only),
  *surveyed* (the read-only survey stick confirmed a real unit),
  *proven* (an owner ran the bring-up).
- A model counts as taken in after two independent runs that agree on
  every must-item of the procedure's coverage list.
- A blind session gets no answers: nothing from the results page, that
  model's pages or configs.
- Results never go into the procedure page.
- A model's macros are built from that model's own intake and stock
  routines, not copied from a sibling.
- Stock's `run.sh` / `update.sh` write SoC fuses when the CPU count is
  not four: never start stock under another count (TODO 63).

**Proposed, not decided:** a guided bring-up on the screen for the
model's owner (each fan, heater, motor and sensor one at a time, with a
report to send back), and a recorder in the survey stick that logs the
pins during a stock load, unload or tool change.

**Next:** the 7X stick image and a tester (TODO 64); tool points TODO
59, 61, 69. The 7X as a machine (floor-standing, 370 x 390 x 450 mm,
two nozzles, a 10.1 inch landscape screen): the port plan has the
owner's hardware facts; the 2024 auction listing they came from is
linked in the archive below.

How the answer was reached (the first blind run's misses, the probe's
first version, the state on 2026-11-30) is in
[docs/history/PROJECTS_archive_2026-12-05.md](docs/history/PROJECTS_archive_2026-12-05.md).
