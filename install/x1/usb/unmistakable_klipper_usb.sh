#!/bin/sh
# 3DWOX 1X, 2X, 7X and 5X: run our system from a USB stick ("portable",
# PROJECTS #13; the stick: docs/usb_stick_all_models.md).
# NOTHING is written to the printer: no file on its eMMC or NAND is created
# or changed. Our system lives on the stick's second or third partition
# (ext3, the same system for every model; two places, for updates, see
# "shared" below); what belongs to a printer (settings, print files,
# calibration, logs, the network settings made on our screen) is on the
# stick's fourth, in a folder named by the printer's wired MAC address. Take the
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
# The background job mounts our system at /tmp/x1_usb/root and the fourth
# partition at /tmp/x1_usb/data (RAM directories as mount points), binds
# this printer's folder onto the system's printer_data, reads the printer's
# own values from Sindoh's database (read only) into a config file ON THE
# STICK, and hands over to our normal start script, x1_boot.sh, which
# waits for Sindoh's program to finish starting and then takes over
# (warm takeover, as on the owner's printers).
#
# It does nothing, and says why in /tmp/x1_usb/log, when: the board is not
# a 1X, 2X, 7X or 5X, it already ran in this power cycle, a Sindoh update is
# unfinished, the stick has no second partition or no system of ours.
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
R=$W/root               # our system is mounted here
DATALABEL=klip-data     # partition 4, the printers' folders (ext3)
DATA=4
STICK=${1:-/mnt/sda1/$FOLDER}
if [ -z "$KLIP_STAGE2" ]; then       # (our own copy in the system starts below)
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
# (the stock hotplug script runs for every partition of the stick, side by
# side: only one of them goes on)
mkdir $W/started 2>/dev/null || { say "already started in this power cycle: nothing done"; exit 0; }
# 7X/5X: the look-only config unless the tester put KLIPPER_FULL.txt on the
# stick's first partition (read now: Sindoh's script unmounts it after us)
FULL=
[ "$BOARD" = H_r1 ] && [ -e "$MP/KLIPPER_FULL.txt" ] && FULL=1
D=${P1%1}; N=${D#/dev/}
fi

# The kernel's re-read of a changed partition table makes the printer's
# device manager drop the stick's partition entries in /dev and not make
# them again (first test, 2026-11-30), so this script uses its own device
# nodes, made from the numbers in /sys: $W/part2, $W/part3, $W/part4.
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

# ==== shared: the same text in install/x1/usb/unmistakable_klipper_usb.sh
# and install/usb/unmistakable_klipper_portable.sh (the tests compare them) ====
# The stick holds our system twice, on partitions 2 and 3 ("slots"), so
# that an update (usr/local/bin/stick_update.py) can write the one that is
# not running and a version that does not start is given up again. In the
# root of each slot, STICK_SLOT says
#   seq=N      the slot with the higher number is started
#   state=good the system the stick was written with: always trusted
#   state=new  installed later (or gone back to): every printer tries it out
#              for itself. STICK_TRIAL/<this printer's wired MAC> counts its
#              starts, and says "good" once Klipper was ready (set by the
#              touch screen app); after 3 without that this printer starts
#              the other slot
# A slot without our label or without the files we need (an empty one, or
# one whose update was cut off: its first MB is written last) is no slot.
TRIES=3
ID=$(tr -d ':' < /sys/class/net/eth0/address 2>/dev/null | tr 'A-F' 'a-f')
[ ${#ID} = 12 ] || ID=nomac
num() { case "$1" in ''|*[!0-9]*|??????????*) echo 0 ;; *) echo $1 ;; esac; }
slot_get() { sed -n "s/^$1=//p" $R/STICK_SLOT 2>/dev/null | head -n 1; }
# this printer's experience with the system at $R: "good" or a number
trial_get() {
    [ "$(slot_get state)" = new ] || { echo good; return; }
    t=$(cat $R/STICK_TRIAL/$ID 2>/dev/null)
    [ "$t" = good ] && echo good || num "$t"
}
trial_put() {
    mkdir -p $R/STICK_TRIAL 2>> $LOG && echo "$1" 2>> $LOG > $R/STICK_TRIAL/$ID.new && sync &&
        mv $R/STICK_TRIAL/$ID.new $R/STICK_TRIAL/$ID 2>> $LOG && sync
}
# a start that this printer refused (not the version's fault) does not count
uncount() {
    t=$(trial_get)
    [ "$t" = good ] || [ "$t" = 0 ] || trial_put $((t - 1))
}
# finds the slot to start and mounts it at $R; SLOT = its partition number
pick_slot() {
    SLOT=; BSEQ=-1; ALT=; GIVEN_UP=; GSEQ=
    for s in 2 3; do
        node $s && ours $W/part$s klip-root || { say "slot $s: empty or not ours"; continue; }
        mount_slot $s || { say "slot $s: could not be mounted"; continue; }
        if usable; then
            q=$(num "$(slot_get seq)"); t=$(trial_get)
            say "slot $s: $(slot_version), seq $q, $t"
            if [ "$t" != good ] && [ $t -ge $TRIES ]; then
                if [ -z "$GIVEN_UP" ] || [ $q -lt $GSEQ ]; then GIVEN_UP=$s; GSEQ=$q; fi
            elif [ $q -gt $BSEQ ]; then ALT=$SLOT; SLOT=$s; BSEQ=$q
            else ALT=$s; fi
        else
            say "slot $s: not our system (files missing)"
        fi
        umount $R >> $LOG 2>&1
    done
    [ -n "$SLOT" ] && [ -n "$GIVEN_UP" ] && say "slot $GIVEN_UP did not come up in $TRIES starts: slot $SLOT instead"
    # nothing else there: better tried again than never
    [ -n "$SLOT" ] || SLOT=$GIVEN_UP
    [ -n "$SLOT" ] || return 1
    mount_slot $SLOT || { say "slot $SLOT: could not be mounted again"; return 1; }
    t=$(trial_get)
    if [ "$t" != good ]; then
        t=$((t + 1))
        if trial_put $t; then
            say "slot $SLOT: a new version, start $t of $TRIES"
        elif [ -n "$ALT" ]; then
            # uncounted it would be started forever, working or not
            say "slot $SLOT: a new version, but this start cannot be counted: slot $ALT instead"
            umount $R >> $LOG 2>&1
            SLOT=$ALT
            mount_slot $SLOT || { say "slot $SLOT: could not be mounted again"; return 1; }
        else
            say "slot $SLOT: a new version; this start cannot be counted"
        fi
    fi
    say "our system: slot $SLOT (${D}$SLOT) at $R, $(slot_version)"
}
slot_version() {
    v=$(sed -n 's/^version=//p' $R/stick/VERSION 2>/dev/null | head -n 1)
    echo "${v:-$(head -n 1 $R/KLIPPER_USB 2>/dev/null)}"
}
# From here on the start belongs to the version that was picked: its own
# copy of this script does the rest, so an update can change that too. What
# the two agree on: KLIP_STAGE2=1, D and N (the stick), SLOT (mounted at
# $W/root), FULL. It runs from RAM, since the stick may be pulled.
hand_over() {       # $1 = the name of this script's copy in the system
    [ -z "$KLIP_STAGE2" ] && [ -f $R/stick/$1 ] && cp $R/stick/$1 $W/$1 || return
    export D N SLOT FULL
    KLIP_STAGE2=1 sh $W/$1 "$STICK"
    exit 0
}
# ==== end of the shared part ====
# is the system mounted at $R this family's?
usable() { [ -f $R/stage/x1_boot.sh ] && [ -f $R/KLIPPER_USB ]; }
mount_slot() { mount -t ext4 -o noatime $W/part$1 $R >> $LOG 2>&1 || mount -t ext3 -o noatime $W/part$1 $R >> $LOG 2>&1; }

# First start on a stick larger than the image: partition 4 (the last one)
# is stretched to the end of the stick and its file system grown, once.
# Only on our own partition (label klip-data), with the printer's own fdisk
# (it has the kernel read the table again), e2fsck and resize2fs, before
# the partition is mounted. Anything that does not look right: the stick is
# left as it is and runs at its size. A stick whose table was grown but
# whose file system was not is finished on the next start.
grow() {
    PD=$W/part$DATA
    node $DATA || { say "grow: no partition $DATA in /sys"; return; }
    ours $PD $DATALABEL || { say "grow: partition $DATA is not our data partition: not grown"; return; }
    s=$(cat /sys/block/$N/${N}$DATA/start 2>/dev/null); z=$(cat /sys/block/$N/${N}$DATA/size 2>/dev/null)
    t=$(cat /sys/block/$N/size 2>/dev/null)
    [ -n "$s" ] && [ -n "$z" ] && [ -n "$t" ] || { say "grow: sizes not readable"; return; }
    new=$(( (t - s) / 2048 * 2048 ))         # whole MB, to the end of the stick
    if [ $new -gt $((z + 204800)) ]; then    # 100 MB or more to gain: the table first
        # the size field of partition entry 4 (446 + 3 * 16 + 12) must hold
        # the size the kernel shows
        [ "$(le32 $D 506)" = "$z" ] ||
            { say "grow: the partition table does not match the kernel: not grown"; return; }
        n=0                                  # Sindoh's update script unmounts partition 1 after us
        while grep -q "^${D}1 " /proc/mounts; do n=$((n+1)); [ $n -gt 30 ] && break; sleep 1; done
        grep -q "^$D" /proc/mounts && { say "grow: the stick is still mounted: not grown"; return; }
        say "grow: partition $DATA from $((z / 2048)) MB to $((new / 2048)) MB"
        o=$(printf '\%03o\%03o\%03o\%03o' $((new & 255)) $((new >> 8 & 255)) $((new >> 16 & 255)) $((new >> 24 & 255)))
        printf "$o" | dd of=$D bs=1 seek=506 count=4 conv=notrunc 2>> $LOG || { say "grow: table write failed"; return; }
        sync
        printf 'w\n' | fdisk $D >> $LOG 2>&1 # writes the same table back and has the kernel read it
        n=0
        while [ "$(cat /sys/block/$N/${N}$DATA/size 2>/dev/null)" != $new ]; do
            n=$((n+1)); [ $n -gt 10 ] && { say "grow: the kernel did not take the new size: next start"; return; }
            sleep 1
        done
        z=$new
        sleep 2; node $DATA || { say "grow: partition $DATA gone after the re-read"; return; }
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
# system image does not touch them. It is on partition 4; without a usable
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
    if [ -e /sys/block/$N/${N}$DATA ]; then
        [ -b $W/part$DATA ] || node $DATA
        if ours $W/part$DATA $DATALABEL; then
            mkdir -p $W/data
            if grep -q " $W/data " /proc/mounts || mount -t ext4 -o noatime $W/part$DATA $W/data >> $LOG 2>&1 ||
                mount -t ext3 -o noatime $W/part$DATA $W/data >> $LOG 2>&1; then
                PB=$W/data/printers
            else
                say "could not mount partition $DATA"
            fi
        else
            say "partition $DATA is not our data partition"
        fi
    else
        say "no partition $DATA"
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
    mkdir -p $R
    grow
    pick_slot || { say "no system of ours on $D: stock stays"; return; }
    hand_over start_6270.sh
    job2
}
job2() {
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
    rc=$?
    say "x1_boot.sh ended ($rc); its log: /tmp/x1_boot.log"
    cp /tmp/x1_boot.log $R/var/log/x1_boot_last.log 2>/dev/null
    if [ $rc = 3 ] || [ $rc = 4 ]; then
        # not started, Sindoh's program goes on: there is nothing to stop when
        # the stick is pulled (4: this version's fault, so the start counts)
        say "not started: Sindoh's program goes on"
        [ $rc = 3 ] && uncount
        cp $LOG $R/var/log/x1_usb_last.log 2>/dev/null
        sync
        for m in $R/etc/dp200 $R/home/klipper/printer_data $W/data $R; do umount $m >> $LOG 2>&1; done
        return
    fi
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
    say "the stick is gone ($D): emergency stop, our programs ended"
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
        if [ ! -e /sys/block/$N/${N}$SLOT ] || ! ls $R/stage > /dev/null 2>&1; then
            lost
            return
        fi
    done
}
# started by the stick's start file (hand_over): already in the background
[ -n "$KLIP_STAGE2" ] && { job2; exit 0; }
# in the background: Sindoh's update script must
# get its answer at once, and goes on to unmount the first partition
job < /dev/null > /dev/null 2>&1 &
say "started in the background (log $LOG)"
exit 0
