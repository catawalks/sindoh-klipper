# The touch screen app

The DP200's built-in panel runs our own small app in Klipper mode:
`install/display/dp200_screen.py` (Python with Pillow, drawing straight
to the framebuffer). It talks to Moonraker on the printer itself, so it
shows the same state as Mainsail. This page describes it as it is; how
the choice was made (KlipperScreen and the other options) is in
[history/touchscreen_options.md](history/touchscreen_options.md).

## How it runs

- Started as the `screen` service by `rc.dp200`, as root inside the
  Debian root. `SCREEN_ENABLED=0` in `/etc/dp200/screen.conf` turns it
  off. Sindoh's own UI is stopped while Klipper mode runs, so the panel
  is free.
- Its own settings (screen timeout, custom macro buttons) are saved in
  `/etc/dp200/screen_settings.json`.
- `python3 dp200_screen.py --demo FILE` draws a page into a PNG without
  a panel. The `test_dp200_*.py` files next to it are PC tests.
- Wi-Fi setup is in `dp200_wifi.py`, port and IP settings in
  `dp200_net.py` ([wifi.md](wifi.md), [network.md](network.md)).

## Rules the app follows

- Anything that moves or heats asks for confirmation first.
- **STOP** is at the bottom right of every page: an emergency stop,
  held for 1 second. It works in every state, also while another
  command runs ("Running: ..."); the request goes out from its own
  thread. The panel can report a short lift during a long hold: a
  finger back on STOP within 0.3 s continues the same hold (2026-11-24:
  without this, STOP never fired during a CANCEL).
- A touch that starts within 0.1 s of a lift, at the same spot, is a
  panel bounce and is ignored (it ran buttons twice). Every G-code
  button press is written to `/var/log/dp200_screen.log` with how long
  it was held.
- The status is fetched again as soon as a command ends, and the paper
  test's height is part of what triggers a redraw.
