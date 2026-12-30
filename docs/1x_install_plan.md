# 1X: install, boot, uninstall and update (stage 7 plan)

**Status (2026-12-05): installed.** Since 2026-11-27 the root is on the
1X's internal storage (`/userdata/klipper/root`) and every power-on is
a cold start of our system ([STATUS.md](STATUS.md), "1X"). **The three
sticks (install, uninstall, update) are written and PC-tested
(2026-12-30). None of them has run on a 1X yet:** see "The three
sticks" and "Install from a stick" below. The owner's 1X was installed
by hand. The rest of the text is the plan as written before the install and is
kept as the record.

**Status when written (2026-11-27): the boot hook is installed (warm takeover, root on the SD card); the rest is a plan.** Today everything of
ours runs from the SD card `1x-dev` and RAM, started by hand after a
stock boot ([1x_port_plan.md](1x_port_plan.md), "Stage 6 as it
stands"); a reboot returns to stock. This page is how that becomes an
installed system that starts by itself, can be removed, and can be
updated. Every write to the 1X's eMMC needs the owner's OK, each time.

The facts below were read from the owner's 1X on 2026-11-23 (its boot
scripts copied to the PC; nothing run). Stock facts that are not about
installing live in [sindoh: 1x.md](https://github.com/catawalks/sindoh/blob/main/docs/1x.md).

## How the stock 1X boots

1. U-Boot, the kernel, then BusyBox init (`/etc/inittab`):
   - `sysinit`: `/app/recovery.check.sh --prior-integrity` = `fsck.ext4
     -fy` on the root (`mmcblk0p2`). Errors it cannot fix ask for a
     recovery boot.
   - `/etc/init.d/rcS` runs `S01` to `S59` in order: logging, **S02
     powerkeyd**, avahi, udev, urandom, **S21 watchdog** (BusyBox
     `watchdog -t 25 -T 60`, then `watchdog_reason` = 2 = "normal"),
     dbus, modules, network, ifplugd, avahi, dropbear, snmpd.
   - The serial console logs in root by itself (`getty -l
     /app/autologin.sh`); the login shell reads **`/etc/profile`**,
     which runs `/etc/date_check.sh` (time zone from the database),
     `/app/audio_amp.sh` and **`/run.sh`**.
2. `/run.sh` (Sindoh's start of everything):
   - pin set-up (`/app/pinconf.sh`), loads `/app/upc_6270.ko` (the
     `/dev/upc0`/`upc1` our `upctool` uses), the USB gadget, `mdev`, a
     message queue, two clock registers;
   - an unfinished firmware update (`/updating_usb`,
     `/updating_network`) shows a message and stops here;
   - `recovery.check.sh --prior` (a full file check if a stamp asks
     for it);
   - **`/app/UIManager`**, which starts the motion program
     (`marvell_lspsdk_3dp_granite2-debug_stripped.elf`) and the screen
     (`/app/appBrowser`);
   - **`/app/recovery_watchdog.sh &`** and **`recovery.check.sh
     --post &`** (below).
   The motion program does not home anything at boot; it heats the
   nozzle and bed to its idle temperatures (the console shows "FULL
   Heater ... BD Target Reached!").
3. USB firmware updates: `/app/auto_update.sh` (started by Sindoh's
   programs when a stick is in) reads `/mnt/sda1/_update_rodin_1x/`,
   runs every `unmistakable*.she` there first, then `update.she`
   (AES with the 1X's key, as on the DP200: sindoh
   `docs/other_models.md`). That is the route a 1X installer stick
   takes, as on the DP200.

## What makes the stock 1X reinstall itself

A "recovery boot" rewrites the system from the recovery partition
(`mmcblk0p5`). It is asked for by writing 1 to
`/sys/kernel/watchdog_reason`. Sindoh's scripts do that when:

- **the root stays read-only for 10 s** (`recovery_watchdog.sh`,
  checks every 50 s);
- a file under `/app /bin /boot /etc /lib /sbin /test /usr` or the
  motion program **cannot be read** (`recovery.check.sh
  --post-file-integrity all`, 60 s after boot: `md5sum` of every regular
  file; only read errors count, the sums are not compared with
  anything). A file that is deleted between the listing and the reading
  counts as such an error;
- the boot `fsck` finds errors it cannot fix.

So for an install:

- **Adding files is safe;** a changed file is safe too, as long as it
  reads. Nothing compares contents.
- **Never leave `/` read-only** while `recovery_watchdog.sh` runs.
  Our power-off path remounts it read-only on the way out, so it freezes
  that script first (`x1_web.sh`, 2026-11-23).
- Never write 1 to `watchdog_reason` (standing rule).
- The process check (`--post-process-integrity`) only prints a message
  when the motion program is gone; it does not ask for recovery.

## Where our system goes

- **`/userdata`** (`mmcblk0p6`, ext4, 4.2 GB, mounted at boot from
  `/etc/fstab`, empty, used by no stock program): `/userdata/klipper/`
  holds the Debian root (about 920 MB) that the SD card holds today,
  used as a chroot in place.
- Sindoh's own updates use `/userdata` as scratch space for the root
  image when it has room (`update.sh`: free space above the image size
  plus 50 MB), and fall back to `/systemdata`. **Keep at least 1 GB
  free there** so a Sindoh update still works; never put anything
  outside `/userdata/klipper/`.
- The SD card is then not needed.

## Boot: two steps

**Step A, "warm takeover" (first install).** Stock starts as it does
now; ours takes over once it is up, exactly what is done by hand today
(`x1_stage4.sh start` stops the motion program, holds the cores, checks
the heaters, loads our firmware; `x1_web.sh start` brings up Moonraker,
the screen app, the camera and the power button). Proven every day
since 11-21. The hook:

- **one new file, `/etc/init.d/S99klipper`** (`install/x1/S99klipper`,
  written 2026-11-24, not installed): rcS runs it last; it
  starts a background waiter and returns. No Sindoh file is changed
  (uninstall = delete it). A Sindoh firmware update replaces the root
  and with it the hook: the printer is then stock again, with our files
  still in `/userdata`.
- `S99klipper` runs `/userdata/klipper/boot.sh` (`install/x1/x1_hook.sh`,
  written 2026-11-27; dry run in RAM on the printer the same day, SSH
  login checked on a test port). It first starts **SSH** (stock
  dropbear, port 2222, key only; host key and `authorized_keys` kept in
  `/userdata/klipper/ssh/`, so the host key survives reboots), also when
  `BOOT_STOCK` is set, so a printer away from the serial cable can
  always be reached. Then it finds the root: `/userdata/klipper/root`
  when installed, otherwise the SD card (mounted at `/tmp/sd`), and
  runs that root's `stage/x1_boot.sh`. With the card as root the eMMC
  holds only `S99klipper`, `boot.sh` and the two key files.
  **Installed on the owner's 1X 2026-11-27** (owner's OK), root on
  the card: a reboot with `BOOT_STOCK` gave stock with SSH up 10 s
  after power-on; a reboot without it had Klipper, Moonraker and the
  screen up by themselves 90 s after power-on.
- **Never a login shell over SSH:** `/etc/profile` ends with
  `/run.sh`, so a login shell would start Sindoh's programs a second
  time. The hook gives every key a forced command that runs a
  non-login shell (interactive sessions checked 11-27).
- The waiter (`install/x1/x1_boot.sh`; dry runs on the printer
  2026-11-24: refuses a missing root, honors `BOOT_STOCK`, waits for
  the motion program) takes over once the motion program has started and
  finished its start-up (the "IO Ready" point), and **does nothing**
  when: `/userdata/klipper/BOOT_STOCK` exists, an update is unfinished
  (`/updating_usb`, `/updating_network`), or a stick with
  `_update_rodin_1x` is in (Sindoh is updating, or about to).
- If our system is missing or broken, stock simply keeps running: a
  failed takeover leaves a working stock printer.
- Cost: for the first 30 to 60 s after power-on stock runs, heats a
  little and shows its own screen.

**Step B test mode (written 2026-11-27, not installed):** `S99klipper`
now runs `boot.sh early` before the console logs in. With
`/userdata/klipper/BOOT_COLD_ONCE` (removed at once, so the next boot
is a normal one) it covers `/run.sh` with a RAM copy holding only the
hardware part of Sindoh's own script (up to the two clock registers);
Sindoh's programs and recovery checks are not started. The hook then
starts SSH, mounts the card and stops, for the driver set-up and the
Klipper start by hand. Open for a cold start: WiFi (stock's programs
bring it up from their database; the wired port comes up from the
init scripts), the screen's backlight, and the unknowns in
[1x_port_plan.md](1x_port_plan.md) stage 7 item 4.

**First cold starts, 2026-11-27 (owner present, steps by hand):**
- The covered `/run.sh` works: no Sindoh program starts, the heater
  PWM blocks read 0, the wired port and SSH are up 10 s after power-on.
- The driver UART and its select GPIOs work without the stock program
  (`x1_tmc.py setup` exports them).
- **The SoC GPIO outputs are inputs until Sindoh's motion program
  starts**, and our firmware only writes levels. First try: the drivers
  were never enabled and homing ended in "No trigger after full
  movement" with nothing moving; the microstep pins read 32 (4 on the
  cartridge feed). `x1_stage4.sh` now sets the stock outputs and
  levels on a cold start (`cold_pins`, table taken from the difference
  between a cold start and the takeover); `x1_tmc.py setup` also
  selects 16 microsteps by register if the pins do not give 16.
- With that, Klipper started cold and **X, Y and Z homed** (bed empty,
  owner's word), temperatures and filament sensors read as usual, the
  PSU fan runs with the motors.
- **Heat and a print from that cold start (same day):** nozzle to
  200 C in about 60 s, bed to 60 C, PSU and head fans on with the
  heaters; `x1_box_20mm.gcode` printed start to end (306 s, 350 mm of
  filament, as on 11-23), bed check answered through the macro.
- **Automatic (same day):** a cold boot now runs `x1_boot.sh` like a
  normal boot, without the wait for Sindoh's program: Moonraker
  answered "ready" about 35 s after power-on (takeover: about 90 s),
  and X, Y and Z homed. `COLD_MANUAL` stops after SSH and the root; a
  failed cold start leaves `COLD_FAILED`, and `BOOT_COLD` is ignored
  until that file is removed.
- The lines in `cold_pins` that were not in our config are named in
  `x1_stage4.sh` (from Sindoh's motion program and microcode); only
  GPIO 156 (set high once at start) is by the 7X's name for it the
  supply of the 12 V fans (`gp_fan12VOn`); not checked on the 1X.
- **WiFi and addresses on a cold start are ours, as on the DP200
  (same day).** A first version copied the network from Sindoh's
  database at every boot; the owner asked for the full replacement, so
  that script is gone. `x1_web.sh` `net_start` now runs the DP200's own
  scripts from `<root>/dp200/` (`dp200-wifi.sh`, `dp200-wifi-action.sh`,
  `dp200-netd.sh`; the 1X has the same WiFi module, `wpa_supplicant` and
  database tables): the first run imports the secured networks saved on
  Sindoh's screen into `<root>/etc/dp200/wpa_supplicant.conf` and a fixed
  WiFi address into `network.json`; from then on both are ours, and the
  touch screen's WIFI and WIFI IP pages work (they are on once
  `/run/dp200/net.ok` exists, so not on a takeover boot). Checked: joined
  8 s after start, fixed address kept, Moonraker ready over WiFi 33 s
  after power-on, a scan through `dp200_wifi.py` lists networks. Owner,
  same day: the WIFI IP page switched the address to DHCP, and a cold
  start with the wired port unplugged came up on WiFi alone (Moonraker
  ready about 30 s after power-on); a network was forgotten and
  another joined from the WIFI page, and with two saved the preferred
  one was joined at boot. The stock 1X has no `mlanutl`, so a scan
  uses `wpa_supplicant`'s own (the link drops for about 10 s).
- **The cold start is the default since 2026-11-27** (owner):
  `/userdata/klipper/BOOT_COLD`. The card also runs the screen app of
  that day (it had the 11-24 one; the old file is
  `/usr/local/bin/dp200_screen.py.prev` on the card).
- **The system runs from internal storage since 2026-11-27:** the
  card's root was copied to `/userdata/klipper/root` with the root's own
  `tar` (our programs stopped; 1 GB, 29,537 files, checksums of all
  files equal), and the hook starts that copy when it is there. Ready
  31 s after power-on, the card in its slot but not mounted; the next
  boot, with the card removed, came up the same way. The first
  try failed: `x1_stage4.sh` insisted on a mounted card (fixed; it left
  `COLD_FAILED`, as designed). `x1_web.sh` and `x1_stage4.sh` find the
  installed root by themselves when `X1_ROOT` is not set.
- **The firmware sets its output pins itself since 2026-11-27** (fork
  `c9887565`): the 40-pin table in `x1_stage4.sh` is gone. Homed,
  heated and printed the 20 mm box without it (329 s). `x1_tmc.py
  setup` now always selects 16 microsteps by register: the microstep
  pins float, and a set-up that trusted them once failed the start.
  Which pins a 1X needs: sindoh `docs/1x.md`. GPIO 69 ("nozzle
  voltage on") powers the nozzle assembly's I2C chip, which Klipper
  does not use; `x1_printer.cfg` holds it high as stock does: it was not needed to home, heat or print, and the
  nozzle touch registers at the same height with it driven low
  (tested the same night; `BED_LEVEL` also ran on a cold start).
- Still open: the reference blocks' second register and the estop route
  (`X1_PC`) at boot. (`build_root_1x.sh` puts the three network scripts
  into `<root>/dp200/` since 2026-12-30; they were copied by hand
  before. Not run since that change.)

**Step B, "cold start" (later).** Ours starts instead of Sindoh's
programs: no stock heating, no stock screen at boot. **The stock program
also sets up the eight TMC2224 drivers** at start (sindoh
`docs/tmc2224_setup.md`: GCONF, IHOLD_IRUN, PWMCONF, TPWMTHRS over
`/dev/ttyS2`, select GPIOs 146, 147, 149, decoder 152); today Klipper
runs on that set-up. A cold start has to write the same first:
`tools/x1_tmc.py setup --yes` does that (written 11-22, not run on a
cold printer yet; `x1_stage4.sh` runs its read-only `check`). It also needs (1) the
cold start without the motion program to work (prepared, not tried:
[1x_port_plan.md](1x_port_plan.md), stage 7 item 4), and (2) a way to
keep `/run.sh` from starting `UIManager`. Candidate (owner 11-24:
the warm takeover is not the favorite, so this comes next): the same
`S99klipper` bind-mounts our own `/run.sh` from `/userdata/klipper`
over Sindoh's before the console logs in (rcS runs before the
getty). Ours does Sindoh's hardware set-up (pins, `upc_6270.ko`, the
gadget, `mdev`, clocks) and starts our system instead of `UIManager`.
No Sindoh file changes, `/run.sh` is outside the folders the
integrity check reads, the mount is gone at the next boot, and
`BOOT_STOCK` or a missing install skips the mount.

## The way back to stock

- **From our screen:** SYSTEM -> POWER -> SINDOH (after a cold start;
  built and tried 2026-11-27) writes `BOOT_STOCK_ONCE` and reboots.
  Sindoh's firmware runs for that one start (SSH still starts); the
  hook removes the flag at once, so the start after it is ours again.
  One start only on purpose: Sindoh's screen could not undo a permanent
  switch. `BOOT_STOCK` (every start) stays for SSH and the stick.
- **From a stick:** a `_update_rodin_1x` stick with only our
  `unmistakable_klipper_boot_stock.she` sets the flag (or removes it).
  Not written; the uninstall stick with the answer "keep the files"
  does more than that (it takes the hook out).
- **Never** use the power button at power-on: U-Boot reads that line
  and asks for the recovery boot (sindoh `docs/1x.md`).

## Install, uninstall, update (USB stick, as on the DP200)

- **Install, uninstall and update:** written, the next three sections.
- One installer for every model (TODO 38): it recognizes the model by
  `/sys/kernel/board_name` and the firmware tag and takes the 1X path.

## The three sticks (written 2026-12-30, PC-tested, not run on a 1X)

Three sticks, each with one start file of ours in `_update_rodin_1x/`,
run by Sindoh's `auto_update.sh` (at power-on with the stick in, or when
it is put in; on a stock start as well as while our system runs):

