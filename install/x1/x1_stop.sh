#!/bin/sh
# 3DWOX 1X: stop Sindoh's motion program and take the UPC cores, with the
# heater outputs OFF. Run on the printer's own Linux (BusyBox), as root.
#   sh x1_stop.sh /path/to/upctool
# The stock firmware keeps nozzle and bed warm at idle, its microcode goes
# on heating when the Linux program is gone, and holding the cores freezes
# every PWM output as it is. So: stop the program, hold the cores, then
# stop the three heater-type PWM blocks (5, 25, 28: period 1000) and check.
# Only a reboot brings the stock firmware back.
# A shell over SSH (dropbear) has only /usr/bin:/bin: chroot, ip and
# killall are in the sbin folders (1X 2026-11-24).
export PATH=/usr/sbin:/sbin:/usr/bin:/bin:$PATH
UPCTOOL=${1:?usage: x1_stop.sh /path/to/upctool}
ELF=marvell_lspsdk_3dp_granite2-debug_stripped.elf
HEATERS="0xf9304500 0xf9305900 0xf9305c00"
[ -f /sys/kernel/board_name ] || { echo "x1_stop: not a 1X/2X board"; exit 1; }
[ "$(cat /sys/kernel/watchdog_reason 2>/dev/null)" = 1 ] && { echo "x1_stop: recovery boot is pending, not touching anything"; exit 1; }
# 2X on its NAND board (board name TOC; sindoh docs/2x.md): stock's
# /recovery/recovery.check.sh --post-process-integrity looks every 60 s
# for the motion program, UIManager and appBrowser. When one is gone it
# writes a stamp to the NAND root (a long file check at the next start)
# and, with / read-only, asks for a recovery boot from Sindoh's SD card.
# So on any board but the 1X's that watcher is frozen FIRST, and nothing
# is stopped unless it is. (The 1X's own watcher only prints a message.)
# The 7X and 5X (H_r1): every instance of recovery.check.sh (its file
# check also asks for a recovery boot) and recovery_watchdog.sh (a
# read-only root -> recovery boot) are frozen (docs/7x_port_plan.md).
if [ "$(cat /sys/kernel/board_name)" = H_r1 ]; then
    watchers() { ps w | grep '[r]ecovery.check.sh\|[r]ecovery_watchdog.sh' | awk '{print $1}'; }
else
    watchers() { ps w | grep '[r]ecovery.check.sh --post-process-integrity' | awk '{print $1}'; }
fi
if [ "$(cat /sys/kernel/board_name)" != 1X_r1 ]; then
    for p in $(watchers); do kill -STOP $p; done
    usleep 300000
    for p in $(watchers); do
        [ "$(awk '{print $3}' /proc/$p/stat 2>/dev/null)" = T ] || { echo "x1_stop: stock's watcher (pid $p) is not frozen, not touching anything"; exit 1; }
    done
    echo "x1_stop: stock's watcher frozen (pid $(echo $(watchers)))"
fi
pid=$(pidof $ELF)
if [ -n "$pid" ]; then
    kill -TERM $pid
    n=0
    while [ -n "$(pidof $ELF)" ] && [ $n -lt 20 ]; do sleep 1; n=$((n+1)); done
    [ -n "$(pidof $ELF)" ] && { echo "x1_stop: the stock program did not stop"; exit 1; }
fi
# (the stopped program stays as a zombie under UIManager, hence --force)
$UPCTOOL --passive --force stop || { echo "x1_stop: could not hold the UPC cores"; exit 1; }
rc=0
for a in $HEATERS; do
    v=$(devmem $a)
    devmem $a 32 $(( v & ~5 ))
    r=$(devmem $a)
    echo "x1_stop: PWM $a $v -> $r"
    [ $(( r & 5 )) -eq 0 ] || rc=1
done
[ $rc -eq 0 ] && echo "x1_stop: cores held, heater outputs off" || echo "x1_stop: A HEATER OUTPUT IS STILL ON - reboot or power off"
exit $rc
