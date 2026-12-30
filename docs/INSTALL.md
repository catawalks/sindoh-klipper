# Installing Klipper on a Sindoh 3DWOX DP200

> **Status: v0.1.0, a beta pre-release** (2026-11-20). Download it from the
> [Releases page](https://github.com/catawalks/sindoh-klipper/releases). Earlier
> builds of this installer have run on the owner's two printers (DP200 and
> a DP200Q-converted Stanley Model 1) on Sindoh firmware RODIN_200730_2;
> this exact build has not been installed on a printer yet (see the release
> notes). Read "Getting back to stock" before you start, and keep the
> stick with its backup.

## What you get

- **Klipper** firmware running on the printer itself. The two motion and I/O
  coprocessors of the DP200's Marvell chip become Klipper MCUs; nothing
  extra to buy.
- **Mainsail** web interface at `http://<printer-ip>/`, with the built-in
  camera.
- **The touch screen:**
  - temperatures and job progress;
  - lamp, preheat, filament load/unload, home, lower bed;
  - pause/resume/cancel and first-layer Z adjustment;
  - an emergency STOP (hold 1 s).
- **Before every print:** automatic bed mesh with the printer's own levelling
  probe, plus nozzle purge and wipe over the purge bin.

What changes on the printer:
- Klipper goes into a `/klipper` folder on the printer's own system flash,
  next to the Sindoh system.
- To make room, the Sindoh touch-screen app (`/app/SVN_GUI`) and Qt WebKit
  are removed. They are copied to your USB stick first and checked; the
  remover puts them back.
- One line is added to the start-up script.

The Sindoh kernel, its factory recovery area, the boot loader and the rest of
the Sindoh system are not touched, so you can switch back.

## You need

- A **DP200** (or the identical DP102, or a printer converted to
  DP200Q) on Sindoh firmware **RODIN_200730_2** (the 2020 update).
  Other versions and other Sindoh models (such as the 3DWOX 1) are not
  supported yet: the installer refuses them with a message.
- **Not the DP201** in v0.1.0 and v0.1.1: it runs the same firmware but
  is a PLA-only model **without a heated bed**. From the next release the
  installer recognizes it by its model ID and sets it up without the bed
  (`dp200_model_dp201.cfg`); that setup has **not been tried on a DP201**
  yet, so treat it as a test and watch the first homing. The same goes
  for the Korean **DP203** (`3DP203KQ`: the DP201's head and Z with the
  DP200's heated bed, `dp200_model_dp203.cfg`).
- A **USB stick**, FAT32, with **at least 400 MB free**. It holds the
  installer (about 85 MB) and receives a backup of the Sindoh app, Qt
  WebKit and Sindoh's sample prints (in `dp200_stock_backup/`, one folder
  per printer; the sample prints are new in the next release).
- The printer on **WiFi or Ethernet**, so you can reach the web interface.
  Find its IP on the Sindoh screen before installing, or in your router.

## Install

1. Copy the release's `_update_rodin` folder to the top level of the USB
   stick. It contains:
   ```
   _update_rodin/unmistakable_klipper_install.she
   _update_rodin/dp200_klipper_payload.tar.gz
   _update_rodin/dp200_klipper_payload.tar.gz.md5
   ```
2. Switch the printer on and wait for the Sindoh home screen. Plug the stick
   into the printer's USB port.
3. The screen shows **"Klipper install"** and checks the files (about a
   minute). **Touch the screen** to start.
4. It saves the Sindoh app and WebKit to the stick, removes them from the
   printer and unpacks Klipper. This takes 5–20 minutes. **Do not switch
   the printer off.**
5. When the screen shows **"DONE"**, pull the stick. The printer restarts
   into Klipper.
6. Open `http://<printer-ip>/` in a browser. Mainsail should show
   "Printer is ready".

**Keep the stick and its `dp200_stock_backup/` folder.** The remover uses
it to put the Sindoh app back. (Without it, the remover takes the app from
the printer's factory recovery area, an older version; Sindoh's update then
brings it up to date.)

If the screen shows **FAILED**, note the message, touch to reboot, and look at
`_update_rodin/dp200_klipper_install.log` on the stick. If it fails after
removing the Sindoh app, it deletes the partial `/klipper` and puts the app
back from the stick, so the Sindoh firmware starts as before.

## First-time setup (in Mainsail)

All of these are done from Mainsail's console. Clear the bed first.

1. **Z endstop and probe offset (paper test):**
   1. home with `G28`;
   2. run `LV_PROBE_CALIBRATE`;
   3. with a sheet of paper under the nozzle, lower it with
      `TESTZ Z=-0.1` (repeat; `TESTZ Z=+0.05` to go back up) until the
      paper drags;
   4. `LV_PROBE_CALIBRATE_SAVE` (it accepts the paper test and works out
      the offset itself; no number to type);
   5. `SAVE_CONFIG`.

   The touch screen's MOVE -> CALIBRATE -> PROBE OFFSET runs the same
   steps.
