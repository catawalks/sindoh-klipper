#!/bin/sh
# Watch the Wi-Fi link: log when it goes and comes back, and on our own
# kernel reload the driver when the module has hung.
#
#   dp200-wifi-watch.sh ROOT           run the watch (background)
#   dp200-wifi-watch.sh ROOT reload    reload the driver now (mainline only)
#
# Why (dev DP200, 2026-12-29): Wi-Fi had been gone for days, a scan found
# no network at all, nothing in the logs said since when, and a restart
# did not bring the module back; only cutting the power did.
#
# On every kernel: one log line per change of the link, with the kernel's
# last Wi-Fi messages when it goes, and one saved log set per outage
# (rc.dp200 save-logs), because the logs are in RAM.
#
# Recovery, only on the mainline kernel with mwifiex as modules (ROOT is /):
# the driver is reloaded when the link has been down for DOWN_S and two scans
# found no network of any name. An access point that is merely off leaves
# other networks in the scan, so nothing is reloaded then. Not while a print
# runs or is paused. The unload sends the firmware a shutdown and then resets
# the module on the USB (usb8782_rmmod=2); that works as long as the firmware
# still takes commands.
#
# NEVER reloaded, because the unload is then a bare USB reset, and a module
# that got one without the shutdown stopped enumerating (2026-11-11;
# sindoh-kernel docs/wifi_88w8782.md):
#   - after a command timeout (the kernel's "Timeout cmd id"): mwifiex sends
#     no more commands, the shutdown neither. This is remembered (DEAD
#     below) until the module shows that it works again, because the kernel
#     log is small and the line is soon gone from it;
#   - when mlan0 does not exist (the last load failed).
# Only cutting the printer's power brings such a module back, and no program
# can do that: switching off the ports of the USB hub, or the port above it,
# for 10 s leaves the module powered (measured 2026-12-30). So the log and
# the touch screen's WiFi page tell the user.
#
# On stock's 3.2 kernel the driver is never touched: a restarted
# wpa_supplicant leaves Marvell's driver unable to scan for a while.
ROOT=${1:?usage: dp200-wifi-watch.sh ROOT [reload]}
IF=mlan0
[ "$ROOT" = / ] && MAINLINE=1 || MAINLINE=${DP200_MAINLINE:-0}
# (paths and times can be set from the environment: tools/test_dp200_wifi_watch.sh)
SYS=${DP200_SYS:-/sys}
PROC=${DP200_PROC:-/proc}
RUN=${DP200_RUN:-/var/run}
LOG=${DP200_WIFI_LOG:-$ROOT/var/log/dp200-wifi.log}
KLOG=${DP200_WIFI_KLOG:-$ROOT/var/log/dp200-wifi-kernel.log}
CONF=$ROOT/etc/dp200/wpa_supplicant.conf
STATE=$ROOT/run/dp200/wifi_state        # for the touch screen: up, down, reloading, hung, no_module
DEAD=$RUN/dp200-wifi.dead               # there while the module takes no commands
SEEN=$RUN/dp200-wifi.seen               # the newest timeout line acted on
LOCK=$RUN/dp200-wifi-reload.lock
STEP=${DP200_WIFI_STEP:-15}             # seconds between two looks
DOWN_S=${DP200_WIFI_DOWN_S:-180}        # link down this long before anything is tried
BOOT_S=${DP200_WIFI_BOOT_S:-90}         # mlan0 may take this long after power-on
SET_S=21600                             # at most one saved log set in this time

now() { cut -d. -f1 $PROC/uptime; }     # the wall clock jumps when the time is set
log() { echo "$(date '+%Y-%m-%d %H:%M:%S') up $(now) s: $*" >> $LOG; }

save_set() {
    if [ $MAINLINE = 1 ]; then $ROOT/etc/dp200/rc.dp200 save-logs wifi
    else chroot $ROOT /etc/dp200/rc.dp200 save-logs wifi; fi >/dev/null 2>&1
}

have_if() { [ -e $SYS/class/net/$IF ]; }
saved_networks() { grep -q '^network=' $CONF 2>/dev/null; }

# the kernel's Wi-Fi lines ("usb 2-1.1: ...", mwifiex, Marvell's wlan on 3.2)
kernel_lines() { dmesg 2>/dev/null | grep -i 'mwifiex\|mlan\|usb [0-9]-[0-9.]*[:-]\|hub [0-9]-\|wlan'; }

