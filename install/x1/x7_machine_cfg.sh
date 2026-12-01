#!/bin/sh
# 3DWOX 7X / 5X: write x7_machine.cfg, this printer's own values, from
# Sindoh's settings database (read only). Run by the run-from-USB stick's
# start file before Klipper starts; by hand:
#   sh x7_machine_cfg.sh OUTFILE [DATABASE]
# Runs on the printer's stock Linux (BusyBox sh, awk, sqlite3).
#
# What it reads (both 7X intakes; docs/model_intake_results.md and the
# runs' database lookups; row rule: CONF* tables row NO=4, INST* NO=1):
#  - INST_MACHINE.MachineTLI: 3D5X -> the 5X's print area
#    (x7_model_5x.cfg); 3D7X, 3D7XPA, B101501 (Rize 7XC) -> the 7X's.
#  - CONF_ENGINE_GEAR_RATIO.XFact, YFact, ZFact, EFact (10000 = nominal):
#    X and Y 80 x fact, Z 1600 x fact steps/mm, E (fact / 10000) /
#    0.00331414; stock resets all four to 10000 when any is outside
#    9800..10200, and so does this.
#  - CONF_ENGINE_PWM.MOTOR_PWM_XOFFSET (both carriages), _YOFFSET,
#    _ZOFFSET, _EOFFSET, _COFFSET, _PREOFFSET, _XOFFSET_HIGH: reference
#    PWM high count 100 + offset of a 200 period (as on the 1X; Klipper's
#    value as in x1_machine_cfg.sh).
#  - The high-power rule (stock's engine_serialNumberCheck): Rize units
#    (TLI B101501), or INST_MACHINE.MachineSerialNo whose number from its
#    5th character is 10,500,000..79,999,999. Then the printing head's X
#    motor gets XOFFSET_HIGH during a print (_X7_MACHINE high_power).
#    The serial number is only tested here: it is never written or shown.
# Anything missing or out of range: that part is left out and
# x7_printer.cfg's defaults stay. The printer's own printer.cfg can still
# override what this file sets.
OUT=${1:?usage: x7_machine_cfg.sh OUTFILE [DATABASE]}
DB=${2:-/app/nvram/karas.db}
[ -f "$DB" ] || { echo "x7_machine_cfg: no $DB"; exit 1; }
q() { sqlite3 "$DB" "$1" 2>/dev/null | head -n 1; }
TLI=$(q "select MachineTLI from INST_MACHINE")
FACTS=$(q "select XFact, YFact, ZFact, EFact from CONF_ENGINE_GEAR_RATIO where NO=4")
OFFS=$(q "select MOTOR_PWM_XOFFSET, MOTOR_PWM_YOFFSET, MOTOR_PWM_ZOFFSET, MOTOR_PWM_EOFFSET, MOTOR_PWM_COFFSET, MOTOR_PWM_PREOFFSET, MOTOR_PWM_XOFFSET_HIGH from CONF_ENGINE_PWM where NO=4")
# the rule's answer only (0 or 1): the number never leaves this pipe
HIGH=$(q "select MachineSerialNo from INST_MACHINE" | awk -v tli="$TLI" '
    { s = substr($0, 5); n = s + 0 }
    END { print (tli == "B101501" || (n >= 10500000 && n <= 79999999)) ? 1 : 0 }')
FW=$(sed -n "s/.*echo '\(RODNH[^']*\)'.*/\1/p" /snapshot_version.sh 2>/dev/null | head -n 1)
echo "x7_machine_cfg: model $TLI, gear facts $FACTS, motor offsets $OFFS, high power $HIGH"
awk -v tli="$TLI" -v facts="$FACTS" -v offs="$OFFS" -v high="$HIGH" -v fw="${FW:-?}" '
function cur(o,   n, c) { n = (100 + o) * 255 / 200; c = (n == int(n)) ? n : int(n) + 1; return (c + 0.25) / 255 }
function isint(v) { return v ~ /^-?[0-9]+$/ }
BEGIN {
    print "# Generated from this printer'"'"'s stock database (karas.db, firmware " fw ")"
    print "# by install/x1/x7_machine_cfg.sh at every start. Put your own"
    print "# overrides in printer.cfg."
    if (tli == "3D5X") print "\n# MachineTLI 3D5X: the 5X\n[include x7_model_5x.cfg]"
    else print "\n# MachineTLI " (tli == "" ? "(none)" : tli) ": the 7X'"'"'s print area (x7_printer.cfg)"
    n = split(facts, f, "|"); ok = (n == 4)
    for (i = 1; i <= 4; i++) if (!isint(f[i]) || f[i] < 9800 || f[i] > 10200) ok = 0
    if (!ok) { for (i = 1; i <= 4; i++) f[i] = 10000; print "\n# gear facts missing or out of 9800..10200: nominal (stock does the same)" }
    printf "\n[stepper_x]\nrotation_distance: %.6f\n", 40 / (f[1] / 10000)
    printf "\n[dual_carriage]\nrotation_distance: %.6f\n", 40 / (f[1] / 10000)
    printf "\n[stepper_y]\nrotation_distance: %.6f\n", 40 / (f[2] / 10000)
    printf "\n[stepper_z]\nrotation_distance: %.6f\n", 2 / (f[3] / 10000)
    printf "\n[extruder]\nrotation_distance: %.6f\n", 3200 * 0.00331414 / (f[4] / 10000)
    n = split(offs, o, "|"); ok = (n == 7)
    for (i = 1; i <= 7; i++) if (!isint(o[i]) || o[i] < -99 || o[i] > 99) ok = 0
    if (!ok) { print "\n# motor offsets missing or out of range: x7_printer.cfg'"'"'s defaults"; xh = cur(99) }
    else {
        split("x1 x2 y z e c pe", pin, " "); split("1 1 2 3 4 5 6", col, " ")
        split("XOFFSET YOFFSET ZOFFSET EOFFSET COFFSET PREOFFSET", nm, " ")
        for (i = 1; i <= 7; i++) {
            v = cur(o[col[i]])
            printf "\n[output_pin motor_current_%s]\n# MOTOR_PWM_%s %d\nvalue: %.4f\nshutdown_value: %.4f\n", pin[i], nm[col[i]], o[col[i]], v, v
        }
        xh = cur(o[7])
    }
    printf "\n[gcode_macro _X7_MACHINE]\n# high_power: stock'"'"'s serial number rule (the number is not kept)\nvariable_high_power: %d\nvariable_x_normal: %.4f\nvariable_x_high: %.4f\ngcode:\n", high, ok ? cur(o[1]) : cur(-14), xh
}' > "$OUT.new" || { echo "x7_machine_cfg: could not write"; rm -f "$OUT.new"; exit 1; }
mv "$OUT.new" "$OUT"
echo "x7_machine_cfg: wrote $OUT"
