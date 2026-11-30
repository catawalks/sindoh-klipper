#!/bin/sh
# 3DWOX 1X: run our system from a USB stick ("portable", PROJECTS #13).
# NOTHING is written to the printer: no file on its eMMC is created or
# changed. Our system lives on the stick's second partition (ext4); its
# logs, settings and print files stay on the stick. Take the stick out and
# switch the printer off and on: it is a stock printer again.
#
# How it starts: Sindoh's own /app/auto_update.sh runs every
# unmistakable*.she in the stick's _update_rodin_1x folder when a stick is
# found (at power-on with the stick in, or when it is put in). It calls
# this script with the folder as $1 and then unmounts the stick's first
# partition. This script only checks, starts a background job and returns.
#
# The background job mounts the second partition at /tmp/x1_usb/root (a
# RAM directory as mount point), reads this printer's own motor current
# values from Sindoh's database (read only) into a config file ON THE
# STICK, and hands over to our normal start script, x1_boot.sh, which
# waits for Sindoh's program to finish starting and then takes over
# (warm takeover, as on the owner's printer).
#
# It does nothing, and says why in /tmp/x1_usb/log, when: the board is not
# a 1X_r1, it already ran in this power cycle, a Sindoh update is
# unfinished, the stick has no second partition or it is not ours.
# Packed by pack_usb.py (no key, no network setting goes into it).
W=/tmp/x1_usb
LOG=$W/log
STICK=${1:-/mnt/sda1/_update_rodin_1x}
mkdir -p $W
say() { echo "[klipper_usb] $*"; echo "$(cut -d' ' -f1 /proc/uptime) $*" >> $LOG; }

[ "$(cat /sys/kernel/board_name 2>/dev/null)" = 1X_r1 ] || { say "not a 1X_r1 board: nothing done"; exit 0; }
[ -e $W/started ] && { say "already started in this power cycle: nothing done"; exit 0; }
for f in /updating_usb /updating_network; do
    [ -e $f ] && { say "Sindoh update unfinished ($f): nothing done"; exit 0; }
done
# the stick's device: the partition mounted where this folder is, then its number 2
MP=$(echo "$STICK" | sed 's|/_update_rodin_1x.*||')
P1=$(awk -v m="$MP" '$2 == m {print $1}' /proc/mounts | head -n 1)
case "$P1" in
/dev/sd[a-z]1) P2=${P1%1}2 ;;
*) say "cannot tell the stick's device from $MP ($P1): nothing done"; exit 0 ;;
esac
n=0
while [ ! -b $P2 ]; do
    n=$((n+1)); [ $n -gt 10 ] && { say "no second partition $P2 on the stick: nothing done"; exit 0; }
    sleep 1
done
: > $W/started

job() {
    R=$W/root
    mkdir -p $R
    grep -q " $R ext4 " /proc/mounts || mount -t ext4 -o noatime $P2 $R >> $LOG 2>&1 ||
        { say "could not mount $P2: stock stays"; return; }
    [ -f $R/stage/x1_boot.sh ] && [ -f $R/KLIPPER_USB ] ||
        { say "$P2 is not our system (no stage/x1_boot.sh or KLIPPER_USB): stock stays"; umount $R; return; }
    say "our system: $P2 at $R, $(cat $R/KLIPPER_USB | head -n 1)"
    # this printer's own values, from Sindoh's database (read only), onto the stick
    C=$R/home/klipper/printer_data/config
    if [ -f $R/stage/x1_machine_cfg.sh ] && [ -d $C ]; then
        sh $R/stage/x1_machine_cfg.sh $C/x1_machine.cfg >> $LOG 2>&1 &&
            chown 1000:1000 $C/x1_machine.cfg 2>/dev/null
    fi
    # a base folder in RAM: no flag of ours is ever written to the printer
    mkdir -p $W/base
    X1_USB=1 X1_BASE=$W/base X1_ROOT=$R sh $R/stage/x1_boot.sh >> $LOG 2>&1
    say "x1_boot.sh ended ($?); its log: /tmp/x1_boot.log"
    cp /tmp/x1_boot.log $R/var/log/x1_boot_last.log 2>/dev/null
    cp $LOG $R/var/log/x1_usb_last.log 2>/dev/null
    sync
    watch_stick
}
# The stick pulled while our system runs (first test 2026-11-29: Klipper
# went on from memory, the screen app died on the dead file system when the
# stick came back as another device). Our system cannot go on without its
# files, so it is stopped safely: Klipper's emergency stop (our firmware
# then holds the heaters and motors off), the rest of ours ended, and a
# message on the screen with Sindoh's own text tool. Putting the stick back
# does not restart it (the "already started" guard above): power off and
# on. This loop and everything it calls run from RAM and the printer's own
# programs, not from the stick.
lost() {
    say "the stick is gone ($P2): emergency stop, our programs ended"
    # x1_estopd: any connection stops Klipper. If that cannot reach Klipper
    # (its socket's path is on the dead stick), Klipper is killed below, and
    # our firmware shuts the heaters off by itself within 3 s: every heater
    # output is sent with a maximum duration that only Klipper renews.
    echo stop | /usr/bin/nc -w 2 127.0.0.1 7126 >/dev/null 2>&1
    sleep 3
    for p in $(ps | grep "[d]p200_screen.py\|[k]lippy.py\|[m]oonraker.py\|[u]streamer\|[n]ginx" | awk '{print $1}'); do
        kill -9 $p 2>/dev/null
    done
    [ -x /app/display.sh ] && /app/display.sh "USB stick removed" "Printer stopped" "heaters and motors off" "Power off and on" >/dev/null 2>&1
}
watch_stick() {
    while :; do
        sleep 2
        if [ ! -b $P2 ] || ! ls $R/stage > /dev/null 2>&1; then
            lost
            return
        fi
    done
}
# in the background: Sindoh's update script must
# get its answer at once, and goes on to unmount the first partition
job < /dev/null > /dev/null 2>&1 &
say "started in the background (log $LOG)"
exit 0
