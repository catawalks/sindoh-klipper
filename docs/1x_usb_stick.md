# 1X: a run-from-USB stick for testers

**Superseded 2026-12-08 by the all-models stick
([usb_stick_all_models.md](usb_stick_all_models.md)): the start script
and the builder in `install/x1/usb/` now make the four-partition image,
and the two-partition 1X image described here can no longer be built
from this checkout (the released `1x-usb-test-1` is unchanged). Kept
as the record of the first stick and its tests on the owner's 1X.**

**Status (2026-11-30): tested on the owner's 1X from a written stick;
release image `1x_usb_build/1x_usb_stick.img` (1.8 GB, local) built
with every fix found in the tests, booted end to end on the owner's 1X.
Released as a pre-release for a tester:
[1x-usb-test-1](https://github.com/catawalks/sindoh-klipper/releases/tag/1x-usb-test-1)
(2026-11-30, `1x_usb_stick.img.xz`, 170 MB).** The stick runs our system on a
3DWOX 1X without writing anything to the printer (PROJECTS #13, the
portable form). It is meant for a tester who has a 1X and wants to try
our system; taking the stick out and a power cycle gives stock back.

Why a stick and not an installer for a tester: an installer writes the
printer's eMMC, we cannot repair someone else's printer from here, and
the uninstall path is not tested.

## How it works

- Stick layout: partition 1 FAT32 (64 MB) with
  `_update_rodin_1x/unmistakable_klipper_usb.she` and a README;
  partition 2 ext4 with our root (the 1X's stock kernel has ext4 and
  vfat; no loop device was seen on the owner's 1X, so an image file on
  FAT is not used).
- Start: Sindoh's own `/app/auto_update.sh` (called by its hotplug
  script `media.connect` when a stick is found) decrypts and runs every
  `unmistakable*.she` in the model's folder, with the folder as the
  argument, and unmounts partition 1 afterward. Our file is
  [unmistakable_klipper_usb.sh](../install/x1/usb/unmistakable_klipper_usb.sh):
  it checks the board, starts a background job and returns at once.
- The job mounts partition 2 at a mount point in RAM, reads this
  printer's motor current values from Sindoh's database (read only)
  into `x1_machine.cfg` on the stick, and runs our normal start script
  `x1_boot.sh` with the root on the stick and its flag folder in RAM.
  From there it is the warm takeover the owner's printer used before
  the cold start: wait for Sindoh's program, freeze its watcher, stop
  it, load our firmware, start the web side and the screen.
- Nothing of ours is written to the eMMC: mount points and flags are
  under `/tmp`; logs, settings and print files are on the stick.

## Building one (done once, 2026-11-29)

The first image: archive read from the owner's idle 1X (324 MB
packed), checker passed, built in WSL as a normal user. Verified in
the image: both partitions, the start file, the marker, a clean file
system check, file owners kept, this checkout's `printer.cfg` template
and start scripts, no network folder, no `/root` content, no database,
print files, logs or saved variables. WSL needs `dosfstools`, `mtools`
and `fakeroot` (in WSL 1 the builder uses `fakeroot-tcp`). The file
system is made without `metadata_csum`, `64bit` and `orphan_file`, for
the printer's 4.2 kernel.

**One form for every model (owner, 2026-11-29):** the stick is a disk
image with two partitions, also on models whose stock kernel could
loop-mount an image file. One approach to build and test; the
loop-mounted file is left out.

1. **A clean root archive** from a root in use, on an idle printer:
   `make_stick_root.sh ROOT > x1_usb_root.tar.gz` (read only; about
   1 GB). It leaves out the user's `printer.cfg`, saved variables,
   Moonraker's database, print files, logs, network settings, SSH keys,
   histories.
2. **Check it on the PC:** `python -I check_stick_root.py
   x1_usb_root.tar.gz` fails on any key, network file, user config,
   database or print file.
3. **Pack the start file:** `python -I pack_usb.py --survey
   <sindoh-model-survey checkout> --out OUT` (verified by decrypting).
4. **Build the image** on Linux or WSL, as root or under fakeroot:
   `sh build_stick_image.sh x1_usb_root.tar.gz
   OUT/_update_rodin_1x/unmistakable_klipper_usb.she x1_usb.img`. It
   puts this checkout's `x1_boot.sh` and `x1_machine_cfg.sh` into the
   root's `stage/`.
5. **Test on the owner's 1X** from that image on a blank stick, with the
   owner at the printer (below).