# The newest line that says the module takes no commands, since the driver
# was last loaded (its time stamp makes every line different)
timeout_line() {
    dmesg 2>/dev/null | awk '/WLAN FW is active/ { l = "" }
        /Timeout cmd id|FW is in bad state|firmware in bad state/ { l = $0 } END { print l }'
}
# Does the module still answer? Reading the signal strength is a command of
# its own; asked only while associated.
answers() { iw dev $IF station dump 2>/dev/null | grep -q 'signal:'; }
# Look for a new timeout line and remember it in DEAD; true = dead
dead() {
    [ $MAINLINE = 1 ] || return 1
    l=$(timeout_line)
    if [ -n "$l" ] && [ "$l" != "$(cat $SEEN 2>/dev/null)" ]; then
        echo "$l" > $SEEN
        [ -f $DEAD ] || log "the module stopped answering (kernel: $l)"
        : > $DEAD
    fi
    [ -f $DEAD ]
}
alive() { [ -f $DEAD ] && { rm -f $DEAD; log "the module answers again ($1)"; }; return 0; }

associated() { wpa_cli -i $IF status 2>/dev/null | grep -q '^wpa_state=COMPLETED'; }
# (wpa_supplicant may go on calling a dead module connected)
link_up() {
    associated || return 1
    [ -f $DEAD ] || return 0
    answers || return 1
    alive "it is connected"
}

# networks the module sees, of any name (lines that start with a BSSID).
# wpa_supplicant's list from before is thrown away first.
scan_count() {
    wpa_cli -i $IF bss_flush 0 >/dev/null 2>&1
    wpa_cli -i $IF scan >/dev/null 2>&1
    sleep ${DP200_WIFI_SCAN_S:-12}
    wpa_cli -i $IF scan_results 2>/dev/null | grep -c '^[0-9a-f][0-9a-f]:'
}

# mlan0 is missing: which of the cases (they need the same cure)
no_module_case() {
    k=$(dmesg 2>/dev/null)
    if ! grep -qs 1286 $SYS/bus/usb/devices/*/idVendor; then
        if echo "$k" | grep -q 'unable to enumerate\|device descriptor read\|not accepting address'; then
            echo "the module is on the USB but does not enumerate"
        else
            echo "no module seen on the USB"
        fi
    elif echo "$k" | grep -q 'firmware download failed\|write_data_sync: failed'; then echo "the firmware download failed"
    elif echo "$k" | grep -q 'Timeout cmd id'; then echo "the firmware started but does not answer"
    elif echo "$k" | grep -q 'Failed to get firmware'; then echo "the module's firmware file is missing"
    else echo "the driver made no interface"
    fi
}

# A print runs or is paused. No answer while Klipper runs counts as yes.
printing() {
    st=$(curl -s -m 5 'http://127.0.0.1:7125/printer/objects/query?print_stats=state' 2>/dev/null |
        sed -n 's/.*"state": *"\([a-z]*\)".*/\1/p')
    case "$st" in
    printing|paused) return 0 ;;
    "") ps -ef 2>/dev/null | grep -q '[k]lippy\.py' ;;
    *) return 1 ;;
    esac
}

module_file() { find ${DP200_MODULES:-/lib/modules}/$(uname -r) -name "$1.ko" 2>/dev/null | head -n 1; }
can_reload() { [ $MAINLINE = 1 ] && [ -d $SYS/module/mwifiex_usb ] && [ -n "$(module_file mwifiex_usb)" ]; }

kill_pidfile() { [ -f $1 ] && kill $(cat $1) 2>/dev/null; rm -f $1; }
start_wpa() {    # as init.mainline does
    wpa_supplicant -B -D nl80211 -i $IF -c $CONF -P /run/wpa_supplicant.pid >/dev/null 2>&1 ||
        log "reload: wpa_supplicant did not start"
    PS=on
    case "$(cat $ROOT/etc/dp200/wifi_power_save 2>/dev/null)" in off) PS=off ;; esac
    iw dev $IF set power_save $PS 2>/dev/null
    wpa_cli -B -i $IF -a $ROOT/dp200/dp200-wifi-action.sh >/dev/null 2>&1 || log "reload: wpa_cli -a did not start"
}

