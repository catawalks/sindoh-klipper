Klipper for Sindoh 3DWOX printers: run-from-USB test stick
==========================================================

This stick runs Klipper, Moonraker and Mainsail on a Sindoh printer WITHOUT
installing anything. Nothing is written to the printer. Take the stick out
and switch the printer off and on, and it is the stock Sindoh printer
again.

This is test software. Stay with the printer while it runs.

Which printers
--------------
  3DWOX 1X                 ran on our printer
  3DWOX 2X                 our system prints on our printer; not yet
                           started from this stick
  DP200, DP102, DP201,     our installed system runs on a DP200; the start
  DP203 and the same       from this stick has NOT run on a printer yet.
  printers under other     Needs Sindoh's 2020 firmware (RODIN_200730_2).
  brand names
  3DWOX 7X and 5X          written from the firmware alone; nobody has run
                           it. It starts LOOK ONLY: it reads sensors and
                           temperatures and switches nothing. See
                           "7X and 5X" below.
  3DWOX 1                  NOT RUN ON A PRINTER from this stick. Our system
                           has printed on one 3DWOX 1 (installed by hand).
                           The stick reads which of the two motor driver
                           boards the printer has, in two ways; if they
                           do not agree it does nothing and Sindoh's
                           program stays (the reason is in the log, see
                           "3DWOX 1" below).
On any other printer, and on a printer that has our system installed, the
stick does nothing.

Start
-----
1. Printer off. Empty the bed: on the DP200, 1X and 2X the bed moves UP to
   home, and anything on it is pushed into the nozzle.
2. Put the stick in the front USB port. Switch the printer on.
3. Sindoh's own program starts first, as always (it may heat the nozzle
   for a moment: that is its normal start). After one to two minutes our
   screen takes over. The printer is ready a little later. The very first
   start also stretches the stick's storage to fill
   the whole stick and prepares its database: several minutes, more than
   ten on a slow stick. Sindoh's screen stays until then: wait. Use a
   good, fast stick of 4 GB or more: a cheap one can need seconds for
   every small thing that is saved.
4. In a browser on the same network: http://<the printer's address>/
   (Mainsail). The printer keeps the network it had under Sindoh's
   software; WiFi can also be set up on our screen.

Before the first print
----------------------
- Homing asks whether the bed is empty. Answer on the screen or in
  Mainsail.
- Set the Z offset (paper test) before printing. The printer's own
  calibration from Sindoh's software is NOT taken over.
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

One stick, several printers
---------------------------
Each printer gets its own folder on the stick (partition 4, printers/,
named by the printer's wired network address) with its settings,
calibration, print files and history. The stick can go from one printer to
another; each finds its own folder again.

Updates
-------
On the touch screen: SYSTEM, UPDATE, CHECK NOW, then INSTALL (the green
button; the line at the top of the page says what it found). It takes
several minutes; do not print, switch off or pull the stick meanwhile.
Then switch the printer off and on. Your settings, calibration and print
files stay.
Without internet: copy klipper_stick_update_<version>.tar next to this
text with a PC (do not unpack it). The UPDATE page then offers it.
If the new version does not come up in three starts, the printer goes back
to the one before by itself. GO BACK on the same page does it by hand; the
page also opens when Klipper reports an error.
Mainsail comes with the version too: if you had updated it, update it again
on the same page.
Writing a whole new image to the stick instead erases everything on it,
your settings too.

7X and 5X
---------
The first start is LOOK ONLY. To start with the full config (heaters,
motors, fans), put an empty file named KLIPPER_FULL.txt next to this text
on partition 1. Do that only after the look-only start showed sensible
temperatures and sensor states, and stay at the power switch.

3DWOX 1
-------
Nobody has started a 3DWOX 1 from this stick yet. The 3DWOX 1 was built
with two different motor driver boards, and the wrong setting for a board
is the wrong motor current, so the stick finds the board before it stops
Sindoh's program: from a pin on the main board and from the motor currents
Sindoh's program has set. Both must give the same answer. If they do not,
or one cannot be read, our system does not start, Sindoh's program stays,
and the log says what was read (next section): please send it.
When it starts: on the board with Trinamic drivers our settings follow
Sindoh's own, which are slower in Z (2 mm/s) than what the one 3DWOX 1
that runs our system has used. The values in printer.cfg (nozzle height,
probe position) are that printer's: calibrate yours before the first
print ("Before the first print" above).

If our screen does not appear
-----------------------------
Switch off, put the stick into a PC. The logs are on the stick's second
or third partition, whichever runs (Windows cannot read them; a Linux PC or live system can):
  1X, 2X, 7X, 5X: var/log/x1_usb_last.log and var/log/x1_boot_last.log
  DP200 family and 3DWOX 1: var/log/k_usb_last.log and
                  var/log/dp200-start.log
Send them to the person who gave you this stick.

What is on the stick
--------------------
Partition 1 (FAT32): one folder per printer line (_update_rodin,
  _update_rodin_up, _update_rodin_1x, _update_rodin_prime,
  _update_rodin_h), each with unmistakable_klipper_usb.she, the start file
  Sindoh's own software runs when it sees a stick, and this text.
Partitions 2 and 3 (ext3): our system, the same one for every printer,
  in two places: an update goes to the one that is not running.
Partition 4 (ext3): the printers' folders.

Do not put a Sindoh firmware update (update.she) on this stick.
