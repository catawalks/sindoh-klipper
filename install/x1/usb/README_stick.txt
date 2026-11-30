Klipper for the Sindoh 3DWOX 1X: run-from-USB test stick
=========================================================

This stick runs Klipper, Moonraker and Mainsail on a 3DWOX 1X WITHOUT
installing anything. Nothing is written to the printer. Take the stick out
and switch the printer off and on, and it is the stock Sindoh printer
again.

This is test software. Stay with the printer while it runs.

Start
-----
1. Printer off. Empty the bed: the bed moves UP to home, and anything on
   it is pushed into the nozzle.
2. Put the stick in the front USB port. Switch the printer on.
3. Sindoh's own program starts first, as always (it heats the nozzle for
   a moment: that is its normal start). After about one minute our screen
   takes over. The printer is ready a little later. The very first start
   also stretches the stick's storage to fill the whole stick and can take
   several minutes, more on a slow stick. Use a good, fast stick of 2 GB
   or more.
4. In a browser on the same network: http://<the printer's address>/
   (Mainsail). The printer keeps the network settings it had under
   Sindoh's software.

Before the first print
----------------------
- Homing asks whether the bed is empty. Answer on the screen or in
  Mainsail.
- Set the Z offset (paper test) before printing. The printer's own
  calibration from Sindoh's software is NOT taken over yet.
- Start with a small print and low temperatures you know your filament
  takes.

Stop
----
- Emergency: the printer's power switch.
- Normal: let a print finish or cancel it, wait until the nozzle has
  cooled, switch the printer off, take the stick out.
- Do not pull the stick while it prints: our system lives on it. If it is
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
Partition 1 (FAT32): _update_rodin_1x/unmistakable_klipper_usb.she, the
start file Sindoh's own software runs when it sees a stick, and this text.
Partition 2 (ext4): our system. Your settings, logs and print files are
kept there, on the stick.

Do not put a Sindoh firmware update (update.she) on this stick.