- A redraw writes only the pixels that changed. So that whatever another
  program drew on the panel goes away (the installer's messages), the
  whole screen is written again at every touch, every 5 s in the app's
  first minute and every 60 s after that (2026-11-25). After a cancelled
  stick install the app writes `/run/dp200/screen.drawn` once it has
  drawn; the installer then ends its own message window and writes
  `/run/dp200/screen.repaint`, and the app repaints at once.
- Before a print it asks whether the bed is empty (Z homes upward).
- After the timeout without a touch the image goes black, and the first
  tap only wakes it. The backlight itself cannot be switched off.
- A short press of the front power button opens the POWER page. Holding
  it makes the printer's power controller cut the power by itself; the
  app can only warn.

## Pages

| Page | What is on it |
|---|---|
| Home | Temperatures and state; JOB, LAMP, FILAMENT, PREHEAT, MOVE, MACROS, SYSTEM, COOL DOWN. A paused print shows RESUME and CANCEL here. |
| Print (shown by itself during a print) | Progress, PAUSE / RESUME, CANCEL, Z baby-stepping in 0.025 mm steps, LAMP, OBJECTS (cancel one object of the print). |
| Starting | The "bed empty?" question and the start of the print (heat, home, mesh, purge), with CANCEL. |
| Filament | LOAD, UNLOAD, UNLOCK, DRYER, and GUIDE where Klipper has the command `FILAMENT_GUIDE` (DP200, 3DWOX 1, 1X, 2X): lit = Sindoh's clip-on filament guide is fitted and the opening-port switch pauses a print at runout; turning it on asks first, off is one tap. LOAD and UNLOAD ask for the material (it sets the nozzle temperature) or a CUSTOM temperature, show their steps while running, and on a stop (jam, filament not grabbed) offer TRY AGAIN or UNLOAD. |
| Bin | After the purge bin is emptied: DONE resets the count. |
| Macros | Buttons for the owner's own macros; EDIT picks which macros get a button. Each asks before it runs. |
| Preheat | Material presets and COOL DOWN. |
| Move | HOME, JOG (X, Y, Z by 0.1 / 1 / 10 / 50 mm; the config macro `JOG`), LOWER BED, BED FORWARD, CLEAN (nozzle), EMPTY BIN, BED LEVEL, CALIBRATE (Z HEIGHT and PROBE OFFSET paper tests, PID TUNE, INPUT SHAPING), MOTORS OFF. |
| Bed level | PROBE the bed and show how far to turn each screw, in eighths of a turn. |
| Calibrate | Z HEIGHT and PROBE OFFSET (the paper test: +1.0 / +0.5 / +0.1 / +0.025 over -1.0 / -0.5 / -0.1 / -0.025, the new height shown as soon as it is sent; ACCEPT, then SAVE / DISCARD), PID TUNE (nozzle or bed), INPUT SHAPING (with a USB accelerometer: [input_shaping.md](input_shaping.md)), SAVE Z OFFSET. |
| Dryer | Use the heated bed as a filament dryer: START, STOP DRYING. |
| System | KLIPPER (restart), NETWORK, DISPLAY, INFO, UPDATE, POWER. |
| Network | Addresses of both ports, Wi-Fi scan and saved networks (PREFER, FORGET), an on-screen keyboard for the password, DHCP or STATIC with a number pad. |
| Display | TIMEOUT (1 min to never) and CONSOLE (the kernel log, full screen). When the printer has been idle (no print, heaters off) and untouched for the timeout, the screen program runs the config macro `SCREEN_TIMEOUT`, and `SCREEN_WAKE` at the next touch. As shipped the screen goes black and the case lamp goes off, and the lamp returns to its old brightness on waking. To change that, repeat `[gcode_macro SCREEN_TIMEOUT]` in printer.cfg with `variable_lamp: 0` (lamp stays on) or `variable_display: 0` (screen stays on), or replace the two macros. |
| Info | Build and versions, the stock firmware version, storage. |
| Update | Mainsail through Moonraker's updater: CHECK NOW, UPDATE. |
| Power | SHUT DOWN, REBOOT, KLIPPER, SCREEN OFF. On our kernel, with a Sindoh update stick plugged in, TO STOCK reverts the printer to Sindoh's firmware after two confirmations. |
| Error | Shown when Klipper is shut down or cannot start, with the message and the buttons that help (restart, network). |

## What a model's macros provide

One screen program serves every model. It has no per-model routines: a
button sends a command, and the model's macro file
(`dp200_macros.cfg`, `x1/x1_macros.cfg`) makes that command do the right
thing on its hardware. A button whose command the config does not define
is greyed out and says "not set up yet". For a new model, write these:

| Command | The screen sends it for | Notes |
|---|---|---|
| `LOAD_FILAMENT TEMP=<C>` | FILAMENT, LOAD | The screen always passes the temperature of the chosen filament as `TEMP=`. A macro may also accept `MATERIAL=` for use from the console. |
| `UNLOAD_FILAMENT TEMP=<C>` | FILAMENT, UNLOAD | As above. |
| `CARTRIDGE_RELEASE` | FILAMENT, UNLOCK | Cartridge latch. |
| `FILAMENT_DRY`, `FILAMENT_DRY_STOP` | FILAMENT, DRYER | |
| `CLEAN_NOZZLE` | MOVE, CLEAN | Counts a purge. |
| `EMPTY_BIN`, `BIN_EMPTIED` | MOVE, EMPTY BIN | Purges are counted in `save_variables` `bin_count`. |
| `JOG AXIS=<X/Y/Z> D=<mm>` | MOVE, JOG | Refuses an axis that is not homed, stops at the limits. |
| `PRINT_START` variables `steps` and `step` | the "Starting print" page | `steps` is a list of step names in the order the start runs them, `step` the index of the running one (the macro sets it with `SET_GCODE_VARIABLE` as it goes; 0 while the bed question is open). The page lists them and marks the running one. A model without these variables gets the DP200's fixed list, with the step guessed from temperatures. |
| `BED_FORWARD` | MOVE, BED FORWARD | Only Y moves (homes Y first if needed, never Z: a part may be on the bed). Refuses while printing. |
| `G28`, `BED_CLEAR` | MOVE, HOME | Z homing needs `BED_CLEAR` first. A homing that was refused waits 5 minutes for the answer: YES (`BED_CLEAR`) starts it, NO cancels it. |
| `BED_LEVEL SCRUB=<0/1>` | MOVE, BED LEVEL, on a model without a mesh probe | Three touches with the nozzle. The page shows the macro's `M117` line while it runs, then reads the result from the macro `_LEVEL`: `back`, `fl`, `fr` (touch heights), `click` (mm per wheel click), `cw_raises`, `ok`. A model that defines `BED_MESH_CALIBRATE` gets the DP200's mesh-and-screws page instead. |
| `SCREEN_TIMEOUT`, `SCREEN_WAKE` | the idle timeout | `variable_display`, `variable_lamp` say what goes dark. |
| `LAMP_TOGGLE` | LAMP | |

**Say what you are doing.** A routine that takes more than a few seconds
(load, unload, cleaning, anything that waits for a heater) announces each
step with `M117 <text>`. The screen's running page shows that line with
the nozzle temperature, and Mainsail shows it too, so nobody waits in the
dark. Rules:

- One short line per step, in plain words, naming a temperature the step
  waits for: `M117 Heating the nozzle to {temp|int} C`.
- Put `M400` before an `M117` that follows queued moves (`G1`, `G4`).
  Klipper reads ahead, so without it the line changes while the previous
  step is still moving.
- End the routine with a bare `M117`, which clears the line.
- Keep the steps in the order they happen; the screen shows only the
  current one.

The steps used so far, for the same wording on the next model: "Homing X
and Y", "Moving to the purge bin" (1X: "dump bin"), "Heating the nozzle
to N C", "Feeding to the extruder", "Feeding on while the nozzle heats",
"Waiting for the nozzle to reach N C", "Feeding to the nozzle", "Purging
into the bin", "Wiping the nozzle", "Pulling the filament out of the
nozzle", "Pulling the filament back".

Before `M117` existed in the macros the page guessed the step from the
homing state and the temperature; it still does when a macro sends no
line.

## The panel and touch controller (measured on the printer)

| | |
|---|---|
| Display | `/dev/fb0`, 800×480 at 60 Hz, 16 bpp RGB565 little-endian, stride 1600 |
| Mounting | **Portrait, 480×800 as the user sees it.** The app draws 480×800 and turns it 90° clockwise before writing: portrait (u, v) = fb (x = 799 − v, y = u). |
| Pages | Under the stock kernel the framebuffer is 800×960 virtual (two pages); the app writes both. |
| Touch | Rohm BU21029 (resistive, I²C). `/dev/event0` under the stock 3.2 kernel, `/dev/input/event0` under ours ([sindoh-kernel: touch_bu21029.md](https://github.com/catawalks/sindoh-kernel/blob/main/docs/touch_bu21029.md)). |
| Touch events | Multitouch protocol A only: ABS_MT_POSITION_X/Y, TRACKING_ID, TOUCH_MAJOR. No BTN_TOUCH. An empty frame, or about 0.3 s of silence, means the finger was lifted. |
| Event format | Under the stock kernel the 16-byte time32 `input_event`, so the app reads the device raw instead of using python-evdev. |
| Calibration | Axes swapped, raw x inverted: u = 0.14471 × raw_y − 66.6, v = 856.2 − 0.22272 × raw_x (four-corner test with `touch_cal.py`; corners agree to about ±4 px). |
| Front power button | GPIO bank 5 pin 27, 1 = pressed. |

## Other models

**1X** (bring-up, beside Sindoh's own system; started by
`install/x1/x1_web.sh`). Same app; the panel is the same size in pixels
(800×480, stored sideways) but 24 bit. What differs while stock still
runs underneath:

- **NETWORK** shows both ports (address, gateway, MAC, DNS). Joining a
  WiFi network and the IP settings stay on Sindoh's side for now, so
  those three buttons are off. The WiFi name is not shown (the WiFi
  program's socket is on the stock side).
- **POWER:** SHUT DOWN and REBOOT are done by a helper on the stock side
  (`x1_web.sh powerd`, see the script). The app turns heaters and motors
  off, draws its progress frames and writes the request to
  `/run/dp200/power`; the buttons are off unless the helper's flag
  `/run/dp200/power.ok` exists. Mainsail's power menu and a typed
  `reboot` reach the same helper through `dp200-power-request`
  (TODO 48). A reboot starts Sindoh's firmware:
  Klipper has to be started again. **The front power button** cannot work as on the DP200: Linux
  never sees a tap. Once the button has been held about 3 s the power
  circuit sends one pulse (GPIO 116 low for about 3 s), and holding on
  sends nothing more (sindoh `docs/1x.md`). So on the 1X one hold
  shuts down: the pulse shows "Powering off in 3 s" with a CANCEL
  button (`KEY_CANCEL_1X`), then powers off. If a print or a move is
  running, the pulse first sends the emergency stop, so the button
  stays the e-stop it is on stock; CANCEL then leaves Klipper stopped
  (FIRMWARE RESTART). The on-screen STOP (bottom right, hold 1 s) is the
  other e-stop. `x1_web.sh` freezes
  Sindoh's own `/app/powerkeyd` (it would shut down at once) while our
  programs run and lets it go on "stop"; if the screen app is not
  running, its helper shuts down on the first hold, as stock does.
- **Tests:** `sh install/display/run_tests.sh` on a PC (Linux or WSL with
  Python and Pillow) runs every `test_dp200_*.py` for the DP200, DP201,
  1X, 2X and 7X, under 20 s; `-v` lists the checks that do not apply to a
  model, `-b BOARD` takes one. `testkit.py` plays Moonraker from each
  model's own Klipper config, so nothing can reach a printer.
  `DP200_SCREEN_BOARD=1X_r1` (or `TOC`, `H_r1`, `DP200`) makes the app
  take itself for that model; nothing sets it on a printer.
- **Text check:** `check_text_fit.py [--board DP200|DP201|1X_r1|TOC|H_r1]`
  (part of the tests) renders every page off-screen and lists text that
  runs past the panel's edges.
- **UPDATE:** Moonraker's updater for Mainsail, as on the DP200
  (`install/x1/x1_moonraker.conf`). Klipper and Moonraker are pinned to
  the commits on the card.
- **INFO:** `x1_web.sh` writes `/run/dp200/stock_info` (kernel, Sindoh
  firmware version, model ID, serial number), which the DP200's start
  script does there.

**7X and 5X** (landscape; not run on a unit). Sindoh's 7X has a 10.1
inch landscape panel, 1024×600 (`docs/7x_port_plan.md`). The app
switches to landscape on board `H_r1` (the 7X and 5X share it), when
the framebuffer is 1024 wide, or with `DP200_SCREEN_LANDSCAPE=1`. The pages stay 480×800 and are scaled to
360×600 on the right (`fb_image`), physically larger than the DP200's
whole screen. The left 664 pixels are a status panel (`side_panel`):
both nozzles (the active one outlined), bed, chamber, the job with its
progress, X/Y/Z once homed, Klipper's state and the address. The panel
has no buttons; a tap on it does nothing. No turning: the frame is
written as it is.

From the stock 7X package (`RODNH_210602_1`):
- **Board name** `H_r1` (`update.sh`, `recovery.check.sh`, the U-Boot
  bootargs). One board for 7X and 5X, so the app says "7X" on both.
- **Panel** (device tree `mv6270-H.dtb`, `lcd@d008b000`): 1024×600,
  framebuffer RGB565 (16 bit), panel side RGB888.
- **Touch:** Goodix GT928, capacitive, I²C bus 4 at 0x5d (the node is
  still named `rohm-i2c@38`), interrupt GPIO 92, reset GPIO 93. The
  stock kernel (Linux 4.2.8) uses Goodix's vendor `gt9xx` driver,
  which does not read the node's `invert-x/y`. Stock's GUI (Qt
  `eglfs` with the `tslib` plugin) gets its calibration from
  `/etc/pointercal`, copied from `/app/pointercal_h` when missing:
  `-66360 204 67377488 -110 -67078 39692976 65536 1024 600`, both axes
  turned (x = 1028 − 1.013 raw x, y = 606 − 1.024 raw y). The app uses
  these numbers (`CAL_LAND`); `/etc/dp200/pointercal` in the same form
  overrides them (a unit's own calibration, from its stock
  `/etc/pointercal`). The touch reader takes the Goodix driver's
  protocol A (BTN_TOUCH) and protocol B (slots, only changed values).

CHECK on a unit: the fb stride, and whether our kernel's touch driver
gives the same raw values as the stock one. Tests:
`install/display/test_dp200_landscape.py` (frame, fb write, taps,
Goodix event streams through the stock calibration).
