Klipper for the Sindoh 3DWOX 7X and 5X: run-from-USB test stick
================================================================

This stick runs Klipper, Moonraker and Mainsail on a 3DWOX 7X or 5X
WITHOUT installing anything. Nothing is written to the printer. Take the
stick out and switch the printer off and on, and it is the stock Sindoh
printer again.

This is test software, made without a 7X at hand. Stay with the printer
while it runs, and keep a hand near its power switch.

Two ways it starts
------------------
LOOK ONLY (the default): Klipper reads the temperatures, the home
sensors, the filament sensors and the probes, and switches NOTHING: no
heater, no fan, no motor. This is the first test: start it, look at the
values in Mainsail and on the screen, move the heads and the bed by hand
(power off) and watch the sensors change.

FULL: the whole printer config (motors, heaters, fans, probes). Only
after the look-only test, and only with the person who gave you this
stick. To choose it: put the stick into a PC and create an empty file
named KLIPPER_FULL.txt next to this README (on the first partition).
Delete the file to go back to LOOK ONLY.

Start
-----
1. Printer off. Empty the bed: in FULL mode the bed moves UP to its home
   sensor, and anything on it is pushed into the nozzles.
2. Put the stick in a USB port. Switch the printer on.
3. Sindoh's own program starts first, as always. After about one minute
   our screen takes over: the status on the left, the menus on the right.
   The very first start also stretches the stick's storage to fill the
   whole stick and can take several minutes. Use a good, fast stick of
   2 GB or more.
4. In a browser on the same network: http://<the printer's address>/
   (Mainsail). The printer keeps the network settings it had under
   Sindoh's software.

The power button stays Sindoh's: holding it switches the printer off as
it always does. The screen's SHUT DOWN and REBOOT buttons are off.

Stop
----
- Emergency: the printer's power switch.
- Normal: let the nozzles cool, switch the printer off, take the stick out.
- Do not pull the stick while it runs: our system lives on it. If it is
  pulled anyway, the printer stops (heaters and motors off) and the screen
  says so. Putting it back does not restart it: switch off and on.

Going back to stock
-------------------
Take the stick out, switch the printer off and on. That is all.

If our screen does not appear
-----------------------------
Switch off, put the stick into a PC. The second partition (Linux, ext4;
Windows cannot read it) holds the logs var/log/x1_usb_last.log and
var/log/x1_boot_last.log. A Linux PC or live system can read them; send
them to the person who gave you this stick.

What is on the stick
--------------------
Partition 1 (FAT32): _update_rodin_h/unmistakable_klipper_usb.she, the
start file Sindoh's own software runs when it sees a stick, this text,
and KLIPPER_FULL.txt if you made it.
Partition 2 (ext4): our system. Your settings, logs and print files are
kept there, on the stick.

Do not put a Sindoh firmware update (update.she) on this stick.