# The driver out and in again, then the same start as init.mainline's
reload_now() {
    can_reload || { log "reload: not possible here (no mwifiex_usb module)"; return 1; }
    have_if || { log "reload: no $IF, the module's last load failed: a reset would lose it, not touched"; return 1; }
    dead && { log "reload: the module takes no commands: a reset would lose it, not touched"; return 1; }
    echo reloading > $STATE
    for p in $(pidof wpa_cli); do kill $p 2>/dev/null; done
    kill_pidfile $RUN/udhcpc.$IF.pid
    for p in $(pidof wpa_supplicant); do kill $p 2>/dev/null; done
    sleep 2
    # (wpa_supplicant's last commands may have been the ones that time out)
    dead && { log "reload: the module stopped answering just now, not touched"; start_wpa; return 1; }
    # in the background: an unload that hangs must not hang this script
    (busybox rmmod mwifiex_usb; echo $? > $RUN/dp200-wifi-rmmod.rc) &
    i=0
    while [ -d $SYS/module/mwifiex_usb ] && [ $i -lt ${DP200_WIFI_RMMOD_S:-90} ]; do sleep 1; i=$((i + 1)); done
    if [ -d $SYS/module/mwifiex_usb ]; then
        log "reload: the driver did not unload in $i s, given up"
        have_if && start_wpa
        return 1
    fi
    log "reload: driver unloaded after $i s (rc $(cat $RUN/dp200-wifi-rmmod.rc 2>/dev/null))"
    sleep 3
    for m in mwifiex mwifiex_usb; do
        [ -d $SYS/module/$m ] || busybox insmod "$(module_file $m)" || log "reload: insmod $m failed"
    done
    i=0
    while ! have_if && [ $i -lt ${DP200_WIFI_LOAD_S:-45} ]; do sleep 1; i=$((i + 1)); done
    have_if || { log "reload: no $IF after $i s"; return 1; }
    log "reload: $IF is back after $i s"
    start_wpa
    i=0
    while ! link_up && [ $i -lt ${DP200_WIFI_JOIN_S:-60} ]; do sleep 1; i=$((i + 1)); done
    link_up || { log "reload: no network joined after $i s"; return 1; }
    log "reload: network joined after $i s"
    return 0
}
put_state() {
    if ! have_if; then echo no_module; elif link_up; then echo up
    elif [ -f $DEAD ]; then echo hung; else echo down; fi > $STATE
}
# another reload running? (its lock names the process)
busy() { [ -d $LOCK ] && kill -0 "$(cat $LOCK/pid 2>/dev/null)" 2>/dev/null; }
reload() {
    busy && { log "reload: another one is running"; return 1; }
    rm -rf $LOCK; mkdir $LOCK 2>/dev/null || return 1
    echo $$ > $LOCK/pid
    reload_now; r=$?
    rm -rf $LOCK
    put_state
    return $r
}

mkdir -p $ROOT/run/dp200
if [ "$2" = reload ]; then
    log "reload asked for by hand"
    reload
    exit $?
fi

last=start
since=$(now)
tries=0
next_try=0
empty=0
told=0          # the "switch it off" line written in this outage
last_set=
nomod_set=0
while :; do
    busy && { sleep $STEP; continue; }      # a reload by hand
    t=$(now)
    dead
    if ! have_if; then
        s=no_module
        [ "$t" -lt "$BOOT_S" ] && s=start
    elif link_up; then
        s=up
    else
        s=down
    fi
    if [ "$s" != "$last" ]; then
        case "$s" in
        up)     [ "$last" = down ] && log "link up again after $((t - since)) s" || log "link up"
                tries=0; next_try=0; empty=0; told=0 ;;
        down)   log "link down" ;;
        no_module)
                log "no $IF ($(no_module_case)). Turn the printer off, wait 10 s, turn it on" ;;
        esac
        if [ "$s" = down ] || [ "$s" = no_module ]; then
            { echo "==== $(date) $s"; kernel_lines | tail -n 40; } >> $KLOG
        fi
        since=$t
        last=$s
    fi
    [ "$s" = start ] || put_state
    out=$((t - since))
    # A saved set (on the flash) for an outage that lasts, at most one in
    # SET_S; a module that is gone gets its own, once.
    if [ $out -ge $DOWN_S ] && saved_networks; then
        if [ "$s" = no_module ] && [ $nomod_set = 0 ]; then
            nomod_set=1; last_set=$t; save_set
        elif [ "$s" = down ] && { [ -z "$last_set" ] || [ $((t - last_set)) -ge $SET_S ]; }; then
            last_set=$t; save_set
        fi
    fi
    if [ "$s" = down ] && [ $out -ge $DOWN_S ] && [ $t -ge $next_try ] && saved_networks && can_reload && ! printing; then
        if dead && [ $told = 0 ]; then
            told=1
            log "the driver is not reloaded, it could not shut the module down. Turn the printer off, wait 10 s, turn it on"
        fi
        c=$(scan_count)
        dead
        if [ "$c" -gt 0 ]; then
            alive "$c networks in a scan"
            [ $empty -gt 0 ] && log "scan found $c networks: the module works"
            empty=0; told=0
            next_try=$((t + DOWN_S))            # an access point that is off: look again later
        elif [ -f $DEAD ]; then
            empty=0
            next_try=$(($(now) + 600))
        else
            empty=$((empty + 1))
            log "scan $empty found no network at all"
            if [ $empty -ge 2 ] && ! link_up; then
                tries=$((tries + 1))
                log "no network of any name in $empty scans; reloading the driver (try $tries)"
                reload
                empty=0
                # 10 min, 30 min, then every 6 h
                case $tries in 1) w=600 ;; 2) w=1800 ;; *) w=21600 ;; esac
                next_try=$(($(now) + w))
            fi
        fi
    fi
    # both files stay small (RAM)
    for f in $LOG $KLOG; do
        [ -f $f ] && [ "$(wc -c < $f)" -gt 200000 ] && { tail -n 500 $f > $f.tmp; mv $f.tmp $f; }
    done
    sleep $STEP
done
