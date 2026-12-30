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
#     no more commands, the shutdown neither;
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
STEP=${DP200_WIFI_STEP:-15}             # seconds between two looks
DOWN_S=${DP200_WIFI_DOWN_S:-180}        # link down this long before anything is tried
BOOT_S=${DP200_WIFI_BOOT_S:-90}         # mlan0 may take this long after power-on

now() { cut -d. -f1 $PROC/uptime; }     # the wall clock jumps when the time is set
log() { echo "$(date '+%Y-%m-%d %H:%M:%S') up $(now) s: $*" >> $LOG; }

save_set() {
    if [ $MAINLINE = 1 ]; then $ROOT/etc/dp200/rc.dp200 save-logs wifi
    else chroot $ROOT /etc/dp200/rc.dp200 save-logs wifi; fi >/dev/null 2>&1
}

have_if() { [ -e $SYS/class/net/$IF ]; }
link_up() { wpa_cli -i $IF status 2>/dev/null | grep -q '^wpa_state=COMPLETED'; }
saved_networks() { grep -q '^network=' $CONF 2>/dev/null; }

# the kernel's Wi-Fi lines ("usb 2-1.1: ...", mwifiex, Marvell's wlan on 3.2)
kernel_lines() { dmesg 2>/dev/null | grep -i 'mwifiex\|mlan\|usb [0-9]-[0-9.]*[:-]\|hub [0-9]-\|wlan'; }
timeouts() { dmesg 2>/dev/null | grep -c 'Timeout cmd id\|FW is in bad state'; }
hung() {     # HOW: say it once, then look again in 6 h (a late answer brings the link back by itself)
    log "$1: the driver is not reloaded, it could not shut the module down. Turn the printer off, wait 10 s, turn it on"
    echo hung > $STATE
    seen_timeouts=$(timeouts)
    next_try=$(($(now) + 21600))
    empty=0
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

# networks the module sees, of any name (lines that start with a BSSID)
scan_count() {
    wpa_cli -i $IF scan >/dev/null 2>&1
    sleep ${DP200_WIFI_SCAN_S:-12}
    wpa_cli -i $IF scan_results 2>/dev/null | grep -c '^[0-9a-f][0-9a-f]:'
}

printing() {
    case "$(curl -s -m 5 'http://127.0.0.1:7125/printer/objects/query?print_stats=state' 2>/dev/null |
        sed -n 's/.*"state": *"\([a-z]*\)".*/\1/p')" in
    printing|paused) return 0 ;;
    esac
    return 1
}

can_reload() { [ $MAINLINE = 1 ] && [ -d $SYS/module/mwifiex_usb ] && [ -n "$(module_file mwifiex_usb)" ]; }
module_file() { find ${DP200_MODULES:-/lib/modules}/$(uname -r) -name "$1.ko" 2>/dev/null | head -n 1; }

kill_pidfile() { [ -f $1 ] && kill $(cat $1) 2>/dev/null; rm -f $1; }

