#!/bin/sh
# DP200 family (DP200, DP201, DP203, DP102 and their other brand names)
# and the 3DWOX 1: run our system from a USB stick ("portable", PROJECTS #13; the stick:
# docs/usb_stick_all_models.md). NOT RUN ON A PRINTER YET (2026-12-08).
# NOTHING is written to the printer: no file on its NAND is created or
# changed by us. Our system lives on the stick's second or third partition
# (ext3, the same system for every model; two places, for updates, see
# "shared" below); what belongs to a printer (settings, print files) is on
# the stick's fourth, in a folder named by the printer's wired MAC address. Take the
# stick out and switch the printer off and on: it is a stock printer again.
# (As on a stock boot, DHCP rewrites /etc/resolv.conf.)
#
# How it starts: Sindoh's own /app/auto_update.sh decrypts and runs every
# unmistakable*.she in the stick's _update_rodin folder (_update_rodin_up
# on a 3DWOX 1) when a stick is
# found: at power-on with the stick in (from /etc/profile, BEFORE WiFi and
# Sindoh's program are started) or when it is put in. It calls this script
# with the folder as $1 and waits for it, so this script only checks,
# starts a background job and returns.
#
# The background job waits until Sindoh's program runs and the network has
# had its time, mounts our system at /tmp/k_usb/root and the printers'
# folders at /tmp/k_usb/data (RAM directories as mount points), reads this
# printer's model and motor currents from Sindoh's database (read only),
# stops Sindoh's programs and runs our normal start script,
# dp200-start.sh, from the stick.
#
# It does nothing, and says why in /tmp/k_usb/log, when: the firmware is
# not a DP200-family (RODIN_) or 3DWOX 1 (RODUP_) one, the kernel is not
# the one our tools were built for, our system is installed on this
# printer, it already ran in this power cycle, a Sindoh update is
# unfinished, the model ID is unknown or belongs to the other firmware
# line, the stick's partitions are not ours, or a 3DWOX 1's driver board
# cannot be told for certain.
#
# The 3DWOX 1 (NO 3DWOX 1 HAS RUN THIS; the DP200 config with the files of
# klipper/config/3dwox1). It has one of two driver boards, and the wrong
# board's file would be the wrong motor current (the TMC2224 file's 99 is
# the A4982's maximum). The board is read twice while Sindoh's program
# still runs, and both must agree or stock stays:
#  - the board-select pin, GPIO 64, which Sindoh's program exported and
#    does not invert (read from the program 2026-12-08, never on a
#    printer): 1 = A4982 ("Old Board"), 0 = TMC2224 ("New Board");
#  - the X, Y and E motor current outputs Sindoh's program set (counts
#    high/low of PWM blocks 27, 29, 31; read only, through our Python and
#    /dev/mem): 199/1 on all three is the TMC2224 board, which the
#    program forces to offset 99; anything else is the A4982 board. Z is
#    no guide: the program moves it between 0 and 30.
# The TMC2224s keep the set-up Sindoh's program gave them at this boot.
# Packed by install/x1/usb/pack_usb.py (no key, no network setting in it).
W=/tmp/k_usb
LOG=$W/log
mkdir -p $W
say() { echo "[klipper_usb] $*"; echo "$(cut -d' ' -f1 /proc/uptime) $*" >> $LOG; }

# the firmware line, read OUT of /snapshot_version.sh (never run: its first
# line writes the U-Boot env)
FW=$(sed -n "s/.*['\"]\([A-Z0-9]*_[0-9][0-9A-Za-z_]*\)['\"].*/\1/p" /snapshot_version.sh 2>/dev/null | head -n 1)
case "$FW" in
RODIN_*) FOLDER=_update_rodin; LINE=dp200 ;;
RODUP_*) FOLDER=_update_rodin_up; LINE=3dwox1 ;;
*) say "not a DP200-family or 3DWOX 1 firmware (${FW:-no version found}): nothing done"; exit 0 ;;
esac
# upctool and cdc-acm.ko are built and tested for this kernel build
# (Sindoh's 2020 firmware, RODIN_200730_2; the 3DWOX 1's RODUP_ firmware
# names the same kernel version)
KVER=3.2.0-g67a8e16
[ "$(uname -r)" = $KVER ] || { say "kernel $(uname -r), not $KVER (update the printer to Sindoh's 2020 firmware): nothing done"; exit 0; }
[ -f /app/upc.ko ] || { say "/app/upc.ko missing: nothing done"; exit 0; }
# a printer that has our system installed starts that by itself
[ -e /etc/dp200-boot.sh ] || [ -e /DEBUG_MACHINE ] &&
    { say "our system is installed on this printer (/etc/dp200-boot.sh or /DEBUG_MACHINE): nothing done"; exit 0; }