6. Hand the image and `README_stick.txt` to the tester. Publishing or
   sending it is the owner's act.

## First run on the owner's 1X (2026-11-29, firmware ROD1X_200916_2)

Power-on from cold with the stick in, the installed hook set to a
stock boot:

| Test | Result |
|---|---|
| 1. Sindoh's hook runs the start file at power-on with the stick in | yes: our start file ran 15 s after power-on, by itself |
| The stick's Linux partition mounts on the stock kernel | yes (`/dev/sda2`, ext4) |
| 2. Our system comes up from the stick | yes: takeover finished 57 s after power-on (cores held, heater outputs off, our firmware loaded, screen and web page up) |
| 3. `x1_machine.cfg` holds this printer's values | yes: written from the database (0, 40, 40, 50, 9) |
| 4. The first-start `printer.cfg` is the template | yes: byte for byte this checkout's template |
| Klipper ready | **only 5.5 minutes after power-on.** It sat 4.5 minutes in `git describe --dirty`, which read every file of the checkout because the copy changed the files' inode numbers and change times; Moonraker took as long to create its database on this stick (about 20 s per table). The stick is a slow one. Fixed in the builder for the next image (git compares time and size only); the database part is the stick's write speed |
| Network | the wired address answered; WiFi was not up, as expected: the stick brings no network settings and this printer's WiFi was set up in our installed system only |
| Paper test (Z HEIGHT) | worked after two screen fixes (the step buttons were greyed out, the test was not at the bed center); both bugs were in the installed system too, never run there |
| Network pages | greyed out at first (the network was left to Sindoh's screen, which the takeover stops); our network side now runs from the stick and joining WiFi works |
| Stick pulled while idle | the screen kept working (pages already loaded) |
| Stick put back in | it came back as another device (`sdb`), the old mount was dead, and the screen app froze when it needed a file (homing); Klipper went on from memory. Fixed: the start file now watches the stick and, when it is gone, makes an emergency stop, ends our programs and shows a message with Sindoh's own text tool; putting it back does not restart (power off and on). The new start file is on the owner's stick; not yet tested |
| Stick pulled during a print (new start file) | Klipper stopped almost at once and the power-cycle message appeared (owner) |
| Storage growth, 14.6 GB stick | first try: the table grew, then the printer's device manager dropped the partition entries and the mount failed (stock stayed); fixed with the script's own device node. Second start: file system grown to 14.6 GB in 90 s, 13 GB free, our system up |
| Klipper ready | 2 min 15 s after power-on with the one-time growth (was 5.5 min before the git fix) |
| Printer's storage after the tests | nothing of ours; only files stock itself rewrites at every boot, and `/etc/resolv.conf` (DHCP) |
| 6 to 8 | done above, except a full start without the growth (expected under a minute) |

## To be tested on the owner's 1X before anyone gets it

1. Power-on with the stick in: does Sindoh's hotplug script run the
   start file at boot on this firmware, or only when the stick is put
   in after boot? (On the DP200 both work.)
2. Our system comes up from the stick; Mainsail and the screen work.
3. `x1_machine.cfg` on the stick holds this printer's values.
4. The first-start `printer.cfg` is the stock one from `stage/`, not
   the owner's.
5. Homing (bed empty), heat, a small print.
6. Pulling the stick while idle, and once during a print: what the
   printer does (heaters must go off; our firmware's own timeout is
   what protects it), and that a power cycle without the stick is
   stock again.
7. After the test: nothing new on the eMMC (compare a file list of
   `/userdata`, `/etc`, `/app` before and after).
8. The owner's printer has our boot hook installed: for this test it
   must be set to a stock boot first (`BOOT_STOCK`), or the hook starts
   our installed system before the stick's.

## Not known, to tell the tester

- Their firmware version. The warm takeover was developed on the
  owner's version; `x1_boot.sh` stays out when it does not find what
  it expects, and the printer then stays stock.
- Their Z offset is not taken over: paper test before the first print.
- Network: the printer keeps what Sindoh's software had set up; we add
  no WiFi settings.

## Files

`install/x1/usb/`: `unmistakable_klipper_usb.sh`, `pack_usb.py`,
`make_stick_root.sh`, `check_stick_root.py`, `build_stick_image.sh`,
`README_stick.txt`. Changed for it: `install/x1/x1_boot.sh` (a start
from our own stick is not taken for a Sindoh update stick).
