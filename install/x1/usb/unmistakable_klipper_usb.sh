#!/bin/sh
# 3DWOX 1X, 2X, 7X and 5X: run our system from a USB stick ("portable",
# PROJECTS #13; the stick: docs/usb_stick_all_models.md).
# NOTHING is written to the printer: no file on its eMMC or NAND is created
# or changed. Our system lives on the stick's second partition (ext3, the
# same system for every model); what belongs to a printer (settings, print
# files, logs) is on the stick's third, in a folder named by the printer's
# wired MAC address (print
# files, calibration, and the network settings made on our screen). Take the
# stick out and switch the printer off and on: it is a stock printer again.
#
# How it starts: Sindoh's own /app/auto_update.sh runs every
# unmistakable*.she in the stick's model folder (1X: _update_rodin_1x,
# 2X: _update_rodin_prime, 7X and 5X: _update_rodin_h, each packed with its
# model's key) when a stick is found (at power-on with the stick in, or
# when it is put in). It calls this script with the folder as $1 and then
# unmounts the stick's first partition. This script only checks, starts a
# background job and returns.
#
# The background job mounts the second partition at /tmp/x1_usb/root and
# the third at /tmp/x1_usb/data (RAM directories as mount points), binds
# this printer's folder onto the system's printer_data, reads the printer's
# own values from Sindoh's database (read only) into a config file ON THE
# STICK, and hands over to our normal start script, x1_boot.sh, which
# waits for Sindoh's program to finish starting and then takes over
# (warm takeover, as on the owner's printers).
#
# It does nothing, and says why in /tmp/x1_usb/log, when: the board is not
# a 1X, 2X, 7X or 5X, it already ran in this power cycle, a Sindoh update is
# unfinished, the stick has no second partition or it is not ours.
# Packed by pack_usb.py (no key, no network setting goes into it).
W=/tmp/x1_usb
LOG=$W/log
mkdir -p $W
say() { echo "[klipper_usb] $*"; echo "$(cut -d' ' -f1 /proc/uptime) $*" >> $LOG; }

# the model folder, by board (2X: TOC is the NAND board, Prime_r2 the eMMC one)
BOARD=$(cat /sys/kernel/board_name 2>/dev/null)
case "$BOARD" in
1X_r1) FOLDER=_update_rodin_1x ;;
TOC|Prime_r1|Prime_r2) FOLDER=_update_rodin_prime ;;
H_r1)  FOLDER=_update_rodin_h ;;
*) say "not a 1X, 2X, 7X or 5X board ($BOARD): nothing done"; exit 0 ;;
esac
SYSLABEL=klip-root      # partition 2, our system (ext3; every model's)
DATALABEL=klip-data     # partition 3, the printers' folders (ext3)
STICK=${1:-/mnt/sda1/$FOLDER}
[ -e $W/started ] && { say "already started in this power cycle: nothing done"; exit 0; }
for f in /updating_usb /updating_network; do
    [ -e $f ] && { say "Sindoh update unfinished ($f): nothing done"; exit 0; }
done
# the stick's device: the partition mounted where this folder is, then its number 2
MP=$(echo "$STICK" | sed "s|/$FOLDER.*||")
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
# 7X/5X: the look-only config unless the tester put KLIPPER_FULL.txt on the
# stick's first partition (read now: Sindoh's script unmounts it after us)
FULL=
[ "$BOARD" = H_r1 ] && [ -e "$MP/KLIPPER_FULL.txt" ] && FULL=1

