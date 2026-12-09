#!/bin/sh
# The 3DWOX 1's first printer.cfg for the USB stick, made from
# klipper/config/3dwox1/printer.cfg: the stick's start script finds the
# driver board itself and copies that board's file to 3dwox1_board.cfg at
# every start, so the two board lines become one include of that name.
#
#   sh printer_3dwox1.sh klipper/config/3dwox1/printer.cfg > printer_3dwox1.cfg
#
# Fails when the source no longer has the two lines it replaces.
in=${1:?usage: printer_3dwox1.sh PRINTER_CFG}
[ "$(grep -c -e '^\[include 3dwox1_board_trinamic.cfg\]' -e '^#\[include 3dwox1_board_allegro.cfg\]' "$in")" = 2 ] ||
    { echo "printer_3dwox1.sh: $in does not have the two board lines" >&2; exit 1; }
sed -e '/^# The driver board (stock/,/^#\[include 3dwox1_board_allegro.cfg\]/c\
# The driver board (stock'"'"'s "New Board" Trinamic or "Old Board" Allegro):\
# the USB stick finds it at every start and copies its file\
# (3dwox1_board_trinamic.cfg or 3dwox1_board_allegro.cfg) to this name.\
[include 3dwox1_board.cfg]' "$in" > /tmp/printer_3dwox1.$$
if [ "$(grep -c '^\[include 3dwox1_board' /tmp/printer_3dwox1.$$)" = 1 ] && grep -q '^\[include 3dwox1_board.cfg\]' /tmp/printer_3dwox1.$$ &&
   ! grep -q 'keep the line of yours' /tmp/printer_3dwox1.$$; then
    cat /tmp/printer_3dwox1.$$; rm -f /tmp/printer_3dwox1.$$
else
    rm -f /tmp/printer_3dwox1.$$
    echo "printer_3dwox1.sh: the board lines of $in were not replaced as expected" >&2; exit 1
fi
