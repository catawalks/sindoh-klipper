# Status (overwrite in place; last updated 2026-12-08)

The project: Klipper on Sindoh 3DWOX printers, on the printer's own
SoC. One page, current state only. What was done and when:
[history/CHANGELOG.md](history/CHANGELOG.md); this page as it stood
before 2026-12-05, with the dated notes per printer:
[history/STATUS_archive_2026-12-05.md](history/STATUS_archive_2026-12-05.md).

## Start here

- **Current project:** one run-from-USB stick for all models (PROJECTS
  #13, started 2026-12-08): the image is built and checked on the PC
  (one system for every model since 2026-12-11; the 3DWOX 1 starts
  from it too, with its full config, not run on one); the 2X started from
  it on 2027-01-01, updated itself and printed with both heads, the 1X is next
  ([usb_stick_all_models.md](usb_stick_all_models.md)).
- **Until then:** the owner's print tests on the 2X and the 1X (TODO,
  "Owner at a printer").
- **Wi-Fi drops on the dev DP200:** gone since the access point was
  restarted (2026-12-06); what set them off is not known (TODO 26).
- **Released:** stick install v0.1.0 (beta pre-release, DP200); the 1X
  run-from-USB test stick `1x-usb-test-1`. v0.1.2 is in test (TODO 49).

## The printers

Addresses are DHCP leases and change; check before calling a printer
off (ping, Moonraker, the SSH port).

