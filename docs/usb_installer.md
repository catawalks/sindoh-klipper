# USB stick installer: how it works

Goal: owners of a Sindoh DP200 install or remove Klipper by plugging in a USB
stick, with no serial console, PC tools or Linux knowledge.

## The stock mechanism (verified 2026-10-18)

1. mdev runs `/usr/sbin/media.connect` for any `sd[a-z]` device (hotplug, and
   at boot from `/etc/profile` if `/dev/sda1` exists). It mounts the stick as
   **vfat** on `/mnt/sda1` and calls `/app/auto_update.sh`.
2. `auto_update.sh` derives `KEY` from `/app/crypto_key.dat`
   (`openssl des3 -d -salt -k "" | tar -xjO`).
3. Every `/mnt/sda1/_update_rodin/unmistakable*.she` is decrypted
   (`openssl des3 -d -salt -k $KEY | tar -xj -C /tmp`; the trailing "e" is
   dropped from the name) and executed as root with the folder as `$1`.
   A failing script aborts the rest.
4. Then `_update_rodin/update.she` (the OEM full flash: `image.bin/.app/.logo`
   = DES3 tar(.bz2) with .md5; kernel to `/dev/mtd0`, rootfs/app via tar or
   rsync) runs if present.

The OEM 2020 update (`Manufacturer_Firmware_Updates/…RODIN_200730_2.zip`) and
the owner's "Model 1 converter" (`Model_1_Converter/` in catawalks/sindoh,
2025) both use step 3.
Both run in stock mode and in Klipper mode, because media.connect belongs to
the stock kernel/BusyBox side.

## Update 2026-11-02: the stock root (mtd6) is the NAND target

Agreed with the owner for a first release on the **stock 3.2 kernel**:
Klipper goes into `/klipper`, a directory on the stock root (mtd6, UBIFS),
written through Sindoh's own NAND driver. **mtd5 (the factory recovery set),
mtd0, the U-Boot blocks and the env are never touched** (the mtd5 target
below is dropped: it erased the recovery set).

- **Room:** mtd6 has 264 MB, 54 MB free on stock. The installer deletes only
  `/app/SVN_GUI` (93 MB, Sindoh's touch-screen app; Klipper's screen replaces
  it), after copying it to the stick (`dp200_stock_backup/`, md5-checked).
  The rest of the stock system stays: auto_update.sh and its key, upc.ko,
  Wi-Fi, BusyBox, the Qt browser libraries. Since 2026-11-24 (owner's
  OK) it also moves Sindoh's **sample prints** (`/examples`,
  `/examples_P`, `_E`, `_EH`, `_Stanley`; `/examples_U` on a 3DWOX 1) to
  the stick (`EXAMPLES.tar`): only the Sindoh app lists them. The space
  check counts a third of their size (G-code text, compressed by UBIFS).
- **Size (measured on the printer):** `runtime.exclude` now also drops perl,
  git, apt, iconv tables, pip/setuptools, compiler leftovers and this
  printer's `/var/backups` and `/root`. Runtime 235 MB, payload 84 MB gzip;
  UBIFS zlib estimate block by block (`ubifs_est.py`): 103 MB. About 44 MB
  stays free for G-codes. New files are written with `compr=zlib`
  (remount); the stock files stay LZO.
- **Checks before any change:** DP200-family hardware (`/app/upc.ko`), kernel
  `3.2.0-g67a8e16` (Sindoh 2020 firmware, the build upctool and cdc-acm.ko
  are tested on; DP200 and Stanley Model 1 alike), mtd6 = "filesystem" as
  the UBIFS root, space, room on the stick for the backup, payload md5.
- **On failure** after the backup: `/klipper` is removed and SVN_GUI,
  WebKit and the sample prints are copied back, so the stock firmware
  boots as before. The remover puts the sample prints back too (they are
  optional: a missing or damaged `EXAMPLES.tar` only shows a message).