# The kernel's re-read of a changed partition table makes the printer's
# device manager drop the stick's partition entries in /dev and not make
# them again (first test, 2026-11-30), so this script uses its own device
# nodes, made from the numbers in /sys: $W/part2 and $W/part3.
D=${P1%1}; N=${D#/dev/}
node() {    # $1 = partition number
    rm -f $W/part$1
    mm=$(cat /sys/block/$N/${N}$1/dev 2>/dev/null)
    [ -n "$mm" ] && mknod $W/part$1 b ${mm%:*} ${mm#*:}
}
le32() { dd if=$1 bs=1 skip=$2 count=4 2>/dev/null | hexdump -v -e '1/4 "%u"'; }
# ext2/3/4 with this label? (superblock magic at 1080, volume name at 1144)
ours() {    # $1 = device node, $2 = label (9 characters)
    [ "$(dd if=$1 bs=1 skip=1080 count=2 2>/dev/null | hexdump -v -e '2/1 "%02x"')" = 53ef ] &&
        [ "$(dd if=$1 bs=1 skip=1144 count=9 2>/dev/null)" = "$2" ]
}

# First start on a stick larger than the image: partition 3 (the last one)
# is stretched to the end of the stick and its file system grown, once.
# Only on our own partition (label klip-data), with the printer's own fdisk
# (it has the kernel read the table again), e2fsck and resize2fs, before
# the partition is mounted. Anything that does not look right: the stick is
# left as it is and runs at its size. A stick whose table was grown but
# whose file system was not is finished on the next start.
grow() {
    PD=$W/part3
    node 3 || { say "grow: no partition 3 in /sys"; return; }
    ours $PD $DATALABEL || { say "grow: partition 3 is not our data partition: not grown"; return; }
    s=$(cat /sys/block/$N/${N}3/start 2>/dev/null); z=$(cat /sys/block/$N/${N}3/size 2>/dev/null)
    t=$(cat /sys/block/$N/size 2>/dev/null)
    [ -n "$s" ] && [ -n "$z" ] && [ -n "$t" ] || { say "grow: sizes not readable"; return; }
    new=$(( (t - s) / 2048 * 2048 ))         # whole MB, to the end of the stick
    if [ $new -gt $((z + 204800)) ]; then    # 100 MB or more to gain: the table first
        # the size field of partition entry 3 (446 + 2 * 16 + 12) must hold
        # the size the kernel shows
        [ "$(le32 $D 490)" = "$z" ] ||
            { say "grow: the partition table does not match the kernel: not grown"; return; }
        n=0                                  # Sindoh's update script unmounts partition 1 after us
        while grep -q "^${D}1 " /proc/mounts; do n=$((n+1)); [ $n -gt 30 ] && break; sleep 1; done
        grep -q "^$D" /proc/mounts && { say "grow: the stick is still mounted: not grown"; return; }
        say "grow: partition 3 from $((z / 2048)) MB to $((new / 2048)) MB"
        o=$(printf '\%03o\%03o\%03o\%03o' $((new & 255)) $((new >> 8 & 255)) $((new >> 16 & 255)) $((new >> 24 & 255)))
        printf "$o" | dd of=$D bs=1 seek=490 count=4 conv=notrunc 2>> $LOG || { say "grow: table write failed"; return; }
        sync
        printf 'w\n' | fdisk $D >> $LOG 2>&1 # writes the same table back and has the kernel read it
        n=0
        while [ "$(cat /sys/block/$N/${N}3/size 2>/dev/null)" != $new ]; do
            n=$((n+1)); [ $n -gt 10 ] && { say "grow: the kernel did not take the new size: next start"; return; }
            sleep 1
        done
        z=$new
        sleep 2; node 3 || { say "grow: partition 3 gone after the re-read"; return; }
    fi
    # the file system: blocks (superblock +4) of 1024 << log size (+24) bytes
    bc=$(le32 $PD 1028); lg=$(le32 $PD 1048)
    [ -n "$bc" ] && [ -n "$lg" ] || { say "grow: superblock not readable"; return; }
    fs=$(( bc * (2 << lg) ))                 # in 512-byte sectors
    [ $z -gt $((fs + 204800)) ] || return    # the file system fills the partition: done
    say "grow: file system from $((fs / 2048)) MB to $((z / 2048)) MB"
    e2fsck -fy $PD >> $LOG 2>&1
    [ $? -le 1 ] || { say "grow: e2fsck found errors: file system not grown"; return; }
    resize2fs $PD >> $LOG 2>&1 && say "grow: done" || say "grow: resize2fs failed: runs at the old size"
}

# This printer's own folder, bound onto the system's printer_data:
# settings, print files and logs of one printer stay together, and a new
# system image does not touch them. It is on partition 3; without a usable
# one it is made in the system partition (printers/ there), so that
# printers of different models never share one printer_data.
printer_folder() {
    K=$R/home/klipper/printer_data
    MAC=$(cat /sys/class/net/eth0/address 2>/dev/null | tr -d ':' | tr 'A-F' 'a-f')
    case "$MAC" in
    [0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]) ;;
    *) say "no wired MAC address: the folder is named nomac"; MAC=nomac ;;
    esac
    PB=
    if [ -e /sys/block/$N/${N}3 ]; then
        [ -b $W/part3 ] || node 3
        if ours $W/part3 $DATALABEL; then
            mkdir -p $W/data
            if grep -q " $W/data " /proc/mounts || mount -t ext4 -o noatime $W/part3 $W/data >> $LOG 2>&1 ||
                mount -t ext3 -o noatime $W/part3 $W/data >> $LOG 2>&1; then
                PB=$W/data/printers
            else
                say "could not mount partition 3"
            fi
        else
            say "partition 3 is not our data partition"
        fi
    else
        say "no partition 3"
    fi
    [ -n "$PB" ] || { say "this printer's folder is made in the system partition"; PB=$R/printers; }
    P=$PB/$MAC
    if [ ! -d $P/printer_data ]; then
        mkdir -p $P/printer_data || { say "could not make the printer folder: printer_data stays in the system partition"; return; }
        # the system's skeleton (folders, no settings of anyone)
        cp -a $K/. $P/printer_data/ 2>> $LOG
        chown 1000:1000 $P/printer_data
        say "new printer folder on the stick: printers/$MAC"
    fi
    echo "$BOARD $(sed -n 's/.*\(ROD[A-Z0-9]*_[0-9]*_[0-9]*\|PRIME_[0-9]*_[0-9]*\).*/\1/p' /snapshot_version.sh 2>/dev/null | head -n 1)" > $P/MODEL
    mount -o bind $P/printer_data $K >> $LOG 2>&1 ||
        { say "could not bind the printer folder: printer_data stays in the system partition"; return; }
    # the network settings made on our screen (etc/dp200: the WiFi
    # networks, static addresses, time zone) belong to the printer too
    mkdir -p $P/etc_dp200 $R/etc/dp200
    mount -o bind $P/etc_dp200 $R/etc/dp200 >> $LOG 2>&1 ||
        say "could not bind the settings folder: network settings stay in the system partition"
    say "printer folder: printers/$MAC"
}

