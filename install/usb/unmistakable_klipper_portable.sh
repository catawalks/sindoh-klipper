#!/bin/sh
# DP200 family (DP200, DP201, DP203, DP102 and their other brand names):
# run our system from a USB stick ("portable", PROJECTS #13; the stick:
# docs/usb_stick_all_models.md). NOT RUN ON A PRINTER YET (2026-12-08).
# NOTHING is written to the printer: no file on its NAND is created or
# changed by us. Our system lives on the stick's third partition (ext3);
# what belongs to a printer (settings, print files) is on the stick's
# fourth, in a folder named by the printer's wired MAC address. Take the
# stick out and switch the printer off and on: it is a stock printer again.
# (As on a stock boot, DHCP rewrites /etc/resolv.conf.)
#
# How it starts: Sindoh's own /app/auto_update.sh decrypts and runs every
# unmistakable*.she in the stick's _update_rodin folder when a stick is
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
# not a DP200-family one (RODIN_), the kernel is not the one our tools were
# built for, our system is installed on this printer, it already ran in
# this power cycle, a Sindoh update is unfinished, the model ID is unknown,
# or the stick's partitions are not ours. A 3DWOX 1 (RODUP_) is not started
# yet: its config needs a look-only form first.
# Packed by install/x1/usb/pack_usb.py (no key, no network setting in it).
W=/tmp/k_usb
LOG=$W/log
mkdir -p $W
say() { echo "[klipper_usb] $*"; echo "$(cut -d' ' -f1 /proc/uptime) $*" >> $LOG; }

# the firmware line, read OUT of /snapshot_version.sh (never run: its first
# line writes the U-Boot env)
FW=$(sed -n "s/.*['\"]\([A-Z0-9]*_[0-9][0-9A-Za-z_]*\)['\"].*/\1/p" /snapshot_version.sh 2>/dev/null | head -n 1)
case "$FW" in
RODIN_*) FOLDER=_update_rodin ;;
RODUP_*) say "3DWOX 1 firmware ($FW): this stick does not start on a 3DWOX 1 yet: nothing done"; exit 0 ;;
*) say "not a DP200-family firmware (${FW:-no version found}): nothing done"; exit 0 ;;
esac
# upctool and cdc-acm.ko are built and tested for this kernel build
# (Sindoh's 2020 firmware, RODIN_200730_2)
KVER=3.2.0-g67a8e16
[ "$(uname -r)" = $KVER ] || { say "kernel $(uname -r), not $KVER (update the printer to Sindoh's 2020 firmware): nothing done"; exit 0; }
[ -f /app/upc.ko ] || { say "/app/upc.ko missing: nothing done"; exit 0; }
# a printer that has our system installed starts that by itself
[ -e /etc/dp200-boot.sh ] || [ -e /DEBUG_MACHINE ] &&
    { say "our system is installed on this printer (/etc/dp200-boot.sh or /DEBUG_MACHINE): nothing done"; exit 0; }
STICK=${1:-/mnt/sda1/$FOLDER}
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

job() {
    R=$W/root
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

    # ---- our system (partition 3) and the printers' folders (partition 4)
    n=0
    while [ ! -b ${D}3 ]; do
        n=$((n+1)); [ $n -gt 10 ] && { say "no third partition ${D}3 on the stick: stock stays"; return; }
        sleep 1
    done
    mkdir -p $R $W/data $W/run
    grep -q " $R " /proc/mounts || mount -t ext3 -o noatime ${D}3 $R >> $LOG 2>&1 ||
        { say "could not mount ${D}3: stock stays"; return; }
    [ -f $R/dp200/dp200-start.sh ] && [ -x $R/etc/dp200/rc.dp200 ] && [ -f $R/KLIPPER_USB ] ||
        { say "${D}3 is not our system (no dp200/dp200-start.sh, etc/dp200/rc.dp200 or KLIPPER_USB): stock stays"; umount $R; return; }
    say "our system: ${D}3 at $R, $(head -n 1 $R/KLIPPER_USB)"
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
    *) say "unknown model ID (${TLI:-none}): stock stays"; umount $R; return ;;
    esac
    [ -f $C/dp200_model_$FAMILY.cfg ] || { say "no dp200_model_$FAMILY.cfg on the stick: stock stays"; umount $R; return; }
    # this printer's folder, bound onto the system's printer_data. The
    # system's own config files (dp200_*) are copied into it at every
    # start, so a newer stick image brings its macros along; printer.cfg
    # and everything else in the folder is the owner's and is kept.
    NEW=
    MAC=$(sed 's/://g' /sys/class/net/eth0/address 2>/dev/null)
    if [ ${#MAC} = 12 ] && [ -b ${D}4 ] && mount -t ext3 -o noatime ${D}4 $W/data >> $LOG 2>&1 && [ -d $W/data/printers ]; then
        P=$W/data/printers/$MAC
        if [ ! -d $P/printer_data/config ]; then
            mkdir -p $P/printer_data
            cp -a $K/. $P/printer_data/ 2>> $LOG
            NEW=1
            say "new printer folder on the stick: printers/$MAC"
        fi
        cp -a $C/dp200_*.cfg $C/dp200_*.cfg.off $C/dp200_*.conf $P/printer_data/config/ 2>> $LOG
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
        say "no usable partition 4 or no wired MAC address: printer_data stays in the system partition"
        [ -f $C/dp200_model.cfg ] || NEW=1
    fi
    machine_cfg $C
    cp $C/dp200_model_$FAMILY.cfg $C/dp200_model.cfg
    # a DP201 has no heated bed: its own printer.cfg at the first start
    [ $FAMILY = dp201 ] && [ -n "$NEW" ] && cp $C/printer_dp201.cfg $C/printer.cfg
    chown -R 1000:1000 $C 2>/dev/null
    say "model: $TLI -> $FAMILY"
    echo "model=$TLI" > $R/etc/dp200/model
    rm -f $R/etc/dp200/on_nand          # logs and print files on the stick, not in RAM

    # ---- from here on stock is stopped; only a power cycle brings it back
    # its watcher first: when the program it watches ends, it copies a log
    # to the NAND (/resetlog.txt)
    for p in $(ps | grep '[r]eset_monitor' | awk '{print $1}'); do kill $p 2>/dev/null; done
    /app/tinydebug wdt disable >> $LOG 2>&1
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
    say "the stick is gone (${D}3): cores held, our programs ended"
    [ -x $W/upctool ] && $W/upctool --force stop >> $LOG 2>&1
    for p in $(ps | grep "[d]p200_screen.py\|[k]lippy.py\|[m]oonraker.py\|[u]streamer\|[n]ginx\|[u]pctool" | awk '{print $1}'); do
        kill -9 $p 2>/dev/null
    done
    [ -x /app/display.sh ] && /app/display.sh "USB stick removed" "Printer stopped" "heaters and motors off" "Power off and on" >/dev/null 2>&1
}
watch_stick() {
    while :; do
        sleep 2
        if [ ! -e /sys/block/$N/${N}3 ] || ! ls $R/dp200 > /dev/null 2>&1; then
            lost
            return
        fi
    done
}
# in the background: Sindoh's update script must get its answer at once
# (at power-on the whole stock boot waits for it)
job < /dev/null > /dev/null 2>&1 &
say "started in the background (log $LOG)"
exit 0
