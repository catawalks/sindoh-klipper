# Slicer profiles for Klipper on Sindoh printers

The DP200 first; the 1X and the 2X are at the end.

All profiles describe the same machine:

- **Bed:** 210 × 201 mm, origin at the front-left (Klipper X 0 / Y 0, about
  2 mm in from the plate's front and left edges). Y can't reach the last
  ~4 mm at the back of the 216 × 209 mm plate.
- **Back-corner cut-outs:** the plate has 4 × 11 mm notches at both back
  corners (the old levelling touch points). They're left out of the bed as
  4 × 8 mm areas at X 0–4 and 206–210, Y 193–201.
- **Height:** 190 mm.
- **Start G-code:** `PRINT_START BED=… EXTRUDER=…` then `PRIME_LINE`.
  PRINT_START heats, homes, meshes, purges and wipes; the slicer must not
  send its own heating commands.
- **End G-code:** `PRINT_END`.
- **Extrusion:** relative (M83), 4 mm retraction at 35 mm/s on the long
  bowden, 0.2 mm z-hop on every retraction (without it the nozzle scuffed
  finished top surfaces on the XYZ cube). Retraction is a first guess;
  pressure advance (0.30, from the tower) is in dp200_printer.cfg.

## Pressure-advance tower

`make_pa_tower.py` writes a ready-to-print tower (no slicer needed) for
Klipper's TUNING_TOWER method: `python make_pa_tower.py` →
`dp200_pa_tower.gcode`, upload and print. Pressure advance rises 0.020 per
mm of height (0 at the bed, 1.0 at the top of the 50 mm tower). Find the
height where the corners are sharpest with no bulge before them and no gap
after them, ignoring the front-left corner (layer-change seam), then put
`pressure_advance: <0.020 × height>` in the `[extruder]` section of
printer.cfg.
- **Starting point:** a 0.20 mm PLA process (210 °C first layer, 205 °C,
  bed 60 °C).

Bed size and cut-outs are from a measurement on 2026-10-27, accurate to
about ±1 mm.

## PrusaSlicer and SuperSlicer

`DP200_Klipper_PrusaSlicer.ini`: **File → Import → Import Config Bundle**.
It adds the printer "Sindoh DP200 Klipper", the print profile "DP200 0.20mm
Klipper" and the filament "DP200 PLA". The cut-outs are part of the bed
shape. Objects are labelled for Klipper's exclude-object (cancel one
object in Mainsail, or on the touch screen: OBJECTS on the print page).

## OrcaSlicer

The three files in `orca/`: **File → Import → Import Configs…** and select
all three. Import the printer first if Orca asks; the process and filament
are tied to "Sindoh DP200 Klipper 0.4 nozzle". The cut-outs are part of the
printable area, and exclude-object labels are on.

## Cura

Cura has no import for printers; copy the definition files into Cura's
configuration folder (Help → Show Configuration Folder), then restart
Cura:

- `cura/definitions/sindoh_dp200_klipper.def.json` → `definitions/`
- `cura/extruders/sindoh_dp200_klipper_extruder_0.def.json` → `extruders/`

Then **Preferences → Printers → Add → Non-networked → Sindoh → Sindoh DP200
(Klipper)** and choose Generic PLA. The cut-outs are disallowed areas (grey
on the build plate) at the back corners: Cura puts the origin of these
points at the plate centre with negative Y at the back (its BuildVolume.py
maps a point straight to scene Z, whose larger values are the front), so
Y -100.5..-92.5 is the 8 mm strip at the back, as in the PrusaSlicer bed
shape (Y 193-201). Cura doesn't label objects for
exclude-object.

## Other slicers

- **SuperSlicer:** use the PrusaSlicer bundle (same format).
- **Bambu Studio:** imports OrcaSlicer's JSON, but it is made for Bambu
  printers. Prefer OrcaSlicer.
- **Simplify3D, IdeaMaker and others:** set the values above by hand.
  Use the start and end G-code as given, and turn off the slicer's own
  temperature commands at the start.

## 3DWOX 1X (bring-up)

`1X_Klipper_PrusaSlicer.ini`: **File → Import → Import Config Bundle**.
It adds the printer "Sindoh 1X Klipper", the print profile "1X 0.20mm
Klipper" and the filament "1X PLA".

- **Bed:** 228 × 200 mm, X 0 / Y 0 at the front left, height 300 mm: the
  same as Sindoh's own slicer.
- **Start G-code:** `PRINT_START BED=… EXTRUDER=…` (asks whether the bed
  is empty, heats, homes, purges over the bin and wipes), then
  `PRIME_LINE` (a line along the front edge of the bed).
- **Values:** Sindoh's "Normal" profile for the 1X (40 mm/s, travel
  130 mm/s, retract 6 mm, PLA at 200 °C, fan 50 %), with our first layer
  (0.25 mm, 210 °C, 20 mm/s). Not tuned; the comparison with Sindoh's
  profiles is in [../../docs/1x_slicer_profiles.md](../../docs/1x_slicer_profiles.md).

## 3DWOX 2X (two heads)

`2X_Klipper_PrusaSlicer.ini` (PrusaSlicer 2.6 or later): **File → Import
→ Import Config Bundle**. It adds the printer "Sindoh 2X Klipper" with
two extruders, the print profile "2X 0.20mm Klipper" and the filaments
"2X PLA" and "2X ABS".

- **Extruders:** Extruder 1 = `T0` = head 1, the **right** head (stock's
  "Nozzle 1"); Extruder 2 = `T1` = head 2, the left head. Pick the
  extruder per object or part as usual; a one-color print on either head
  works too.
- **Bed:** 228 × 200 mm, X 0 / Y 0 at the front left, height 300 mm (as
  Sindoh's slicer has the 2X); both heads reach all of it.
- **Nozzle offsets:** set on the printer (`SECOND_NOZZLE_OFFSET X= Y= Z=`),
  not in the slicer: the extruder offsets here stay 0.
- **Start G-code:** `PRINT_START BED=… EXTRUDER=<head 1> EXTRUDER1=<head 2>
  TOOL=<first head> MATERIAL=…` (0 for a head the print doesn't use), then
  `PRIME_LINE`. PRINT_START asks whether the bed is empty, heats every
  head in use, homes, and purges and wipes the first head at its bin, as
  stock's start does; the other head waits hot at its wall.
- **Tool changes:** the printer's own (`T0`/`T1`): the head that leaves
  parks at its wall, the new one is primed (first change of a print) and
  wiped at its bin, as stock does. No wipe tower. The slicer retracts
  10 mm before each change and puts it back when that head returns
  (`retract_length_toolchange`; without it the leaving head left a blob
  on the part, 2X first print 2026-12-03). 10 mm is a first value.
- **Values:** the 1X's (Sindoh's "Normal"), not tuned. ABS: 230/235 °C,
  bed 90 °C, fan 8-30 %, retract 3 mm (Sindoh's ABS values); with
  `MATERIAL=ABS` the exhaust fans stay off, as stock.
- **State (2026-12-02):** the print macros are batch-checked and loaded
  on the owner's 2X; nothing has been printed with them yet.