- **Backups per printer and firmware:** `dp200_stock_backup/<eth0 MAC>/`
  holds SVN_GUI.tar, WEBKIT.tar and EXAMPLES.tar (+ .md5, files
  fingerprint for the first two) and
  `FIRMWARE` (Sindoh's version, e.g. RODIN_200730_2, read out of
  `/snapshot_version.sh` without running it). A backup that doesn't match
  the printer's app is the same printer on another firmware (a Sindoh
  update since the last install): the installer shows both versions and,
  on a touch, renames the old folder to `<MAC>_<firmware>` (kept) and makes
  a new backup. Pulling the stick cancels.
- **Boot:** `dp200-boot.sh` starts `/klipper/dp200/dp200-start.sh`;
  `etc/dp200/on_nand` keeps the logs in RAM.
- **Remove:** `unmistakable_klipper_remove.she` restores the hook, deletes
  `/klipper` and puts SVN_GUI and WebKit back from the stick (md5-checked).
  Without a stick backup it uses the factory app from the mtd5 recovery set
  (read-only), and says to run Sindoh's update for the latest app.
- **Stick layout** (the folder that should run is renamed `_update_rodin`):
  ```
  _update_rodin_KlipperInstall/unmistakable_klipper_install.she
                               dp200_klipper_payload.tar.gz (+ .md5, .size)
  _update_rodin_KlipperRemove/unmistakable_klipper_remove.she
  dp200_stock_backup/<MAC>/SVN_GUI.tar, WEBKIT.tar, EXAMPLES.tar, FIRMWARE   written by the installer
  dp200_stock_backup/<MAC>_<firmware>/    an older backup, set aside
  ```

## Tested on the test printer (2026-11-02) and what it taught

Install from the stick (twice), pull-to-cancel at the INSTALL prompt, a
boot without the SD card, remove with the stick backup, remove with the
mtd5 fallback; each time the stock UI or Klipper came back as expected.
Findings, all fixed:

- **Pulling a stick kills `tinydebug`.** Sindoh's `media.connect` (USB
  removal) unmounts the stick and runs `kill -9` on every tinydebug,
  including the `keywait` that waits for the confirm touch. A pulled stick
  started an upgrade once. Now only keywait's exit 0 (a touch) with the
  stick still present counts; 137 (killed) cancels or asks again.
- **Our touch screen kept reading touches** under the installer's messages:
  it is stopped first and started again on a cancel.
- **Entropy on NAND** (kernel 3.2, OpenSSL 3): Moonraker and the screen
  hung on the boot logo; fixed by `dp200-entropy.py` (seed file).
- **nginx** needed `/var/log/nginx` (logs are RAM on NAND).
- **`tinydebug` lines are Qt labels and render HTML:** colored titles
  (`<font color=...>`); about 21 characters fit on a line.
- **Stock `ubiattach`/`ubidetach` need the control device:**
  `ubiattach /dev/ubi_ctrl -m 5 -d 2`.
- **A tar stream's md5 is not a file-set identity** (directory order changes
  after a restore): backups are matched by a fingerprint of the per-file
  md5s (`SVN_GUI.files.md5`).
- **Space:** the 80 MB payload took 106 MB of the root; removing SVN_GUI
  freed 79 MB (not its 93 MB du size). 27 MB stays free.
- **mtd5 fallback:** the recovery set's SVN_GUI is the factory 2017 one
  (491 files; the 2020 one has 1260). With the 2020 firmware it starts and
  shows the stock home screen; Sindoh's 2020 update matches it again.

## More room on the stock root: Qt WebKit (2026-11-02)

The NAND install leaves ~27 MB free. Of the stock libraries (readelf on the
printer):
- `libQt5WebKit` (20 MB) and `libQt5WebKitWidgets` are needed only by
  `/app/appBrowser`, Sindoh's touch-screen browser, which only shows the
  SVN_GUI pages the install already removes. Removing them (backed up and
  restored with SVN_GUI) would give ~48 MB free.
- ICU (`libicudata` 18 MB, `libicui18n`, `libicuuc`) must stay:
  `libQt5Core` needs it, and `tinydebug` (every installer and Sindoh update
  message) uses QtCore, QtGui and QtWidgets. So do `UIManager` and the
  Qt plugins in `/usr/lib/qt` (linuxfb).