job() {
    R=$W/root
    mkdir -p $R
    grow
    node 2
    ours $W/part2 $SYSLABEL || { say "$P2 is not our system (label): stock stays"; return; }
    grep -q " $R ext4 " /proc/mounts || mount -t ext4 -o noatime $W/part2 $R >> $LOG 2>&1 ||
        { say "could not mount $P2: stock stays"; return; }
    [ -f $R/stage/x1_boot.sh ] && [ -f $R/KLIPPER_USB ] ||
        { say "$P2 is not our system (no stage/x1_boot.sh or KLIPPER_USB): stock stays"; umount $R; return; }
    say "our system: $P2 at $R, $(cat $R/KLIPPER_USB | head -n 1)"
    printer_folder
    # this printer's own values, from Sindoh's database (read only), onto the stick
    C=$R/home/klipper/printer_data/config
    # (the 2X, 7X and 5X: x1_stage4.sh runs their x2_/x7_machine_cfg.sh)
    if [ "$BOARD" = 1X_r1 ] && [ -f $R/stage/x1_machine_cfg.sh ] && [ -d $C ]; then
        sh $R/stage/x1_machine_cfg.sh $C/x1_machine.cfg >> $LOG 2>&1 &&
            chown 1000:1000 $C/x1_machine.cfg 2>/dev/null
    fi
    # a base folder in RAM: no flag of ours is ever written to the printer
    mkdir -p $W/base
    X1_USB=1 X1_FULL=$FULL X1_BASE=$W/base X1_ROOT=$R sh $R/stage/x1_boot.sh >> $LOG 2>&1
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
    # (the 2X's stock system has no nc: wget makes the connection there)
    if [ -x /usr/bin/nc ]; then
        echo stop | /usr/bin/nc -w 2 127.0.0.1 7126 >/dev/null 2>&1
    else
        wget -q -T 2 -O /dev/null http://127.0.0.1:7126/ >/dev/null 2>&1
    fi
    sleep 3
    for p in $(ps | grep "[d]p200_screen.py\|[k]lippy.py\|[m]oonraker.py\|[u]streamer\|[n]ginx" | awk '{print $1}'); do
        kill -9 $p 2>/dev/null
    done
    [ -x /app/display.sh ] && /app/display.sh "USB stick removed" "Printer stopped" "heaters and motors off" "Power off and on" >/dev/null 2>&1
}
watch_stick() {
    while :; do
        sleep 2
        if [ ! -e /sys/block/$N/${N}2 ] || ! ls $R/stage > /dev/null 2>&1; then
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
