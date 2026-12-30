#!/bin/sh
# Read the open-material settings of a DP200 family printer and save them
# in a text file at the top of the USB stick. READ ONLY: it queries a copy
# of /app/nvram/karas.db in /tmp and writes nothing on the printer. No
# message on the screen; it takes a second or two.
#
# Runs from _update_rodin/ on a stick through the stock auto_update.sh, in
# stock mode and in Klipper mode. Named "_a_" so that it runs before any
# other unmistakable*.she in the folder (an installer, for example).
STICK=${1:-/mnt/sda1/_update_rodin}
TOP=`dirname "$STICK"`
DB=/app/nvram/karas.db
T=/tmp/open_material_read.$$.db
OUT=$TOP/open_material_flags_`date +%Y%m%d-%H%M%S 2>/dev/null`.txt
q() { sqlite3 "$T" "$1" 2>&1; }
{
    echo "open material settings, read `date '+%Y-%m-%d %H:%M:%S' 2>/dev/null`"
    for f in /snapshot_version.sh /app/snapshot_version.sh; do
        # text only, never run it
        [ -r $f ] && echo "stock firmware tag: `grep -o "RODIN_[0-9A-Za-z_]*" $f | head -n 1`"
    done
    [ -r /klipper/etc/dp200/build ] && echo "klipper build: `cat /klipper/etc/dp200/build`"
    if [ ! -f $DB ]; then
        echo "no $DB on this printer"
    elif ! command -v sqlite3 >/dev/null 2>&1; then
        echo "no sqlite3 on this printer (database is there: `ls -l $DB`)"
    elif ! cp $DB $T 2>/dev/null; then
        echo "could not copy $DB to /tmp"
    else
        echo "MachineTLI: `q 'select MachineTLI from INST_MACHINE'`"
        echo "CONF_ENGINE_SPMODE NO|openCartridge|openCartridgeSupport|cloudOnOff:"
        q "select NO, openCartridge, openCartridgeSupport, cloudOnOff from CONF_ENGINE_SPMODE"
        echo "CONF_SETTING NO|Cloud_Setting:"
        q "select NO, Cloud_Setting from CONF_SETTING"
        echo "CONF_ENGINE_SPMODE columns:"
        q "pragma table_info(CONF_ENGINE_SPMODE)" | cut -d'|' -f2,3,5 | tr '\n' ' '
        echo
        rm -f $T
    fi
} > "$OUT" 2>&1
sync
# always 0: the stock auto_update.sh stops at a failed script
exit 0