2. **Heater tuning:** run these, with `SAVE_CONFIG` after each:
   - `PID_CALIBRATE HEATER=heater_bed TARGET=60`;
   - `PID_CALIBRATE HEATER=extruder TARGET=210`.
3. **Bed mesh:** `BED_MESH_CALIBRATE`, then `SAVE_CONFIG`. A quick 4×4 mesh
   also runs automatically at the start of every print.
4. **Filament:** feed filament into the inlet, then run
   `LOAD_FILAMENT MATERIAL=PLA` (or use the touch screen).

Slicer start/end G-code:
```
PRINT_START BED=[first_layer_bed_temperature] EXTRUDER=[first_layer_temperature]
...
PRINT_END
```

## WiFi

If the printer was already on your WiFi with the Sindoh firmware, it stays
connected: the installer takes over the saved (password-protected) networks.

To join a different network, on the touch screen:
1. Tap **SYSTEM → WIFI → SCAN**.
2. Pick your network.
3. Type the password on the on-screen keyboard and tap **CONNECT**.

The screen shows the new address for Mainsail. For a network that doesn't
broadcast its name, use **HIDDEN**. If the printer can't reach Klipper, the
"Waiting for Klipper" screen also has a WIFI button.

## Everyday use

- **Touch screen:** after 10 minutes idle the screen goes dark; tap once to
  wake it.
- **Lamp:** `LAMP_ON`, `LAMP_OFF`, `LAMP_TOGGLE` (or `M355 S1/S0`).
- **Purge bin:** empty it when the console asks, then run `BIN_EMPTIED`.
- **Your settings** live in `printer.cfg` (Mainsail → Machine). Don't edit
  `dp200_printer.cfg`, `dp200_macros.cfg` or `dp200_model*.cfg`: they are
  replaced on updates.

## More room for G-code (from v0.1.1; not in v0.1.0)

In v0.1.0, G-code is stored on the printer's internal flash only, which is
small: delete old files in Mainsail when uploads start to fail. In the next
release (v0.1.2) an upload that does not fit is refused with a message that
names the files you have not used for the longest time.

From v0.1.1 a microSD card in the mainboard's slot, or a USB stick, can
hold the G-code instead:
1. On a PC, create a folder named `dp200_storage` at the top level of the
   card or stick (FAT32).
2. Put it in the printer **while it is off**, then switch on. Mainsail's
   file list is now the `dp200_storage/gcodes` folder, and shows its free
   space.

Good to know:
- It is picked up only at power-on, and it must **stay in while the
  printer is on**: pulling it during a print stops the print.
- Without the card or stick, the printer goes back to its internal
  storage (files uploaded to one are not visible on the other).
- A card is tried before a stick. A stick takes the front USB port, which
  the accelerometer for input shaping also uses.
- Remove Klipper with the remover of the same or a newer release.

## Updating

Put a newer release's `_update_rodin` folder on a stick and plug it in. The
installer sees the existing installation and offers **UPGRADE**. Your
`printer.cfg` (calibration, mesh, PID) is kept.

## Getting back to stock

- **Back to the Sindoh firmware:** put `unmistakable_klipper_remove.she`
  (the release's remove download) in `_update_rodin/` on the stick that
  has the `dp200_stock_backup/` folder; take the install files out of
  that folder first.
  Plug it in and touch to confirm. It restores the Sindoh start-up, deletes
  `/klipper` and puts the Sindoh app and WebKit back. **`/klipper` holds
  `printer.cfg`** (your calibration): download it from Mainsail first if you
  want to keep it.
- **Full factory reflash:** put the remove script next to Sindoh's own
  RODIN_200730_2 update files in `_update_rodin/`. The remove script runs
  first, then the Sindoh update reflashes the printer as usual.

## For maintainers: building a release

On a printer running the development setup (Debian root on the SD card):

```
sh /mnt/sd/usr/src/dp200/klipper_port/install/usb/make_payload.sh /mnt/sda1/_update_rodin
sh install/usb/pack_she.sh install/usb/unmistakable_klipper_install.sh /mnt/sda1/_update_rodin
```

`pack_she.sh` encrypts the installer the way Sindoh's update mechanism
expects. The DP200 family's update key is built in (checked on a Sindoh
DP200 and a Stanley Model 1); `-k crypto_key.dat` uses another printer's key
instead. Releases ship the `.she` files already packed (owner,
2026-11-20), so users only copy the folder to a stick.

Rehearse an installer without touching the flash (no screen, no reboot; it
unpacks into `/mnt/sd/dryrun_root`):

```
DRY_RUN=1 sh install/usb/unmistakable_klipper_install.sh /mnt/sd/payload
```

Details: [usb_installer.md](usb_installer.md),
[internal_firmware_plan.md](internal_firmware_plan.md),
[touchscreen.md](touchscreen.md),
[sd_boot_plan.md](https://github.com/catawalks/sindoh-kernel/blob/main/docs/sd_boot_plan.md), [docs/history/kernel_research.md](https://github.com/catawalks/sindoh-kernel/blob/main/docs/history/kernel_research.md).
