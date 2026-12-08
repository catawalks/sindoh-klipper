#!/bin/sh
# 3DWOX 1X, stage 4 of the port: our Klipper firmware on both UPC cores,
# LOOK ONLY (klipper/config/x1/bringup/x1_stage4.cfg defines no output).
# Run on the printer's own Linux as root, from the SD card:
#   sh /tmp/sd/stage/x1_stage4.sh start [CONFIG]|status|stop
# With X1_PC=<the PC's address> in the environment, "start" also keeps a
# route to it so the PC can send the emergency stop:
#   curl -m 3 http://PRINTER:7126/
# CONFIG is a file next to this script (default x1_stage4.cfg, look only).
# The real config: "start printer.cfg" (with x1_printer.cfg and
# x1_macros.cfg next to it; klipper/config/x1/ in the repo).
# "start" stops Sindoh's motion program (x1_stop.sh); only a reboot
# brings the stock firmware back. Nothing is written to the eMMC.
# A shell over SSH (dropbear) has only /usr/bin:/bin: chroot, ip and
# killall are in the sbin folders (1X 2026-11-24).
export PATH=/usr/sbin:/sbin:/usr/bin:/bin:$PATH
# the Debian root: the installed copy when there is one, else the SD card
ROOT=$X1_ROOT
[ -n "$ROOT" ] || { ROOT=/tmp/sd; [ -x /userdata/klipper/root/usr/bin/python3 ] && ROOT=/userdata/klipper/root; }
ST=$ROOT/stage
U=$ST/bin/upctool
# The 2X (board name TOC, sindoh docs/2x.md) has other pins and two heads:
# only its own configs (x2_*) may be started there, and the 1X's motor
# driver tool is not run (its select lines are not checked on that board).
BOARD=$(cat /sys/kernel/board_name 2>/dev/null)
K=/home/klipper
inroot() { chroot $ROOT /usr/bin/env -i PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin HOME=/root "$@"; }
mounts() {
    grep -q " $ROOT/proc " /proc/mounts || mount -t proc proc $ROOT/proc
    grep -q " $ROOT/sys " /proc/mounts || mount -t sysfs sysfs $ROOT/sys
    if ! grep -q " $ROOT/dev " /proc/mounts; then
        mount -t tmpfs -o mode=755,size=512k dev $ROOT/dev
        mknod -m 666 $ROOT/dev/null c 1 3
        mknod -m 666 $ROOT/dev/zero c 1 5
        mknod -m 666 $ROOT/dev/full c 1 7
        mknod -m 666 $ROOT/dev/random c 1 8
        mknod -m 666 $ROOT/dev/urandom c 1 9
        mknod -m 666 $ROOT/dev/tty c 5 0
        mknod -m 666 $ROOT/dev/ptmx c 5 2
        mkdir -p $ROOT/dev/pts $ROOT/dev/shm
        ln -s /proc/self/fd $ROOT/dev/fd
    fi
    grep -q " $ROOT/dev/pts " /proc/mounts || mount -t devpts devpts $ROOT/dev/pts
    grep -q " $ROOT/dev/shm " /proc/mounts || mount -t tmpfs -o size=64m shm $ROOT/dev/shm
    # root-only devices for upctool (UPC cores, DTCM through /dev/mem)
    for d in upc0 upc1 mem; do [ -e $ROOT/dev/$d ] || cp -a /dev/$d $ROOT/dev/; done
}
# Cold start (no Sindoh program has run since power-on): every SoC GPIO is
# an input until someone makes it an output. Sindoh's motion program does
# that at its start; ours is the firmware's pin set-up (fork c98875651),
# for the pins the config names: the driver enables, the fans, the level
# sensor enable. Until 2026-11-27 a table here set 40 pins from a
# comparison with a stock start. Without it the printer homed, heated and
# printed that day, so the rest of that table is not needed on a 1X: the
# step and direction lines, the microstep pins (x1_tmc.py selects 16
# microsteps by register), 156, the press clutch
# (148, 191), the test pin (107), 174, 177, the enables of motor slots a
# 1X does not have (53, 96) and the second hot end fan (225, 2X). 69
# ("nozzle voltage on") was not needed for that either, nor for the
# nozzle touch (it powers the nozzle's I2C chip); x1_printer.cfg holds
# it high as stock does. The
# table is in git history (commit 8af09c5) and in sindoh docs/1x.md.
case "$1" in
start)
    # (the card is a mount of its own; an installed root is a folder on /userdata)
    [ -x $ROOT/usr/bin/python3 ] || { echo "no Debian root at $ROOT (card not mounted?)"; exit 1; }
    # (checked before anything is stopped)
    # each board starts only its own configs: 1X x1_*/printer.cfg, 2X
    # (TOC) x2_*, 7X and 5X (H_r1) x7_* (its look-only x7_stage4.cfg first)
    CFG=${2:-x1_stage4.cfg}
    case "$BOARD" in
    1X_r1) ;;
    H_r1) [ -z "$2" ] && CFG=x7_stage4.cfg
          case "$CFG" in x7_*) ;; *) echo "x1_stage4: board H_r1 (7X, 5X): only x7_* configs start here"; exit 1 ;; esac ;;
    *) [ -z "$2" ] && CFG=x2_stage4.cfg
       case "$CFG" in x2_*) ;; *) echo "x1_stage4: board $BOARD is not a 1X: only x2_* configs start here"; exit 1 ;; esac ;;
    esac
    [ -f $ST/$CFG ] || { echo "no $ST/$CFG"; exit 1; }
    sh $ST/x1_stop.sh $U || exit 1
    mounts
    install -m 755 $U $ROOT/usr/local/bin/upctool
    mkdir -p $ROOT$K/printer_data/config $ROOT$K/printer_data/logs $ROOT$K/printer_data/comms
    C=$ROOT$K/printer_data/config
    # The real config is three files, as on the DP200: printer.cfg (the
    # owner's: kept once it is there, SAVE_CONFIG writes into it) and the
    # two includes, replaced at every start. Any other CONFIG is a test
    # config and replaces printer.cfg.
    # 2X: the same three-file layout with x2_ names; its owner's file is
    # started as "x2_user_printer.cfg" (klipper/config/x2/printer.cfg).
    # 7X: x7_ names, its owner's file started as "x7_user_printer.cfg"
    # (klipper/config/x7/printer.cfg), the model file (7X or 5X) with it.
    case "$BOARD" in
    1X_r1) INC=x1_printer.cfg; OWN=printer.cfg; INCS="x1_printer.cfg x1_macros.cfg" ;;
    H_r1) INC=x7_printer.cfg; OWN=x7_user_printer.cfg
          INCS="x7_printer.cfg x7_macros.cfg x7_thermistors.cfg x7_model_7x.cfg x7_model_5x.cfg" ;;
    *) INC=x2_printer.cfg; OWN=x2_user_printer.cfg; INCS="x2_printer.cfg x2_thermistors.cfg x2_board_r2.cfg" ;;
    esac
    for f in $INCS; do [ -f $ST/$f ] && cp $ST/$f $C/; done
    # this printer's own values from its board name and Sindoh's database
    # (read only; the configs include x2_machine*.cfg / x7_machine*.cfg)
    case "$BOARD" in
    1X_r1) ;;
    H_r1) [ -f $ST/x7_machine_cfg.sh ] && sh $ST/x7_machine_cfg.sh $C/x7_machine.cfg ;;
    *) [ -f $ST/x2_machine_cfg.sh ] && sh $ST/x2_machine_cfg.sh $C/x2_machine.cfg ;;
    esac
    if [ "$CFG" = $OWN ] && grep -q "include $INC" $C/printer.cfg 2>/dev/null; then
        echo "x1_stage4: keeping the printer.cfg already there"
    else
        [ -f $C/printer.cfg ] && grep -q "include $INC" $C/printer.cfg && cp $C/printer.cfg $C/printer.cfg.kept
        cp $ST/$CFG $C/printer.cfg
    fi
    # Motor drivers: set up by the stock program at boot (look only), or
    # by us on a start without it.
    # (the stock system has no Python: the card's, with the UART node)
    [ -e $ROOT/dev/ttyS2 ] || cp -a /dev/ttyS2 $ROOT/dev/
    if [ "$BOARD" != 1X_r1 ]; then
        echo "x1_stage4: board $BOARD: motor drivers left as stock set them"
    elif [ -e /tmp/x1_cold ]; then        # cold start (x1_hook.sh): we write the set-up
        inroot /usr/bin/python3 /stage/x1_tmc.py setup --yes > /tmp/x1_tmc.log 2>&1
        rc=$?
        cat /tmp/x1_tmc.log
        [ $rc -eq 0 ] || { echo "x1_stage4: motor driver set-up failed, not starting"; exit 1; }
    else
        [ -f $ST/x1_tmc.py ] && inroot /usr/bin/python3 /stage/x1_tmc.py check | tail -1
    fi
    cp $ST/x1_query.py $ST/x1_gcode.py $ST/x1_estopd.py $ROOT$K/
    inroot chown -R klipper:klipper $K/printer_data $K/x1_query.py $K/x1_gcode.py $K/x1_estopd.py
    # Each board its own firmware pair. The 7X's FM core: extruder engine
    # 4, feed engine 3 (fork config/x7_fm.config); its IO core reads the
    # chamber's ADC input. The 2X's pair is the six-engine build. A root
    # made for one model carries its pair under the x1 names; the
    # all-models stick carries klipper_x2_* and klipper_x7_io.bin as well.
    FM=$ST/fw/klipper_x1_fm.bin; IO=$ST/fw/klipper_x1_io.bin
    case "$BOARD" in
    1X_r1) ;;
    H_r1) FM=$ST/fw/klipper_x7_fm.bin
          [ -f $ST/fw/klipper_x7_io.bin ] && IO=$ST/fw/klipper_x7_io.bin ;;
    *) [ -f $ST/fw/klipper_x2_fm.bin ] && FM=$ST/fw/klipper_x2_fm.bin
       [ -f $ST/fw/klipper_x2_io.bin ] && IO=$ST/fw/klipper_x2_io.bin ;;
    esac
    [ -f $FM ] && [ -f $IO ] || { echo "x1_stage4: no $FM or $IO"; exit 1; }
    echo "x1_stage4: firmware $(basename $IO) $(basename $FM)"
    $U --force --dtcm 0xf9880000 load $IO $FM || exit 1
    rm -f $ROOT/tmp/klipper_upc_fm $ROOT/tmp/klipper_upc_io
    inroot /usr/local/bin/upctool --force --dtcm 0xf9880000 bridge \
        -f /tmp/klipper_upc_fm -i /tmp/klipper_upc_io > $ROOT/tmp/bridge.log 2>&1 &
    sleep 2
    inroot su -s /bin/sh klipper -c "cd $K && exec $K/klippy-env/bin/python $K/klipper/klippy/klippy.py \
        $K/printer_data/config/printer.cfg -l $K/printer_data/logs/klippy.log \
        -a $K/printer_data/comms/klippy.sock" > $ROOT/tmp/klippy.out 2>&1 &
    # Emergency stop over the network: any connection to port 7126 shuts
    # Klipper down (motors stop, heaters off). X1_PC is the dev PC; the
    # printer has two ports on one network, so answers to it are pinned
    # to the wired one while Klipper runs.
    if [ -n "$X1_PC" ]; then
        ETH=$(ip -4 addr show eth0 | awk '/inet /{sub("/.*","",$2); print $2}')
        [ -n "$ETH" ] && ip route replace $X1_PC/32 dev eth0 src $ETH
    fi
    inroot su -s /bin/sh klipper -c "exec $K/klippy-env/bin/python $K/x1_estopd.py         $K/printer_data/comms/klippy.sock 7126" > $ROOT/tmp/estopd.log 2>&1 &
    echo "x1_stage4: started (give Klipper about 20 s, then: $0 status)"
    ;;
status)
    $U --dtcm 0xf9880000 info
    inroot su -s /bin/sh klipper -c "$K/klippy-env/bin/python $K/x1_query.py $K/printer_data/comms/klippy.sock"
    ;;
stop)
    [ -n "$X1_PC" ] && ip route del $X1_PC/32 2>/dev/null
    for p in klippy.py x1_estopd.py "upctool --force --dtcm 0xf9880000 bridge"; do
        pid=$(ps | grep "$p" | grep -v grep | awk '{print $1}'); [ -n "$pid" ] && kill $pid
    done
    sleep 1
    $U --passive --force stop
    echo "x1_stage4: stopped, cores held. Reboot to get the stock firmware back."
    ;;
*)  echo "usage: $0 start|status|stop"; exit 1 ;;
esac