| | Dev DP200 | Work DP200 | 1X | 2X |
|---|---|---|---|---|
| What it is | Stanley Model 1 converted to DP200Q | End-user stand-in, real prints, **another site** | Owner's, stock `ROD1X_200916_2` | Owner's, stock `PRIME_210419_2`, NAND board (`TOC`) |
| Kernel | **Our mainline 6.18.59** in mtd0, two CPUs | Stock 3.2 | Stock 4.2.8 | Stock 4.2.8 |
| Our system | Debian root, UBIFS in mtd6 | `/klipper` on the stock root (USB stick install) | `/userdata/klipper/root` on its internal storage; **cold start at every power-on** (no Sindoh program runs) | ext4 `klipper2x` on partition 4 of Sindoh's SD card, mounted at `/tmp/k2x`; **started by hand after a stock boot**, gone at the next power cycle |
| Reach | SSH :2222 and Moonraker :7125, Wi-Fi 10.10.0.21 or .22 (the lease moves) | None from the dev PC; the owner carries the stick and logs | SSH :2222 (starts at boot), Moonraker :7125, Mainsail :80, stop port :7126; Wi-Fi 10.10.0.249 | The same ports; Wi-Fi 10.10.0.47; SSH host key changes per restart |
| Runs | Host code = the fork pin since 2026-12-30; firmware of fork `5fcaf77e3` (fm `88257ce7`, io `7532ca0d`; the same code for this board); current macros; Wi-Fi watch; upload check | Test payload `0be1aace` or `ea217a89` (the stick's log shows an upgrade on 2026-12-01); `f190c61f` (build `4f519f1`, 2026-12-29) waits on the stick | `klipper/config/x1/`; host code equal to the fork pin's but for one comment line (`9b174ab` with three modules copied in), firmware = the pin since 2026-12-08 (not yet moved or heated with it) | `klipper/config/x2/`; the same host code and firmware as the 1X (the pin, since 2026-12-08; not yet moved or heated with it) |
| Prints | Yes (full prints with pause, load, resume) | Yes | Yes (Benchy 2026-11-23; cold-start print 11-27) | Yes, both heads (first two-color print 2026-12-03) |

**Fork pin:** `klipper/FORK` = `7d2202c22` (upstream Klipper v0.14.0
merged, plus our board support; the step from `e3034b25d` is host
code only, `SET_BED_TILT`, so the firmware files stay the `e3034b25d`
build). **The USB stick carries userspace
only**, never a kernel; kernel work reaches the work printer at the
end-goal install ([end_goal_install_plan.md](end_goal_install_plan.md)).

### Dev DP200

- **mtd0:** `m1-nandboot-beeper.uimg`, md5 `232c743a...` (SMP freeze fix
  + GPIO bank 3 pads + beeper pad), since 2026-11-18. Command line:
  `console=ttyS0,115200n8 marvell_nand.write_window=1741,4091 panic=10 consoleblank=0 timer_mv61x0.hang_wdt=30`
  (the debug hang watchdog also resets it 30 s after a Shutdown: TODO 48).
- **Wi-Fi:** `mwifiex_usb.ko` 0028, power save on, saved networks
  limited to 2.4 GHz (the module has no usable 5 GHz antenna).
- **Logs:** in RAM since 2026-12-07 (two 16 MB tmpfs); saved sets in
  `/var/lib/dp200/saved_logs` (TODO 72).
- **Its own printer.cfg:** `[axis_twist_compensation]`, probe
  `z_offset` 2.618, `[input_shaper]` (X `2hump_ei` 87.4, Y `2hump_ei`
  39.0), `max_accel` 2500. numpy copied in by hand.
- **Cards:** the 4 GB card is inside as storage (its gap holds a kernel
  image for RAM boots). The 2 GB card is the rescue card: never write it.
- `/etc/dp200/model` holds its model ID by hand (`3DP200Q`): the
  mainline kernel cannot read Sindoh's database.
- How to test and switch builds: [dev_printer_testing.md](dev_printer_testing.md).
- Not yet: the end-goal installer (stages 6-9).

### Work DP200

- Runs v0.1.2 test payload `0be1aace` (build `0e557d4`) with an SD
  storage card in. Its printer.cfg has no `[axis_twist_compensation]`.
- Release folder with every payload: `D:\DP200\kernel\out\release\` on
  the PC.

### 1X

- Boot: `/userdata/klipper/BOOT_COLD` is set, so every power-on starts
  our system (ready on Wi-Fi about 35 s later). `BOOT_STOCK_ONCE` (the
  screen's POWER -> SINDOH) gives one stock boot. The SD card is out.
- Network on a cold start is ours (the DP200's scripts, saved networks
  under the root's `etc/dp200/`).
- Scripts live in `/userdata/klipper/root/stage/`. Power off ends on
  the "safe to turn off" screen; the power board cuts power only after
  a 3 s hold of the front button.
- Limits: 197 mm/s, `max_accel` 2500; Z zero by paper test; X in the
  stock and slicer frame (0 at the bed's left edge).
- Install, update and uninstall sticks: written and PC-tested, none has
  run on a 1X (TODO, "1X install leftovers").
- Plans: [1x_port_plan.md](1x_port_plan.md),
  [1x_install_plan.md](1x_install_plan.md); stock facts in sindoh
  `docs/1x.md` and `docs/1x_stock_routines.md`.

### 2X

- Start after a stock boot: mount partition 4 at `/tmp/k2x`, then
  `X1_ROOT=/tmp/k2x/root sh /tmp/k2x/root/stage/x1_stage4.sh start ...`
  and `X1_ROOT=/tmp/k2x/root sh .../x1_web.sh start` (without `X1_ROOT`
  the scripts look in the wrong place and refuse).
- Stock's watcher is frozen by `x1_stop.sh` before any stock program is
  stopped. **Never define GPIO 69 on this board. No remote reboot.**
- Has: both heads homing, leveling as stock does it, tool change with
  parking and wipe, load/unload/clean per head, print macros, the
  PrusaSlicer profile (`install/slicer/2X_Klipper_PrusaSlicer.ini`),
  two-nozzle screen pages, the filament guide option.
- Camera 1280x720; a slow stream means the network, never a lower
  resolution (owner 2026-12-03).
- Stock's web status request wakes the printer and makes stock heat:
  check stock over SSH instead.
- Plan: [2x_port_plan.md](2x_port_plan.md); facts in sindoh `docs/2x.md`.

### Models without a unit

7X / 5X and the 3DWOX 1: configs derived from the firmware
(`klipper/config/x7/`, `klipper/config/3dwox1/`), nothing run on
hardware. A stock 3DWOX 1's survey report (2026-12-30) agrees with the
firmware reading, TMC2224 board included. [model_intake_results.md](model_intake_results.md),
[model_variants.md](model_variants.md), [7x_port_plan.md](7x_port_plan.md).

## Files on the dev PC (not in any repository)

`D:\DP200\backup\` holds the three checkouts (`klipper_port` = this
repository, `sindoh_kernel`, `sindoh_publish` = sindoh) and local,
never-published material; its `README.md` lists every folder. Backups
follow one naming rule, `<what>_<YYYYMMDD>`: `sd_card_backups\`,
`usb_stick_backups\`, `nand_images\`. Blind intake runs are in
`intake_runs\`. SSH keys are in `keys\`.

## Who owns what

One session coordinates: it alone drives the printers (deploys, NAND
writes), merges `TODO.md` and publishes. Others write and build in
their own area and report files and md5s.

| Area | Where the work lives |
|---|---|
| Coordination, printer access, macros and config, install, docs | this repo (`sindoh-klipper`), dev PC |
| Kernel and boot | build box `~/SINDOH-DEV`, served on 10.10.0.68:8098; the `sindoh-kernel` repo |
| Wi-Fi (8782 driver, firmware study) | build box; facts in sindoh-kernel `docs/wifi_88w8782.md` |
| Klipper code (UPC MCU port, stepping, host modules) | the fork `catawalks/klipper`, branch `sindoh-dp200`; pinned by `klipper/FORK`; rules in `klipper/README.md` |
| Touch screen app | `install/display/`; [touchscreen.md](touchscreen.md) |
| Other models' stock facts | the `sindoh` repo |

## Standing rules (short; the reasons are in the docs they point to)

- NAND: [nand_layout.md](nand_layout.md). Every NAND write needs the
  owner's OK; RAM-boot a kernel first.
- **Never home Z with anything on the bed** (Z homes upward).
- Motion or heat only with the owner present.
- 1X: only files inside `/userdata/klipper/` may be written without
  asking; never send Ctrl-C on its console; any connection to port 7126
  is the emergency stop.
- 1X/2X: never start a stock program under a CPU count other than four
  (stock would write SoC fuses).
- Check the printer is idle before restarting Klipper or the screen app.
- Never publish Marvell or Sindoh files, Wi-Fi networks, keys or serial
  numbers.