Done (2026-11-02, owner's OK): the installer removes WebKit after SVN_GUI,
backed up to the stick as `WEBKIT.tar` (+ `.md5`, `.files.md5`); undo and
the remover put it back, from the stick or else from the recovery set
(`update.tar.bz2` holds the same two libraries, md5-identical). Measured:
deleting WebKit frees 12.9 MB of flash (it is stored compressed), so a
NAND install should leave ~40 MB free. Tested on the test printer: the
backup commands, then the remover's mtd5 fallback restoring WebKit
(fingerprint identical, the stock browser starts).

## Room for G-code, and a card or stick for it

**Where G-code goes.** Into `printer_data/gcodes` on the internal flash
(about 40 MB free after an install), or onto a microSD card or USB stick
that has a `dp200_storage` folder (`dp200-storage.sh`, picked up at
power-on only; for users: [INSTALL.md](INSTALL.md)). Only the stick
install does this; our mainline root does not mount a card for G-code yet.

**An upload that does not fit is refused** by a small Moonraker component
of ours, `install/moonraker/dp200_storage.py` (section `[dp200_storage]` in
`dp200_moonraker.conf`; `make_payload.sh` and `tools/payload_repack.py` put
the file into Moonraker's `components` folder, Moonraker's own files stay
as they are). Written 2026-12-30 and tested on a PC inside the real
Moonraker of the v0.1.2 payload (`install/moonraker/test_dp200_storage.py`), then on
the dev DP200 (our kernel, G-code on the internal flash): a 70 MB file was
stored in 24 s, one that did not fit was refused with the reason after
58 s, a canceled one was cleaned up. Not tried: a card or stick in use, an
upload during a print.

- *Moonraker by itself* has no setting for this (`max_upload_size` is a
  fixed number, 1024 MB). It takes the whole file into `/tmp` first, which
  on our root is a RAM disk of 64 MB, and moves it afterwards. When `/tmp`
  or the flash is full, the connection breaks off without an answer, and
  the part that arrived stays in `/tmp` until the next reboot; so does the
  part of a canceled upload. By that a file above about 64 MB cannot be
  uploaded at all, with a card in or not (from the code and the PC test,
  not tried on a printer).
- *With the component*, uploads are collected in `.upload_tmp` on the file
  system that holds the G-code, so `/tmp` is no limit and the last step is
  a rename. An upload is refused when it would leave less than `reserve_mb`
  (15) free: before it starts when it cannot fit, otherwise while it is
  written. The part that arrived is deleted, also after a cancel or a power
  cut. Files up to 1 MB may use the reserve and always go through the
  internal flash, so `printer.cfg` can still be saved when the flash is
  nearly full or the card was pulled. Uploading a file again under the same
  name needs room for both until the new one is complete.
- *Any other write error* (a card that was pulled) is answered with HTTP 500
  and its reason.
- *G-code is stored compressed* on the internal flash (UBIFS: 29 to
  38 % of its size, estimated on a PC with zlib on 4 KB blocks of the sliced
  files we have; LZO, which the stock mount uses, takes somewhat more), and
  UBIFS counts free space as if it were not. So a file larger than the free space
  shown can fit; on the flash only the check during the upload decides,
  after a sync.
- *A refusal takes time.* The check needs a sync, and the flash is slow
  (16 MB of random data took more than 75 s on the dev DP200), so nginx
  waits up to 15 minutes for the answer; with its usual 60 s the browser
  got "504 Gateway Time-out".
- *The message:* the answer is HTTP 507 with the reason (how each slicer
  shows it was not checked). It comes when the file has been sent to its
  end, because an earlier answer reaches a browser as a broken connection.
  Mainsail 2.19 only says "Cannot upload file!" for any failed upload,
  so the reason also goes out as a console error line: by its code,
  Mainsail pops it up on every page but the dashboard and the console,
  where it is in the console. It names the three G-code files that were not
  used for the longest time.
- *Nothing is deleted automatically.* `GET /server/dp200_storage/status`
  gives the free space, the reserve and the files longest not used, without
  the one being printed and those in the job queue.
- *Not checked:* DUPLICATE and copies in Mainsail, and `.ufp` files, which
  are unpacked after the upload.
- *nginx* keeps an upload on the flash too (`/var/lib/nginx`) before it
  passes it on, unless its site file says `proxy_request_buffering off`.
  Without that line a file from Mainsail needs its room twice, and on a
  full flash nginx answers with its own error. The installer's site file
  has the line since 2026-12-30.

**Logs do not go to the card.** They are in RAM, with sets saved on the
flash at every stop and Klipper error, so a card would only add the lines
before a power cut or freeze, and the running Klipper and Moonraker would
depend on a card that can be pulled.

`dp200-storage.sh` leaves one line for the touch screen in
`/run/dp200/storage`: `used SD card`, or `unused USB stick: read-only`
(test: `install/moonraker/test_storage_mount.sh`).

## Our installer (install/usb/)

| File | Role |
|---|---|
| `unmistakable_klipper_install.sh` | Runs from the stick. Takes over the touchscreen (`/app/display.sh`, `tinydebug keywait`), checks the payload md5, SD card (ext2/3/4, free space) and that `/app/upc.ko` exists. Asks for a touch to confirm. Stops a running stack (upgrade), unpacks the payload to `/mnt/sd`, keeps an existing `printer_data/config`, runs `hook_install.sh`, then asks for a touch to reboot. |
| `unmistakable_klipper_remove.sh` | Restores the stock boot (`/etc/profile.stock`, removes `/DEBUG_MACHINE`). The SD card content stays. |
| `pack_she.sh` | Packs a `.sh` into `.she` (`tar cjf` + `openssl des3 -salt -md md5`). The DP200 family's update key is built in; `-k crypto_key.dat` uses another key. Self-verifies. |
| `make_payload.sh` | Builds `dp200_klipper_payload.tar.gz` (+ .md5) from a working printer's SD card with GNU tar from the Debian root, minus logs, database, caches and test files. |

Stick layout:
```
_update_rodin/unmistakable_klipper_install.she
_update_rodin/dp200_klipper_payload.tar.gz
_update_rodin/dp200_klipper_payload.tar.gz.md5
```
(Uninstall stick: only `_update_rodin/unmistakable_klipper_remove.she`.)

Verified: both scripts packed on the printer with its own openssl and key,
then decrypted exactly the way auto_update.sh does it, are byte-identical,
and pass `sh -n` in the stock BusyBox. **Not yet run end-to-end.**

## Revert to stock (OEM) with one stick (user request 2026-10-19, lower priority)

auto_update.sh runs every `unmistakable*.she` **before** `update.she`, so one
stick can do a complete revert:
```
_update_rodin/unmistakable_klipper_remove.she   (ours)
_update_rodin/update.she, image.bin, image.app, image.logo, *.md5,
             snapshot_version.sh, other unmistakable_*.she  (Sindoh's OEM update, unchanged)
```
The remove script removes the hook (/etc/profile.stock, /DEBUG_MACHINE). When it
sees `update.she` next to it, it returns without rebooting, so the OEM update
flashes the stock kernel and /app right after it. Without OEM files it just
restores the stock boot and reboots. TODO once Klipper lives on NAND (mtd5):
the remove script should also offer to write back the mtd5 backup that the
installer saved to the stick (`nandwrite`), so the "recovery" partition
returns to factory content. Not tested yet.

## Open items before giving it to others

- **microSD card:** does every DP200 have one, and how is it formatted from
  the factory? This unit's card is ext4, 3.6 GB. If stock cards are vfat, the
  installer needs a format step (check that mke2fs/mkfs.ext* exists on the
  stock side). The payload needs ~2.2 GB unpacked.
- **Payload size vs FAT32:** single files must stay under 4 GB (the expected
  ~0.6–0.8 GB gzip is fine).
- **Firmware versions:** tested only on RODIN_200730_2 (kernel 3.2.0-g67a8e16,
  no CONFIG_ARM_THUMB, so armel userland). Other versions should be checked
  (`/snapshot_version.sh -v`).
- **Per-printer state:** the payload must not carry this printer's Moonraker
  database or logs (excluded). The config is the generic printer_dp200.cfg plus
  macros, so offsets and PID are calibrated on each printer.
- **Updates later:** the same stick mechanism can deliver upgrades (the installer
  detects an existing install and keeps the config).
- **End-to-end test plan** (user at the printer): make the payload, put the
  remove .she on a stick and test it (stock boot comes back), then the install
  stick (Klipper boots without a serial console).
