#!/bin/sh
# 3DWOX 2X: write x2_machine.cfg, this printer's own values, from its
# board name and Sindoh's settings database (read only). Run by
# x1_stage4.sh before Klipper starts; by hand:
#   sh x2_machine_cfg.sh OUTFILE [DATABASE]
# Runs on the printer's stock Linux (BusyBox sh, awk, sqlite3).
#
#  - Board: /sys/kernel/board_name Prime_r2 (the eMMC board) -> the pin
#    overlay x2_board_r2.cfg; TOC / Prime_r1 (NAND) -> nothing (the pins
#    of x2_printer.cfg).
#  - Y steps per mm (the 2X program, both 2X intakes): a serial number
#    starting "113" whose number from its 5th character is
#    71,000,000..91,199,999 is an older Qingdao unit, 80.402 steps/mm;
#    any other unit 80.160. The serial number is only tested here: it is
#    never written or shown (INST_MACHINE is a private table).
#  - The model IDs of the 2X line (3D2X..., LEON3D2XQ, the RIZE 2XC IDs
#    B101500, B101500H, RIZE2XCKH) all move, heat and home as the 2X: the
#    2X program tests no brand or OEM bit (sindoh docs/model_ids.md).
# Anything missing: that part is left out and x2_printer.cfg's values
# stay (Y: 80.402, the owner's unit).
OUT=${1:?usage: x2_machine_cfg.sh OUTFILE [DATABASE]}
DB=${2:-/app/nvram/karas.db}
BOARD=$(cat /sys/kernel/board_name 2>/dev/null)
TLI=; OLD=
if [ -f "$DB" ]; then
    TLI=$(sqlite3 "$DB" "select MachineTLI from INST_MACHINE" 2>/dev/null | head -n 1)
    # the rule's answer only (1 old, 0 new, empty without a serial): the
    # number never leaves this pipe
    OLD=$(sqlite3 "$DB" "select MachineSerialNo from INST_MACHINE" 2>/dev/null | head -n 1 | awk '
        NF { n = substr($0, 5) + 0; print (substr($0, 1, 3) == "113" && n >= 71000000 && n <= 91199999) ? 1 : 0 }')
fi
echo "x2_machine_cfg: board $BOARD, model $TLI, older Y unit: ${OLD:-unknown}"
{
    echo "# Generated at every start by install/x1/x2_machine_cfg.sh from this"
    echo "# printer's board and stock database. Put your own overrides in"
    echo "# printer.cfg."
    if [ "$BOARD" = Prime_r2 ]; then
        printf '\n# board Prime_r2 (eMMC)\n[include x2_board_r2.cfg]\n'
    else
        printf '\n# board %s: the NAND board'"'"'s pins (x2_printer.cfg)\n' "${BOARD:-?}"
    fi
    case "$OLD" in
    1) printf '\n# Y: an older unit by the serial number rule (80.402 steps/mm)\n[stepper_y]\nrotation_distance: %s\n' 39.800054 ;;
    0) printf '\n# Y: a newer unit by the serial number rule (80.160 steps/mm)\n[stepper_y]\nrotation_distance: %s\n' 39.920160 ;;
    *) printf '\n# Y: no serial number readable: x2_printer.cfg'"'"'s value stays\n' ;;
    esac
} > "$OUT.new" && mv "$OUT.new" "$OUT" && echo "x2_machine_cfg: wrote $OUT"