| Stick | Start file (`install/x1/usb/`) | Next to it |
|---|---|---|
| Install | `unmistakable_klipper_install_1x.sh` | `x1_klipper_install.tar.gz`, `x1_klipper_install.info` |
| Uninstall | `unmistakable_klipper_remove_1x.sh` | nothing |
| Update, and back | `unmistakable_klipper_update_1x.sh` | `x1_klipper_update.tar.gz`, `x1_klipper_update.info` |

Making them, on the PC:

    python -I install/x1/usb/pack_usb.py --survey SURVEY --out OUT --model 1x-install
    python -I install/x1/usb/make_update_1x.py --root ROOT.tar.gz --klipper FORK_CHECKOUT --fw FW_DIR --out OUT/1x-install/_update_rodin_1x
    python -I install/x1/usb/pack_usb.py --survey SURVEY --out OUT --model 1x-remove
    python -I install/x1/usb/pack_usb.py --survey SURVEY --out OUT --model 1x-update
    python -I install/x1/usb/make_update_1x.py --klipper FORK_CHECKOUT --fw FW_DIR --out OUT/1x-update/_update_rodin_1x

`FW_DIR` is what `build_fw_6270.sh` wrote, of the commit in
`klipper/FORK`; the builder refuses another one (`--no-fw` leaves the
printer's firmware alone; not for an install). `ROOT.tar.gz` is a clean
copy of our root, made on a 1X by `make_stick_root.sh`. The three are not
part of `--model all`: each needs a stick of its own.

**The same rules for all three.** Every question is answered by a touch or by
taking the stick out, and the stick out is always the answer that
changes less. Nothing happens, and only the log on the stick says so,
while Klipper prints, is paused, runs a command, or does not answer (if
it never answers: switch on with the stick in, the scripts then run
before Klipper starts). **They cannot see a print of Sindoh's own
firmware:** do not put the stick in during one. They
refuse, with the reason on the screen: a recovery boot is pending, a
Sindoh update is unfinished, the processor count is not four (Sindoh's
`/run.sh` writes fuses then), `/` is read-only, `/userdata` is not
mounted, our system runs from a USB stick, another start file or
Sindoh's `update.she` is on the same stick. On another board they do
nothing. A stick put in again while one of the three is at work starts
nothing (a lock in RAM). A refusal stays on the screen until the stick is
out, at most 2 minutes; at a cold power-on without a limit, because our
system does not start while the stick is in.
Sindoh's screen program is halted while a question is up and
goes on afterward; our screen app is ended and started again. A running
Klipper is stopped by `x1_web.sh power reboot dry`, the same steps as
SHUT DOWN on our screen; if its heater check fails, the printer restarts
at once. After a change the printer always restarts. No Sindoh program
is started, and outside `/userdata/klipper/` the only change is the
hook, added or removed. Before a hook is deleted, Sindoh's file
check is halted if it is running (see "What makes the stock 1X
reinstall itself"); the next start runs it again. The logs are
`klipper_install_1x.log`, `klipper_remove_1x.log` and
`klipper_update_1x.log` on the stick and in `/tmp`.

## Install from a stick

For a 1X with Sindoh's firmware (or ours started by hand from an SD
card; the card is not touched). The order:

1. The checks above, the archive's md5, and the room: our system
   (662 MB in the archive built 2026-12-30) plus 1 GB that must stay
   free.
2. A touch. Stick out: nothing has changed.
3. A Klipper of ours that somebody started by hand is stopped.
4. The archive is unpacked into `/userdata/klipper/install_new` and
   checked there: every file's md5, no file or link too many or too few,
   the syntax of our scripts. Then Klipper and Moonraker are loaded once
   inside the new root, and Klipper's C part is built.
5. `x1_machine.cfg` (this printer's motor currents) is written from
   Sindoh's database, which is only read. If its values are not usable,
   the defaults stay and the log says so.
6. `boot.sh` and the flag `BOOT_COLD` are put in place, then
   `install_new/files/root` becomes `/userdata/klipper/root` with one
   rename.
7. The hook `/etc/init.d/S99klipper` comes last. It is written, compared,
   and only then made executable; `rcS` cannot start it before that.
8. Restart. `printer.cfg` is not in the archive: the first start puts
   the template there.

If a check in step 4 fails, the new folder is deleted, the printer
restarts, and nothing has changed.

**A power cut at any step** leaves a printer that starts Sindoh's
firmware as before, or, once the hook is executable, one with
everything in place. The same stick again finishes the job; the
uninstall stick cleans up. Until then a broken-off install can take
662 MB of `/userdata`.

**What it finds on the printer decides:**

| Found | What happens |
|---|---|
| The hook, and our whole system | refused: "use the update stick" |
| The hook, but not our whole system | refused: "uninstall it first" |
| An `S99klipper` that is not ours | refused |
| No hook, our whole system (the uninstall stick with "keep the files", or a Sindoh update that replaced the root) | a question; a touch only puts the hook back. All settings stay. The archive is not needed |
| No hook, part of our root (a deletion that broke off) | refused: "uninstall it first" |
| No hook, only kept print files | a normal install; the prints are then in the folder `kept` |

The uninstall stick now deletes `boot.sh` first, so the installer never
takes a half-deleted system for a whole one. It also accepts an
empty `S99klipper`, which a power cut in step 7 can leave.

**What is in the archive.** `make_update_1x.py --root` takes the Debian
root (packages, Python environments, Moonraker, Mainsail) from
`ROOT.tar.gz` and puts this checkout's files, the fork's Klipper, the
firmware and `upctool` over it. It leaves out everything a system in use
adds: settings, saved values, motor currents, print files, logs, network
files, the time zone, start scripts, test configs. The finished archive is
then searched (`check_stick_root.py`), and deleted if it holds a key, a
network name, a serial number line, a hardware address, a password in
`etc/shadow`, or a file with the name of a Sindoh or Marvell program. The
text search covers every text file in `etc`, `home`, `var`, `usr/local`
and our own folders, but not Python files (our code has such lines) and
not the installed Python packages. Two options make the
search stricter: `--stock DIR` finds any file that is the same as one of
Sindoh's under another name, `--private FILE` finds texts such as this
printer's serial number in any file. **Use both for an archive that leaves
this PC.**

**After a stick install there is no SSH**: no key is in the archive. Put
one into `/userdata/klipper/ssh/authorized_keys`. The network: Ethernet
works by itself; the first start takes over the secured Wi-Fi networks
saved on Sindoh's screen.

**Tested on the PC** by `install/x1/usb/test_install_1x.sh` (the fake
printer of the other test; about a minute), with dash and with BusyBox
1.38: a normal install, every refusal, damaged archives, a power cut at
every step that changes the disk (each followed by a second try and by
an uninstall), an uninstall cut off at every step and then the installer,
install then update and back, install then uninstall, a stick put in again,
a full system disk, umask 0, and the builder's search. The archive of
real size (246 MB) went through the script too, then the real update
archive and the uninstall (`BIG=DIR`). **Not tested on the PC:** the import and the C build inside
the ARM root (a stand-in answers there), the real mounts, and the times.

**If our first start fails:** a cold start that ends with an error leaves
`COLD_FAILED`, and the next power-on starts Sindoh's programs first and
ours after them. The ways back to Sindoh are the uninstall stick, put in
before power-on, our screen's POWER page (SINDOH), and the serial cable.
Whether a stick is noticed on a cold start is not known yet (point 2 at
the end of the next section), so do not do the first run without the
serial cable.

**What the first run needs:**
- a 1X without our system. On the owner's 1X that means: copy the root
  and `/userdata/klipper/ssh` to the PC first, then the uninstall stick;
- the serial cable at hand (there is no SSH afterward, and Sindoh's
  firmware has none of ours either);
- an empty bed, nobody printing, and the owner at the printer;
- a FAT32 stick with the three files in `_update_rodin_1x/` and nothing
  else of its kind;
- after it: check the log, `x1_machine.cfg` against the one saved before,
  home X, Y and Z, then heat.

**Not known until then:** the four points at the end of the next section,
and how long steps 1 and 4 take from a stick on the 1X's USB port;
whether Sindoh's programs or its hardware watchdog mind the load while
246 MB are unpacked beside them; and whether the first start finds the
Wi-Fi network by itself on a printer that never had our system.

## Uninstall and update

**Uninstall.** First touch: `/etc/init.d/S99klipper` is deleted (only if
it is ours), so every start is Sindoh's. Second touch:
`/userdata/klipper/` is deleted, settings and SSH keys with it; stick
out: it stays, unused. Third touch, asked when there are print files:
they go too; stick out: they are kept in `/userdata/klipper/gcodes/`
(a later install from the stick puts them into the folder `kept`). Files are deleted
only when nothing is mounted inside the folder any more. Running it
again goes on with what is left; on a printer without our system it says
so. An SD card with our root is not touched.

**Update.** The archive holds whole parts: `boot.sh`, single files under
`stage/`, `dp200/` and `/usr/local/bin/` of our root, and the folders
`klipper` (the fork's `klippy/` and `scripts/`, without its git history;
the version is in `klippy/.version`) and, if packed, `moonraker`. The
script knows this list too and refuses anything else, so
`printer.cfg`, `x1_variables.cfg`, print files, logs, network settings
and SSH keys cannot be replaced. `S99klipper` is not part of it.
Order: md5 of the archive and the room (1 GB must stay free), a touch,
Klipper stopped, unpacked into `root/update_new`, every file's md5,
the scripts' and Python files' syntax, and the new Klipper imported and
its C part built inside our own root. Up to here a failure leaves the
installed files as they were. Then the parts are exchanged by renaming;
the old ones are in `/userdata/klipper/update_old/`.

- **The way back:** the same stick again: "Touch: go back to". It
  restores every exchanged part and drops a `COLD_FAILED` the newer
  version caused. A stick without the archive does the same. One version
  back is kept.
- **A power cut during the exchange:** `BOOT_STOCK` is set for that
  time, so the next start is Sindoh's; the stick then offers to undo.
- Take the stick out before the restart: left in, it asks at the next
  power-on, and the start waits for the answer.

**Tested on the PC** by `install/x1/usb/test_remove_update_1x.sh` (fake
printer, stand-ins for Sindoh's tools; about half a minute): the paths
above, the refusals, damaged archives, power cuts at several points
of the exchange, during the way back and during the deletion, a second
start while one is at work, and the umask 0 that Sindoh's hotplug
(`mdev`) passes on. With dash and with BusyBox 1.38; the printer has
1.24.1, which was only checked for having every command the scripts use.

**Not known until a first run on the 1X** (for all three sticks; owner present; the way out
is the serial cable or SSH on a stock start):
1. whether `tinydebug` shows its text and takes the touch after a cold
   start (it was only seen on a stock start and as a message after our
   takeover);
2. that Sindoh's hotplug runs `auto_update.sh` while our system runs
   from a cold start;
3. the import and C build in our root on the printer, and how long that
   takes;
4. that BusyBox 1.24.1 behaves like 1.38 in every option the scripts
   use (its built-in help was read; it was not run).
Try the update first and go back with the same stick; then the
uninstall, stick out at the second question.

## Things stock does that the installed system must do

| | Today (beside stock) | Installed |
|---|---|---|
| Network (Ethernet, WiFi) | stock's `udhcpc` and `wpa_supplicant` | step A: still stock's; step B: ours (`dp200_wifi.py`, `dp200_net.py`, as on the DP200) |
| Time zone | copy of stock's `/etc/localtime` | the same; our own setting later (TODO 47) |
| Power button | ours (stock's `powerkeyd` frozen) | the same, started by the hook. A hold switches off, and during a print it is the emergency stop first (both tested 11-27); the POWER menu and Mainsail can only shut down and then show "It's now safe to turn off your printer", because the power board ignores GPIO 158 without a hold (sindoh `docs/1x_r4.md`) |
| Watchdog | BusyBox `watchdog` (stock) | keep it |
| Camera | ustreamer (ours) | the same |
| Stock web page, port 9100 printing from Sindoh's slicer | stopped | stopped |

## Order of work

1. Owner present, no writes: after a stock boot, run
   `X1_BASE=<a folder whose root/ is the card> sh x1_boot.sh` by hand
   (what `S99klipper` would run) and check the takeover point. The
   start scripts take the root's place from `X1_ROOT` since 2026-11-24
   (default: the card).
2. Owner's OK: copy the root to `/userdata/klipper/`, run from there
   by hand (the card out).
3. Owner's OK: add `S99klipper`; power cycles: normal start, the
   `BOOT_STOCK` flag, a stick present, a broken install (stock must
   keep running).
4. The stick installer, uninstaller and update for the 1X (all three
   written and PC-tested 2026-12-30, not run on a 1X).
5. Step B (cold start), after its own test.
