# Model variants: what picks each one's config

Every Sindoh model ID (the `MachineTLI` in `/app/nvram/karas.db`) and
board, and what our installers, sticks and start scripts do with it. The
IDs and the stock programs' model codes are in
[sindoh: model_ids.md](https://github.com/catawalks/sindoh/blob/main/docs/model_ids.md);
this page holds only the port's side. Read 2026-11-30 / 12-01.

| Line / board | Variants (IDs) | What differs in the stock firmware | What picks it on our side | State |
|---|---|---|---|---|
| DP200 (`RODIN_`, 88PA6170) | DP200, DP102, DP200Q, ESUN China (`3DP200C`), Stanley Model 1 (`ST3DP1`), Leon 3D | nothing in motion (only the family bits are tested); logo, language, units by brand | `install/usb/unmistakable_klipper_install.sh`: `FAMILY=dp200` | in use |
| | DP201, DP202, `ORAL3DQ`, `RDPL*`, `3DPL*` ("Rodin E") | no heated bed, its own head and Z | `FAMILY=dp201` (`dp200_model_dp201.cfg`, `printer_dp201.cfg`) | untested |
| | DP203 (`3DP203KQ`, "Rodin EH") | DP201 head and Z, DP200 bed | `FAMILY=dp203` | untested |
| | any other ID | stock: counts as a DP201 | **refused** by the installer (safer than stock's default) | |
| 3DWOX 1 (`RODUP_`, 88PA6170) | `3D1*`, `3DP103`, `RDPU*`, any other ID; Japan / Mimaki 3DFF-222 (`3D1JQ`, `3D1JH`) | the ID changes only the cartridge chip check (Mimaki: its own cartridges, materials 0/1/13); **the driver board** (board-select GPIO 64) changes motor currents (Trinamic: forced 99; Allegro: database), microstep pins, the TMC set-up and speeds | `klipper/config/3dwox1/`: `printer.cfg` includes `3dwox1_board_trinamic.cfg` or `3dwox1_board_allegro.cfg` (by hand; a TMC2224 answering on ttyS2 is the safer test until the pin's sense is read) | no installer yet; one unit (Trinamic) runs it |
| 1X (`ROD1X_`, board `1X_r1`) | `3D1X*`, `3DP302*`, `RD1X*` | none by brand | the 1X stick and install: board `1X_r1`; `x1_machine_cfg.sh` (motor currents) | in use |
| 2X (`PRIME_`, boards `TOC` = Prime_r1, `Prime_r2`) | `3D2X*`, `3DP303*`, `RDPR`, `RDPP*`, Leon (`LEON3D2XQ`), RIZE 2XC (`B101500`, `B101500H`, `RIZE2XCKH`); any other ID counts as a 2X | the program tests no brand or OEM bit; **per printer: Y 80.402 or 80.160 steps/mm by the serial number**; **the board picks pins** (r2: fans 112/113, extruder sensors 121/120, power key 116) | `x1_stage4.sh` on any board but `1X_r1`/`H_r1` runs `x2_machine_cfg.sh` -> `x2_machine.cfg`: `x2_board_r2.cfg` on `Prime_r2`, the Y steps by the rule (tested on the owner's 2X: older unit, 80.402) | r1 in use; r2 untested |
| 7X / 5X (`RODNH_`, board `H_r1`) | 7X (`RODIN-HH`, `3D7X`, `3D7XPA`; any other ID), 5X (`RODIN-HL`, `3D5X`), RIZE 7XC (`B101501`) | 5X: print area X 20-370, Y 20-370, Z 352.5; RIZE: the OEM bit changes no limit (print area, travel, speed, temperature: run c, refuted with addresses); it gives high motor power always, accepts Rize cartridges besides Sindoh's (a Sindoh 7X/5X refuses them), refuses RZCB/RZGF on a type-1 nozzle, makes the nozzle end check a cleaning reminder at 1000 m, and changes two screen messages; 3D7XPA and unknown IDs are a 7X in every routine; per printer: step factors, motor currents, high motor power by the serial number | `x1_stage4.sh` on `H_r1` runs `x7_machine_cfg.sh` -> `x7_machine.cfg`: the 5X's print area on `3D5X`, step factors, motor currents, high power (RIZE or the serial rule) | not run on a unit |
| 30X (`RDSTF_`) | | update cannot be decrypted (key unknown) | nothing | blocked |
| "Myron" boards (`M_P_r1`, `M_H_r1`) | | named in the 1X/7X update scripts; device trees only, no firmware of theirs | nothing | blocked |
| F1 ECO (Yangpan, `3DF1ECOKQ`) | | a DP200-family bit (`0x04000000`) in the stock program; no firmware or hardware facts of its own | refused by the DP200 installer (unknown ID) | blocked |

## The name Mainsail shows

Mainsail shows its own "Printer Name" (Settings -> General, kept in
Moonraker's database) and, when that is empty, the hostname: "granite2"
on the 1X/2X/7X (stock's kernel) and "dp200-klipper" on the DP200.
`install/display/printer_name.py` fills it in from the model ID at every
start, **only if it was never set** (a name the user typed or cleared
stays): "Sindoh 3DWOX DP200", "Stanley Model 1", "Leon 3D", "Mimaki
3DFF-222", "Sindoh 3DWOX 1X", "RIZE 2XC", "Sindoh 3DWOX 5X" and so on,
by the stock programs' ID tables. An unknown ID gets no name. The ID
comes from `/run/dp200/stock_info` (start scripts, from karas.db) or,
under the mainline kernel, `/etc/dp200/model` (written by the DP200
installer). The hostname is left alone.

Serial numbers are private: the machine scripts read the column only to
evaluate a stock rule and keep a yes/no; the number is never written or
shown.
