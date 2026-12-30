# Spaghetti / failure detection from another computer

**Status: nothing here has been tried.** Written 2026-12-30 from our
configuration and from the projects' own docs and source code.

The printer has about 500 MB RAM and a small flash, so detection runs on a
second, always-on computer. It reads Moonraker and the camera over the
network and sends a pause. **Nothing is installed on the printer.**

**Recommendation: PrintGuard**, set to pause: fully local, free, made for a
remote Moonraker, and only one container or a Windows app. Take a
self-hosted Obico if you want its phone app and longer track record.

## What the printer offers

`PRINTER` is the printer's address, `HOST` the second computer's. Moonraker
is `http://PRINTER:7125`, Mainsail `http://PRINTER/`, the camera
`http://PRINTER/webcam/?action=stream` (MJPEG) and `...?action=snapshot`.

- **Access:** `trusted_clients` has the private ranges (10/8, 172.16/12,
  192.168/16), so a host on the home network needs no API key. Tailscale's
  100.x addresses are not in it. `cors_domains` only concerns browsers.
- **Camera:** DP200 640x480 at 15 fps, 1X and 2X 1280x720 at up to 30 fps;
  mounted sideways (`rotation: 270` in our Moonraker configuration).
- **Pause:** Moonraker's `/printer/print/pause` runs our `PAUSE` macro:
  retract, lift 10 mm, park. A second pause only prints "Already paused".
- **After a pause:** nozzle off after 10 minutes, bed off 8 hours later,
  motors stay on. `RESUME` heats up again and re-primes.
- **Already on the printer:** the DP200's filament encoder pauses on runout or
  a jam. The bay switch (all models) pauses on runout only with the filament
  guide fitted (`FILAMENT_GUIDE FITTED=1`). The camera is for the rest:
  spaghetti and parts that come loose.

## The choices

| | PrintGuard 3.2.0 | Obico, self-hosted | OctoEverywhere (Gadget) |
|---|---|---|---|
| On the second computer | One container, or a Windows/macOS app | Server (4 containers) and the moonraker-obico agent | Companion container |
| Where the AI runs | That computer | That computer | Their cloud |
| Hardware | amd64 or arm64; Pi 4/5 supported, but its author has not measured the speed there | PC with 4 GB RAM, no GPU needed; the hardware page says no to every Raspberry Pi | Pi 4, Pi Zero 2 W or better |
| Leaves the house | Daily update check; pictures only through alerts, plugins or training frames you send | Alerts you set up; live video uses a Google STUN server | Snapshots with file name and progress, about every 30 s; remote access |
| Cost | Free | Free | Free for 3 printers; paid $3.99 or $2.49 a month (their page shows both) |
| On a detection | Alert, pause or cancel | Alert, or alert and pause | Alert or pause |
| Settings on our side | None | None; the agent needs full camera URLs | None |

- **Obico Cloud** needs only the agent: 10 detection hours a month free, 50
  for $6.99-8.99. The pictures then go to Obico.
- **Accuracy:** in its author's own replay of 268 prints, PrintGuard caught 26
  of 47 failures with 7 false alarms in 221 good prints; Obico's 2025 model
  caught 7 with none. Expect any of them to miss failures.

## Set up PrintGuard

1. Give the printer a fixed address in the router; use Ethernet if you can.
2. On `HOST`, with Docker:
   ```bash
   docker run -d --name printguard --restart unless-stopped \
     -p 8000:8000 -v printguard:/data ghcr.io/oliverbravery/printguard:3.2
   ```
   Or the Windows installer from its releases page, with **Start at login**
   on, on a PC that does not go to sleep.
3. Open `http://HOST:8000`. **It has no login:** anyone who reaches it can
   control the printer. Never forward this port to the internet.
4. **Printers, + Add, Klipper (Moonraker):** Base URL `http://PRINTER:7125`,
   no API key. **Test connection**, save.
5. **Cameras, Printer cams:** our camera should be listed. If not, add the
   stream address above as a stream URL.
6. On the camera: **Rotation** 270 (not taken over from Moonraker), **Set
   crop** around the bed (else only the center square is checked),
   **Detection rate** 1 fps to start with (our choice, light on the CPU).
7. Add a monitor with this camera and printer. Leave **Auto-detect** on: it
   waits through heating, homing and bed mesh until the first layer.
8. In **Tune**, leave **On sustained defect** at Alert only for a few prints
   and check **History**. When good prints stay quiet, set it to **Pause**.
   Not Cancel: a cancelled print cannot be resumed.
9. Leave **Pause if the camera drops out** off, or bad Wi-Fi pauses prints.
10. Phone alerts: a channel under **Settings, Alerts**, then **Push
    notifications** in the monitor's **Configure** tab. Snapshots then go
    through that service.

## The lamp

The camera needs it. It is on after every Klipper start. The screen timeout
does **not** switch it off during a print or a pause: it acts only with no
print and the heaters off, and a starting print brings the lamp back
(`SCREEN_WAKE`). A lamp switched off by hand stays off, so put `LAMP_ON`
before `PRINT_START` in the slicer's start G-code. To keep it on when idle
too, add to `printer.cfg`: `[gcode_macro SCREEN_TIMEOUT]` and, on the next
line, `variable_lamp: 0`.

## If you choose Obico instead

Install the server from its README (port 3334; change the default admin
password at once), then the agent on the same computer from its
`run_as_container.md` (`install.sh` expects a local `moonraker.conf`). Set in
`moonraker-obico.cfg`: `[server]` `url = http://HOST:3334`; `[moonraker]`
`host = PRINTER`; `[tunnel]` `dest_host = PRINTER`; and under `[webcam]` the
full `snapshot_url` and `stream_url` from above. Without those the agent looks
for our camera on `127.0.0.1`, which is itself.

## Limits

- **One fixed camera above the bed.** The head hides part of the print, and
  640x480 shows thin strings poorly.
- **Network load:** PrintGuard reads the full stream while it watches, about
  1 MB/s at 640x480 (an estimate; the DP200's Wi-Fi tops out near 2 MB/s). A
  lower detection rate does not reduce it. Obico's detection only needs a
  snapshot about every 10 seconds.
- **Not a safety device.** If the host, network or lamp is off, nothing
  watches. A pause also waits for the G-code command that is running.

## Not tried yet

Everything. First: does PrintGuard find and decode our stream; its speed on a
Pi; the effect of a long stream on Klipper and Wi-Fi; false alarms with our
camera and lamp; a real pause and `RESUME`. Start with a small print, Alert
only, someone at the printer. Obico and OctoEverywhere: nothing tried either.

## Sources (read 2026-12-30)

- [PrintGuard v3.2.0](https://github.com/oliverbravery/PrintGuard/tree/v3.2.0) (2026-12-27): README, docs, source.
- Obico: [server 2026.12.28](https://github.com/TheSpaghettiDetective/obico-server), [hardware](https://www.obico.io/docs/server-guides/hardware-requirements/), [plans](https://www.obico.io/docs/user-guides/upgrade-to-pro/), [agent 2.2.9](https://github.com/TheSpaghettiDetective/moonraker-obico) (2026-12-28), [its configuration](https://www.obico.io/docs/user-guides/moonraker-obico/config/).
- OctoEverywhere: [plugin 5.5.2](https://github.com/QuinnDamerell/OctoPrint-OctoEverywhere) (2026-12-29), [companion in Docker](https://blog.octoeverywhere.com/klipper-companion-docker-docker-compose-setup-guide/) (2025-08-13), [pricing](https://octoeverywhere.com/pricing).