# The driver out and in again, then the same start as init.mainline's
reload() {
    can_reload || { log "reload: not possible here (no mwifiex_usb module)"; return 1; }
    have_if || { log "reload: no $IF, the module's last load failed: a reset would lose it, not touched"; return 1; }
    echo reloading > $STATE
    for p in $(pidof wpa_cli); do kill $p 2>/dev/null; done
    kill_pidfile $RUN/udhcpc.$IF.pid
    for p in $(pidof wpa_supplicant); do kill $p 2>/dev/null; done
    sleep 2
    # in the background: unloading a hung module waits for command timeouts
    (busybox rmmod mwifiex_usb; echo $? > $RUN/dp200-wifi-rmmod.rc) &
    i=0
    while [ -d $SYS/module/mwifiex_usb ] && [ $i -lt ${DP200_WIFI_RMMOD_S:-90} ]; do sleep 1; i=$((i + 1)); done
    if [ -d $SYS/module/mwifiex_usb ]; then
        log "reload: the driver did not unload in $i s, given up"
        return 1
    fi
    log "reload: driver unloaded after $i s (rc $(cat $RUN/dp200-wifi-rmmod.rc 2>/dev/null))"
    sleep 3
    for m in mwifiex mwifiex_usb; do
        [ -d $SYS/module/$m ] || busybox insmod "$(module_file $m)" || log "reload: insmod $m failed"
    done
    i=0
    while ! have_if && [ $i -lt ${DP200_WIFI_LOAD_S:-45} ]; do sleep 1; i=$((i + 1)); done
    if ! have_if; then
        log "reload: no $IF after $i s"
        return 1
    fi
    log "reload: $IF is back after $i s"
    wpa_supplicant -B -D nl80211 -i $IF -c $CONF -P /run/wpa_supplicant.pid >/dev/null 2>&1 ||
        log "reload: wpa_supplicant did not start"
    PS=on
    case "$(cat $ROOT/etc/dp200/wifi_power_save 2>/dev/null)" in off) PS=off ;; esac
    iw dev $IF set power_save $PS 2>/dev/null
    wpa_cli -B -i $IF -a $ROOT/dp200/dp200-wifi-action.sh >/dev/null 2>&1 || log "reload: wpa_cli -a did not start"
    i=0
    while ! link_up && [ $i -lt ${DP200_WIFI_JOIN_S:-60} ]; do sleep 1; i=$((i + 1)); done
    link_up || { log "reload: no network joined after $i s"; return 1; }
    log "reload: network joined after $i s"
    return 0
}

if [ "$2" = reload ]; then
    log "reload asked for by hand"
    reload
    exit $?
fi

mkdir -p $ROOT/run/dp200
last=start
since=$(now)
tries=0
next_try=0
empty=0
seen_timeouts=0
set_saved=0
while :; do
    t=$(now)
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
                tries=0; next_try=0; empty=0; set_saved=0; seen_timeouts=$(timeouts) ;;
        down)   log "link down" ;;
        no_module)
                set_saved=0
                log "no $IF ($(no_module_case)). Turn the printer off, wait 10 s, turn it on" ;;
        esac
        if [ "$s" = down ] || [ "$s" = no_module ]; then
            { echo "==== $(date) $s"; kernel_lines | tail -n 40; } >> $KLOG
        fi
        since=$t
        last=$s
        [ "$s" = start ] || echo $s > $STATE
    fi
    out=$((t - since))
    # one saved set per outage (short drops are not worth a flash write)
    if [ $set_saved = 0 ] && [ $out -ge $DOWN_S ]; then
        case "$s" in
        down) saved_networks && { save_set; set_saved=1; } ;;
        no_module) save_set; set_saved=1 ;;
        esac
    fi
    if [ "$s" = down ] && [ $out -ge $DOWN_S ] && [ $t -ge $next_try ] && saved_networks && can_reload && ! printing; then
        why=
        if [ "$(timeouts)" -gt "$seen_timeouts" ]; then
            hung "the module stopped answering (kernel: command timeout)"
        else
            c=$(scan_count)
            if [ "$c" = 0 ]; then
                empty=$((empty + 1))
                log "scan $empty found no network at all"
                [ $empty -ge 2 ] && why="no network of any name in $empty scans"
            else
                [ $empty -gt 0 ] && log "scan found $c networks: the module works"
                empty=0
                next_try=$((t + DOWN_S))        # look again later
            fi
        fi
        # (a scan can be the command that times out)
        if [ -n "$why" ] && [ "$(timeouts)" -gt "$seen_timeouts" ]; then
            hung "$why, and then a command timeout"
            why=
        fi
        if [ -n "$why" ] && ! link_up; then
            tries=$((tries + 1))
            log "$why; reloading the driver (try $tries)"
            reload
            seen_timeouts=$(timeouts)
            empty=0
            # 10 min, 30 min, then every 6 h
            case $tries in 1) w=600 ;; 2) w=1800 ;; *) w=21600 ;; esac
            next_try=$(($(now) + w))
            have_if && echo $last > $STATE
        fi
    fi
    # both files stay small (RAM)
    for f in $LOG $KLOG; do
        [ -f $f ] && [ "$(wc -c < $f)" -gt 200000 ] && { tail -n 500 $f > $f.tmp; mv $f.tmp $f; }
    done
    sleep $STEP
done