STICK=${1:-/mnt/sda1/$FOLDER}
if [ -z "$KLIP_STAGE2" ]; then       # (our own copy in the system starts below)
# once per power cycle (the stock hotplug script runs for every partition
# of the stick, so this is called more than once)
mkdir $W/started 2>/dev/null || { say "already started in this power cycle: nothing done"; exit 0; }
for f in /updating_usb /updating_network; do
    [ -e $f ] && { say "Sindoh update unfinished ($f): nothing done"; exit 0; }
done
# the stick's device: the partition mounted where this folder is
MP=$(echo "$STICK" | sed "s|/$FOLDER.*||")
P1=$(awk -v m="$MP" '$2 == m {print $1}' /proc/mounts | head -n 1)
case "$P1" in
/dev/sd[a-z]1) D=${P1%1} ;;
*) say "cannot tell the stick's device from $MP ($P1): nothing done"; exit 0 ;;
esac
N=${D#/dev/}
fi
R=$W/root               # our system is mounted here
DATALABEL=klip-data     # partition 4, the printers' folders (ext3)
DATA=4

# The stick's partitions through our own device nodes, made from the
# numbers in /sys ($W/part2, $W/part3, $W/part4): after the kernel reads a changed
# partition table again, a printer's device manager can drop the entries
# in /dev and not make them again (seen on the 1X, 2026-11-30).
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
usable() { [ -f $R/dp200/dp200-start.sh ] && [ -x $R/etc/dp200/rc.dp200 ] && [ -f $R/KLIPPER_USB ]; }
mount_slot() { mount -t ext3 -o noatime $W/part$1 $R >> $LOG 2>&1; }

# First start on a stick larger than the image: partition 4 (the last one)
# is stretched to the end of the stick and its file system grown, once, as
# on the 1X and 2X (install/x1/usb/unmistakable_klipper_usb.sh). Only on
# our own partition (label klip-data). Anything that does not look right:
# the stick is left as it is and runs at its size; a stick whose table was
# grown but whose file system was not is finished on the next start.
# NOT RUN ON A PRINTER.
#  - the table (grow_table): with the printer's own dd, hexdump and fdisk
#    (fdisk writes the same table back and has the kernel read it again),
#    while nothing of the stick is mounted;
#  - the file system (grow_fs): the printer has no e2fsck or resize2fs, so
#    our system's are used, once our system is mounted and before
#    partition 4 is (resize2fs wants /proc: mounted in our system for it).
grow_table() {
    PD=$W/part$DATA
    node $DATA || { say "grow: no partition $DATA in /sys"; return; }
    ours $PD $DATALABEL || { say "grow: partition $DATA is not our data partition: not grown"; return; }
    s=$(cat /sys/block/$N/${N}$DATA/start 2>/dev/null); z=$(cat /sys/block/$N/${N}$DATA/size 2>/dev/null)
    t=$(cat /sys/block/$N/size 2>/dev/null)
    [ -n "$s" ] && [ -n "$z" ] && [ -n "$t" ] || { say "grow: sizes not readable"; return; }
    new=$(( (t - s) / 2048 * 2048 ))         # whole MB, to the end of the stick
    [ $new -gt $((z + 204800)) ] || return   # less than 100 MB to gain
    # the size field of partition entry 4 (446 + 3 * 16 + 12) must hold the
    # size the kernel shows
    [ "$(le32 $D 506)" = "$z" ] || { say "grow: the partition table does not match the kernel: not grown"; return; }
    n=0                                      # Sindoh's update script unmounts partition 1 after us
    while grep -q "^${D}1 " /proc/mounts; do n=$((n+1)); [ $n -gt 30 ] && break; sleep 1; done
    grep -q "^$D" /proc/mounts && { say "grow: the stick is still mounted: not grown"; return; }
    say "grow: partition $DATA from $((z / 2048)) MB to $((new / 2048)) MB"
    o=$(printf '\\%03o\\%03o\\%03o\\%03o' $((new & 255)) $((new >> 8 & 255)) $((new >> 16 & 255)) $((new >> 24 & 255)))
    printf "$o" | dd of=$D bs=1 seek=506 count=4 conv=notrunc 2>> $LOG || { say "grow: table write failed"; return; }
    sync
    printf 'w\n' | fdisk $D >> $LOG 2>&1
    n=0
    while [ "$(cat /sys/block/$N/${N}$DATA/size 2>/dev/null)" != $new ]; do
        n=$((n+1)); [ $n -gt 10 ] && { say "grow: the kernel did not take the new size: next start"; return; }
        sleep 1
    done
    sleep 2
}
grow_fs() {
    PD=$W/part$DATA
    ours $PD $DATALABEL || return
    z=$(cat /sys/block/$N/${N}$DATA/size 2>/dev/null)
    # the file system: blocks (superblock +4) of 1024 << log size (+24) bytes
    bc=$(le32 $PD 1028); lg=$(le32 $PD 1048)
    [ -n "$z" ] && [ -n "$bc" ] && [ -n "$lg" ] || { say "grow: superblock not readable"; return; }
    fs=$(( bc * (2 << lg) ))                 # in 512-byte sectors
    [ $z -gt $((fs + 204800)) ] || return    # the file system fills the partition: done
    [ -x $R/usr/sbin/e2fsck ] && [ -x $R/usr/sbin/resize2fs ] || { say "grow: our system has no e2fsck or resize2fs: runs at the old size"; return; }
    say "grow: file system from $((fs / 2048)) MB to $((z / 2048)) MB"
    mm=$(cat /sys/block/$N/${N}$DATA/dev 2>/dev/null)
    rm -f $R/tmp/klip_part$DATA
    mknod $R/tmp/klip_part$DATA b ${mm%:*} ${mm#*:} || { say "grow: no device node in our system"; return; }
    mount -t proc proc $R/proc >> $LOG 2>&1
    chroot $R /usr/sbin/e2fsck -fy /tmp/klip_part$DATA >> $LOG 2>&1
    if [ $? -le 1 ]; then
        chroot $R /usr/sbin/resize2fs /tmp/klip_part$DATA >> $LOG 2>&1 && say "grow: done" || say "grow: resize2fs failed: runs at the old size"
    else
        say "grow: e2fsck found errors: file system not grown"
    fi
    umount $R/proc >> $LOG 2>&1
    rm -f $R/tmp/klip_part$DATA
}

# This printer's own stock values into dp200_machine.cfg, as the installer
# does (install/usb/unmistakable_klipper_install.sh, machine_cfg): motor
# current offsets from karas.db CONF_ENGINE_PWM row NO=4. Anything missing
# or out of range: no file, and the shared defaults in dp200_printer.cfg stay.
machine_cfg() {     # $1 = config folder
    DB=/app/nvram/karas.db
    rm -f $1/dp200_machine.cfg
    [ -f $DB ] || { say "machine cfg: no $DB"; return 1; }
    OFFS=$(sqlite3 $DB "select MOTOR_PWM_XOFFSET, MOTOR_PWM_YOFFSET, MOTOR_PWM_ZOFFSET, MOTOR_PWM_EOFFSET from CONF_ENGINE_PWM where NO=4" 2>/dev/null)
    say "machine cfg: karas.db motor offsets X|Y|Z|E = $OFFS"
    echo "$OFFS" | awk -F'|' -v fw="$FW" '
        NF != 4 { exit 1 }
        { for (i = 1; i <= 4; i++) if ($i !~ /^-?[0-9]+$/ || $i < -99 || $i > 99) exit 1 }
        { split("x y z e", ax, " ")
          print "# Generated at every start from this printer'"'"'s stock database"
          print "# (karas.db CONF_ENGINE_PWM NO=4, firmware " fw "). Put your own"
          print "# overrides in printer.cfg."
          for (i = 1; i <= 4; i++) {
              n = (100 + $i) * 255 / 200
              c = (n == int(n)) ? n : int(n) + 1
              v = (c + 0.25) / 255
              printf "\n[output_pin motor_current_%s]\n# MOTOR_PWM_%sOFFSET %d\nvalue: %.4f\nshutdown_value: %.4f\n", ax[i], toupper(ax[i]), $i, v, v
          } }' > $W/dp200_machine.cfg || { say "machine cfg: offsets not usable, shared defaults kept"; rm -f $W/dp200_machine.cfg; return 1; }
    cp $W/dp200_machine.cfg $1/dp200_machine.cfg && rm -f $W/dp200_machine.cfg
}

# The 3DWOX 1's driver board (see the top): BOARD=trinamic or allegro, or
# no answer. Reads only; Sindoh's program still runs.
PWM_PY='
import mmap, struct
m = mmap.mmap(0, 0x2000, mmap.MAP_SHARED, mmap.PROT_READ, offset=0xf9305000)
print(" ".join("%d/%d" % struct.unpack_from("<II", m, 0x100 * n - 0x1000 + 8) for n in (27, 29, 30, 31)))
'
board_3dwox1() {
    BOARD=
    G=/sys/class/gpio/gpio64
    PIN=$(cat $G/value 2>/dev/null)
    if [ "$(cat $G/active_low 2>/dev/null)" = 1 ]; then
        case "$PIN" in 0) PIN=1 ;; 1) PIN=0 ;; esac
    fi
    CUR=$(chroot $R /usr/bin/python3 -I -c "$PWM_PY" < /dev/mem 2>> $LOG)
    say "driver board: select pin (GPIO 64) ${PIN:-not readable}; stock's current counts X Y Z E: ${CUR:-not readable}"
    BOARD=$(echo "$PIN $CUR" | awk '
        NF != 5 || ($1 != 0 && $1 != 1) { exit }
        { n99 = 0
          for (i = 2; i <= 5; i++) {
              if (i == 4) continue                      # Z
              if (split($i, c, "/") != 2 || c[1] + c[2] != 200 || c[1] < 1 || c[1] > 199) exit
              if (c[1] == 199) n99++
          }
          if ($1 == 0 && n99 == 3) print "trinamic"
          if ($1 == 1 && n99 < 3) print "allegro" }')
    [ -n "$BOARD" ]
}

# a refusal once the stick's system is mounted: the log goes onto the
# stick, where the owner can read it on a PC (the RAM copy is gone at
# power-off)
keep_log() { cp $LOG $R/var/log/k_usb_last.log 2>/dev/null; sync; }

job() {
    # ---- wait for the stock boot: Sindoh's program up (3 min at most),
    # then the radio with an address or 60 s (stopping the program earlier
    # left a 3DWOX 1's radio without scans, Fredrik Gustafsson's finding)
    n=0
    while [ -z "$(pidof UIManager)" ]; do
        n=$((n+1)); [ $n -gt 180 ] && { say "Sindoh's program did not start in 3 min: stock stays"; return; }
        sleep 1
    done
    say "Sindoh's program up after $n s"
    n=0
    while [ $n -lt 60 ]; do
        ifconfig mlan0 2>/dev/null | grep -q 'inet addr' && break
        n=$((n+1)); sleep 1
    done
    say "network wait $n s"
    sleep 15
    for f in /updating_usb /updating_network; do
        [ -e $f ] && { say "Sindoh update unfinished ($f): stock stays"; return; }
    done

    # ---- our system (partition 2 or 3)
    n=0
    while [ ! -e /sys/block/$N/${N}2 ]; do
        n=$((n+1)); [ $n -gt 10 ] && { say "no second partition ${D}2 on the stick: stock stays"; return; }
        sleep 1
    done
    mkdir -p $R $W/data $W/run
    grow_table
    pick_slot || { say "no system of ours on $D: stock stays"; return; }
    hand_over start_6170.sh
    job2
}
job2() {
    K=$R/home/klipper/printer_data
    C=$K/config
    # the model, with the stock program's own table (the installer's)
    TLI=$(sqlite3 /app/nvram/karas.db 'select MachineTLI from INST_MACHINE' 2>/dev/null | head -n 1)
    case "$TLI" in
    3DP200|3DP102|3DP200K|3DP200A|3DP200CM|3DP200J|3DP200Q|3DP102Q|3DP200KQ|3DP200AQ|\
    3DP200CMQ|3DP200JQ|3DP200H|3DP200CMH|3DP200JH|3DP200KH|3DP200C|3DP200CQ|\
    ST3DP1|ST3DP1Q|LEON3D|LEON3DQ) FAMILY=dp200 ;;
    3DP201*|3DP202*|ORAL3DQ|RDPL*|3DPL*) FAMILY=dp201 ;;
    3DP203KQ) FAMILY=dp203 ;;
    # the 3DWOX 1 and its other names (the Mimaki 3DFF-222 differs in the
    # cartridge check only)
    3D1Q|3D1AQ|3D1CQ|3D1KQ|3DP103|RDPU0000-SQ|3D1H|3D1AH|3D1CH|3D1KH|3DP103H|RDPU0000-H|3D1JQ|3D1JH) FAMILY=3dwox1 ;;
    *) say "unknown model ID (${TLI:-none}): stock stays"; uncount; keep_log; umount $R; return ;;
    esac
    case "$LINE:$FAMILY" in
    3dwox1:3dwox1|dp200:dp20[0-9]) ;;
    *) say "model ID $TLI does not go with firmware $FW: stock stays"; uncount; keep_log; umount $R; return ;;
    esac
    # the model file; the 3DWOX 1 has the DP200's bed and its own files
    MODELCFG=dp200_model_$FAMILY.cfg
    if [ $FAMILY = 3dwox1 ]; then
        MODELCFG=dp200_model_dp200.cfg
        for f in 3dwox1_printer.cfg 3dwox1_board_trinamic.cfg 3dwox1_board_allegro.cfg printer_3dwox1.cfg; do
            [ -f $C/$f ] || { say "no $f on the stick: stock stays"; keep_log; umount $R; return; }
        done
        board_3dwox1 || { say "the driver board cannot be told for certain (pin and currents above must agree): stock stays"
            # (currents not readable: our Python may be what is broken, so that counts)
            [ -n "$CUR" ] && uncount
            keep_log; umount $R; return; }
        say "driver board: $BOARD"
    fi
    [ -f $C/$MODELCFG ] || { say "no $MODELCFG on the stick: stock stays"; keep_log; umount $R; return; }
    # this printer's folder, bound onto the system's printer_data. The
    # system's own config files (dp200_*) are copied into it at every
    # start, so a newer stick image brings its macros along; printer.cfg
    # and everything else in the folder is the owner's and is kept.
    NEW=
    PFOLDER=
    MAC=$(sed 's/://g' /sys/class/net/eth0/address 2>/dev/null)
    node $DATA && grow_fs
    # the folder is on the data partition; without a usable one it is made
    # in the system partition (printers/ there), so that printers of
    # different models never share one printer_data
    [ ${#MAC} = 12 ] || MAC=nomac
    if [ -e $W/part$DATA ] && mount -t ext3 -o noatime $W/part$DATA $W/data >> $LOG 2>&1 && [ -d $W/data/printers ]; then
        PB=$W/data/printers
    else
        say "no usable partition $DATA: this printer's folder is made in the system partition"
        PB=$R/printers
    fi
    if mkdir -p $PB/$MAC; then
        P=$PB/$MAC
        PFOLDER=1
        if [ ! -d $P/printer_data/config ]; then
            mkdir -p $P/printer_data
            cp -a $K/. $P/printer_data/ 2>> $LOG
            NEW=1
            say "new printer folder on the stick: printers/$MAC"
        fi
        cp -a $C/dp200_*.cfg $C/dp200_*.cfg.off $C/dp200_*.conf $P/printer_data/config/ 2>> $LOG
        [ $FAMILY = 3dwox1 ] && cp -a $C/3dwox1_*.cfg $C/printer_3dwox1.cfg $P/printer_data/config/ 2>> $LOG
        echo "$TLI $FW" > $P/MODEL
        if mount -o bind $P/printer_data $K >> $LOG 2>&1; then
            say "printer folder: printers/$MAC"
        else
            say "could not bind the printer folder: printer_data stays in the system partition"
        fi
        # etc/dp200 holds the system's start files AND the printer's
        # settings (WiFi networks, static addresses, time zone, camera):
        # the printer's copy gets the system's files anew at every start,
        # keeps everything else, and is bound over the system's
        mkdir -p $P/etc_dp200
        for f in $R/etc/dp200/*; do
            [ -f "$f" ] || continue
            case "$(basename $f)" in
            rc.dp200|init.mainline|build) cp -a $f $P/etc_dp200/ ;;
            *) [ -e $P/etc_dp200/$(basename $f) ] || cp -a $f $P/etc_dp200/ ;;
            esac
        done
        [ -x $P/etc_dp200/rc.dp200 ] && mount -o bind $P/etc_dp200 $R/etc/dp200 >> $LOG 2>&1 ||
            say "could not bind the settings folder: network settings stay in the system partition"
    else
        say "no printer folder could be made: printer_data stays in the system partition"
        [ -f $C/dp200_model.cfg ] || NEW=1
    fi
    if [ $FAMILY = 3dwox1 ]; then
        # the board's file under the name printer_3dwox1.cfg includes. On the
        # TMC2224 board the database's offsets are not what stock runs: no
        # dp200_machine.cfg, the board file has the currents
        cp $C/3dwox1_board_$BOARD.cfg $C/3dwox1_board.cfg
        if [ $BOARD = allegro ]; then machine_cfg $C; else rm -f $C/dp200_machine.cfg; fi
        # its own printer.cfg at the first start; also when there is no
        # printer folder and the one in the system partition is another
        # model's (the stick ran elsewhere; that file is kept beside it)
        if [ -z "$NEW" ] && [ -z "$PFOLDER" ] && ! grep -q '^\[include 3dwox1_printer.cfg\]' $C/printer.cfg 2>/dev/null; then
            cp $C/printer.cfg $C/printer.cfg.other_model 2>/dev/null
            say "printer.cfg was not a 3DWOX 1's: kept as printer.cfg.other_model"
            NEW=1
        fi
        [ -n "$NEW" ] && cp $C/printer_3dwox1.cfg $C/printer.cfg
    else
        machine_cfg $C
    fi
    cp $C/$MODELCFG $C/dp200_model.cfg
    # a DP201 has no heated bed: its own printer.cfg at the first start
    [ $FAMILY = dp201 ] && [ -n "$NEW" ] && cp $C/printer_dp201.cfg $C/printer.cfg
    chown -R 1000:1000 $C 2>/dev/null
    say "model: $TLI -> $FAMILY${BOARD:+ ($BOARD board)}"
    echo "model=$TLI" > $R/etc/dp200/model
    rm -f $R/etc/dp200/on_nand          # logs and print files on the stick, not in RAM

    # ---- from here on stock is stopped; only a power cycle brings it back
    # its watcher first: when the program it watches ends, it copies a log
    # to the NAND (/resetlog.txt)
    for p in $(ps | grep '[r]eset_monitor' | awk '{print $1}'); do kill $p 2>/dev/null; done
    /app/tinydebug wdt disable >> $LOG 2>&1
    # the system is shared with the 1X, 2X, 7X and 5X, whose start puts
    # its own build of upctool in usr/local/bin: ours back
    [ -f $R/usr/local/bin/upctool.dp200 ] && cp -p $R/usr/local/bin/upctool.dp200 $R/usr/local/bin/upctool
    # a copy of upctool in RAM, for the stop when the stick is pulled
    cp $R/dp200/upctool $W/upctool 2>/dev/null && chmod 755 $W/upctool
    # dp200-start.sh stops Sindoh's program, browser, web server and
    # camera, then starts ours; its pid files go to RAM, not /var/run
    DP200_RUN=$W/run
    export DP200_RUN
    sh $R/dp200/dp200-start.sh >> $LOG 2>&1
    say "dp200-start.sh ended ($?); its log: $R/var/log/dp200-start.log"
    cp $LOG $R/var/log/k_usb_last.log 2>/dev/null
    sync
    watch_stick
}
# The stick pulled while our system runs: it cannot go on without its
# files, so it is stopped safely. The UPC cores are put in reset from the
# RAM copy of upctool (heaters, motors and fans off at once), our programs
# are ended, and a message is shown with Sindoh's own text tool. Putting
# the stick back does not restart it: power off and on. This loop and what
# it calls run from RAM and the printer's own programs.
lost() {
    say "the stick is gone (${D}$SLOT): cores held, our programs ended"
    [ -x $W/upctool ] && $W/upctool --force stop >> $LOG 2>&1
    for p in $(ps | grep "[d]p200_screen.py\|[k]lippy.py\|[m]oonraker.py\|[u]streamer\|[n]ginx\|[u]pctool" | awk '{print $1}'); do
        kill -9 $p 2>/dev/null
    done
    [ -x /app/display.sh ] && /app/display.sh "USB stick removed" "Printer stopped" "heaters and motors off" "Power off and on" >/dev/null 2>&1
}
watch_stick() {
    while :; do
        sleep 2
        if [ ! -e /sys/block/$N/${N}$SLOT ] || ! ls $R/dp200 > /dev/null 2>&1; then
            lost
            return
        fi
    done
}
# started by the stick's start file (hand_over): already in the background
[ -n "$KLIP_STAGE2" ] && { job2; exit 0; }
# in the background: Sindoh's update script must get its answer at once
# (at power-on the whole stock boot waits for it)
job < /dev/null > /dev/null 2>&1 &
say "started in the background (log $LOG)"
exit 0
