#!/bin/bash
# PC test of install/printer/dp200-wifi-watch.sh: stand-ins for the printer's
# programs and a clock that only moves when the script sleeps, so hours pass
# in seconds. Every scenario has a world of its own and they all run at
# once. Linux or WSL:  bash tools/test_dp200_wifi_watch.sh [SHELL]
# (SHELL: the shell that runs the script, default dash)
cd "$(dirname "$0")/.." || exit 1
SCRIPT=$PWD/install/printer/dp200-wifi-watch.sh
RUNSH=${1:-dash}
TOP=$(mktemp -d); trap 'rm -rf $TOP' EXIT
stub() { printf '#!/bin/bash\n. %s/env\n%s\n' "$T" "$2" > $T/bin/$1; chmod +x $T/bin/$1; }

# The world: $W/link (up|down), $W/aps (networks in a scan), $W/hung (the
# module answers nothing), $W/print (Klipper's print state), $W/dmesg.
# sleep moves the clock and applies $W/events lines "SECOND COMMAND".
stubs() {
stub sleep '
t=$(cat $W/t); n=${1%.*}; e=$((t + n));
while read -r at cmd; do [ -n "$at" ] && [ $at -gt $t ] && [ $at -le $e ] && { echo $at > $W/t; echo "$at.0 0" > $PROC/uptime; eval "$cmd"; }; done < $W/events
echo $e > $W/t; echo "$e.0 0" > $PROC/uptime
[ $e -ge $(cat $W/end) ] && kill -9 $(cat $W/pid)
exit 0'
stub wpa_cli '
[ -e $W/wpa_dead ] && exit 1
[ -e $SYS/class/net/mlan0 ] || exit 1
case "$*" in
*" status") [ "$(cat $W/link)" = up ] && echo wpa_state=COMPLETED || echo wpa_state=SCANNING ;;
*scan_results) echo "bssid / frequency / signal level / flags / ssid"; [ -e $W/hung ] || for i in $(seq 1 $(cat $W/aps)); do echo "aa:bb:cc:00:00:0$i	2412	-50	[WPA2-PSK-CCMP][ESS]	net$i"; done ;;
*" -a "*) echo "wpa_cli -a" >> $W/calls ;;
*) echo OK; case "$*" in *" scan") [ -e $W/scan_times_out ] && echo "usb 2-1.1: mwifiex_cmd_timeout_func: Timeout cmd id = 0x6, act = 0x0" >> $W/dmesg ;; esac ;;
esac'
stub wpa_supplicant 'echo wpa_supplicant >> $W/calls; [ -e $W/join_times_out ] && echo "[$(cat $W/t).5] usb 2-1.1: Timeout cmd id = 0x12" >> $W/dmesg; rm -f $W/wpa_dead; [ -e $W/hung ] || [ -e $W/ap_off ] || echo up > $W/link; exit 0'
stub busybox '
echo "$*" | sed "s#/[^ ]*/##" >> $W/calls
case "$1 $2" in
"rmmod mwifiex_usb") [ -e $W/rmmod_stuck ] && exit 1; rm -rf $SYS/module/mwifiex_usb $SYS/class/net/mlan0; [ -e $W/reload_cures ] && rm -f $W/hung ;;
insmod*mwifiex_usb.ko) mkdir -p $SYS/module/mwifiex_usb; [ -e $W/reload_fails ] || mkdir -p $SYS/class/net/mlan0; echo "[$(cat $W/t).0] usb 2-1.1: WLAN FW is active" >> $W/dmesg ;;
esac'
stub dmesg 'cat $W/dmesg'
stub curl '[ -e $W/moonraker_silent ] && exit 7; echo "{\"result\":{\"status\":{\"print_stats\":{\"state\": \"$(cat $W/print)\"}}}}"'
stub pidof 'exit 1'
stub iw 'case "$*" in *"station dump") [ -e $W/hung ] && exit 1; echo "	signal:  	-40 dBm" ;; esac; exit 0'
stub ps '[ -e $W/klippy ] && echo "klipper 1 python klippy.py x"; exit 0'
stub chroot 'shift; echo "chroot $*" >> $W/calls'
}

# a fresh world; the scenario then adds its settings and events
new() {
    W=$T/w; mkdir -p $T/bin $W $T/root/etc/dp200 $T/root/var/log $T/root/run $T/sys/class/net/mlan0 $T/sys/module/mwifiex $T/sys/module/mwifiex_usb \
        $T/proc $T/run $T/mods/$(uname -r)/kernel
    touch $T/mods/$(uname -r)/kernel/mwifiex.ko $T/mods/$(uname -r)/kernel/mwifiex_usb.ko
    echo 900 > $W/t; echo "900.0 0" > $T/proc/uptime; echo up > $W/link; echo 4 > $W/aps; echo standby > $W/print
    echo "usb 2-1.1: WLAN FW is active" > $W/dmesg; : > $W/calls; : > $W/events; echo 3000 > $W/end
    printf 'ctrl_interface=x\nnetwork={\n}\n' > $T/root/etc/dp200/wpa_supplicant.conf
    printf '#!/bin/bash\necho "$*" >> %s/calls\n' "$W" > $T/root/etc/dp200/rc.dp200; chmod +x $T/root/etc/dp200/rc.dp200
    printf 'W=%s\nSYS=%s\nPROC=%s\n' "$W" "$T/sys" "$T/proc" > $T/env
    stubs
}
run() { # MAINLINE [reload]
    { ( echo $BASHPID > $W/pid
      export PATH=$T/bin:$PATH DP200_MAINLINE=$1 DP200_SYS=$T/sys DP200_PROC=$T/proc DP200_RUN=$T/run DP200_MODULES=$T/mods DP200_WIFI_STEP=${STEP:-60} \
             DP200_WIFI_RMMOD_S=10 DP200_WIFI_LOAD_S=5 DP200_WIFI_JOIN_S=8
      exec $RUNSH $SCRIPT $T/root $2 ) > $W/out 2>&1; } 2>/dev/null
    LOG=$T/root/var/log/dp200-wifi.log; touch $LOG
}
ok() { if eval "$2"; then echo "ok    $1"; else echo "FAIL  $1"; FAIL=1; sed 's/^/      /' $LOG $W/calls | head -40; fi; }
calls() { grep -c -- "$1" $W/calls; }
logs() { grep -c -- "$1" $LOG; }

s1() {
new; run 1
ok "link up all the time: one log line, nothing else" '[ $(wc -l < $LOG) = 1 ] && [ ! -s $W/calls ]'
}
s2() {
new; STEP=15; echo 1500 > $W/end; echo '1000 echo down > $W/link
1060 echo up > $W/link' > $W/events; run 1
ok "a 60 s drop: logged down and up, no saved set, no reload" '[ $(logs "link down") = 1 ] && [ $(logs "up again after") = 1 ] && [ ! -s $W/calls ]'
}
s3() {
new; echo '1000 echo down > $W/link; touch $W/ap_off' > $W/events; run 1
ok "access point off for hours, neighbors visible: one saved set, no reload" '[ $(calls "save-logs wifi") = 1 ] && [ $(calls rmmod) = 0 ]'
}
s4() {
new; touch $W/reload_cures; echo '1000 echo down > $W/link; touch $W/hung' > $W/events; run 1
ok "hung, no network in two scans: one reload brings it back" '[ $(calls "rmmod mwifiex_usb") = 1 ] && [ $(calls "insmod.*mwifiex_usb.ko") = 1 ] && [ $(logs "network joined after") = 1 ] && [ $(calls "wpa_cli -a") = 1 ] && [ $(cat $T/root/run/dp200/wifi_state) = up ]'
}
s5() {
new; touch $W/reload_cures; echo '1000 echo down > $W/link; touch $W/hung; echo "usb 2-1.1: mwifiex_cmd_timeout_func: Timeout cmd id = 0x16, act = 0x0" >> $W/dmesg' > $W/events; run 1
ok "hung with a command timeout: NOT reloaded, says to switch off" '[ $(calls mmod) = 0 ] && [ $(logs "Turn the printer off") = 1 ] && [ $(cat $T/root/run/dp200/wifi_state) = hung ] && [ $(calls "save-logs wifi") = 1 ]'
ok "the kernel lines of the loss are kept" 'grep -q "Timeout cmd id" $T/root/var/log/dp200-wifi-kernel.log'
}
s6() {
new; echo 30000 > $W/end; STEP=600; echo '1000 echo down > $W/link; touch $W/hung' > $W/events; run 1
ok "a reload that does not help is not repeated without end (8 hours)" 'n=$(calls "rmmod mwifiex_usb"); [ $n -ge 3 ] && [ $n -le 5 ]'
}
s7() {
new; touch $W/reload_fails; echo '1000 echo down > $W/link; touch $W/hung' > $W/events; run 1
ok "mlan0 does not come back: never reset again, says to switch off" '[ $(calls "rmmod mwifiex_usb") = 1 ] && [ $(logs "Turn the printer off") = 1 ] && [ $(cat $T/root/run/dp200/wifi_state) = no_module ] && [ $(calls "save-logs wifi") = 2 ]'
}
s8() {
new; rmdir $T/sys/class/net/mlan0; echo '2000 mkdir -p $SYS/class/net/mlan0' > $W/events; run 1
ok "no module from the start: logged once after the start time, no reload" '[ $(logs "no mlan0") = 1 ] && [ $(calls mmod) = 0 ] && [ $(logs "link up") = 1 ]'
}
s9() {
new; echo 4000 > $W/end; echo printing > $W/print; touch $W/reload_cures; echo '1000 echo down > $W/link; touch $W/hung
2500 echo standby > $W/print' > $W/events; run 1
ok "hung during a print: reloaded only after it" '[ $(calls "rmmod mwifiex_usb") = 1 ] && [ $(sed -n "s/.*up \([0-9]*\) s: .*reloading.*/\1/p" $LOG) -gt 2500 ]'
}
s10() {
new; printf 'ctrl_interface=x\n' > $T/root/etc/dp200/wpa_supplicant.conf; echo down > $W/link; touch $W/hung; run 1
ok "no saved network (Ethernet only): never reloaded, no saved set" '[ ! -s $W/calls ]'
}
s11() {
new; touch $W/rmmod_stuck; echo '1000 echo down > $W/link; touch $W/hung' > $W/events; echo 3000 > $W/end; run 1
ok "a driver that does not unload: given up, said so, wpa_supplicant started again" '[ $(logs "did not unload") -ge 1 ] && [ $(calls insmod) = 0 ] && [ $(calls "^wpa_supplicant") -ge 1 ]'
}
s12() {
new; touch $W/wpa_dead $W/reload_cures; run 1
ok "wpa_supplicant gone: the reload starts it again" '[ $(calls wpa_supplicant) = 1 ] && [ $(logs "network joined after") = 1 ]'
}
s13() {
new; echo '1000 echo down > $W/link; touch $W/hung' > $W/events; run 0
ok "stock kernel: logs and one saved set (through chroot), never a reload" '[ $(calls rmmod) = 0 ] && [ $(calls "chroot /etc/dp200/rc.dp200 save-logs wifi") = 1 ] && [ $(logs "link down") = 1 ]'
}

s14() {
new; touch $W/scan_times_out $W/reload_cures; echo '1000 echo down > $W/link; touch $W/hung' > $W/events; run 1
ok "the scan itself times out: NOT reloaded" '[ $(calls mmod) = 0 ] && [ $(logs "stopped answering") = 1 ] && [ $(cat $T/root/run/dp200/wifi_state) = hung ]'
}
s15() {
new; echo '1000 echo down > $W/link; touch $W/hung; echo "usb 2-1.1: Timeout cmd id = 0x16" >> $W/dmesg
2000 rm -f $W/hung; echo up > $W/link' > $W/events; run 1
ok "a late answer after a timeout: link up is seen, no reload" '[ $(calls mmod) = 0 ] && [ $(logs "up again after") = 1 ] && [ $(cat $T/root/run/dp200/wifi_state) = up ]'
}
s16() {
new; rmdir $T/sys/class/net/mlan0; echo "usb 2-1.1: device descriptor read/64, error -110" >> $W/dmesg; echo 1000 > $W/end; run 1
ok "no mlan0, does not enumerate: the log names the case" '[ $(logs "does not enumerate") = 1 ]'
}

HUNG='echo down > $W/link; touch $W/hung; echo "[$(cat $W/t).0] usb 2-1.1: mwifiex_cmd_timeout_func: Timeout cmd id = 0x16, act = 0x0" >> $W/dmesg'
s17() {
new; echo 60000 > $W/end; STEP=900; touch $W/reload_cures; echo "1000 $HUNG" > $W/events; run 1
ok "hung with a timeout, 16 hours on: still never reloaded, said once" '[ $(calls mmod) = 0 ] && [ $(logs "Turn the printer off") = 1 ] && [ $(calls "save-logs wifi") -le 3 ]'
}
s18() {
new; touch $W/reload_cures; echo printing > $W/print; echo "1000 $HUNG
1500 echo other lines > \$W/dmesg
2000 echo standby > \$W/print" > $W/events; run 1
ok "the timeout line is gone from the kernel log after a print: not reloaded" '[ $(calls mmod) = 0 ] && [ $(cat $T/root/run/dp200/wifi_state) = hung ]'
}
s19() {
new; touch $W/join_times_out; echo '1000 echo down > $W/link; touch $W/hung' > $W/events; run 1
ok "a timeout right after a reload: no second one" '[ $(calls "rmmod mwifiex_usb") = 1 ]'
}
s20() {
new; echo "[90.0] usb 2-1.1: Timeout cmd id = 0x16" >> $W/dmesg; run 1 reload
ok "reload by hand after a timeout: refused" '[ $(calls mmod) = 0 ] && [ $(logs "not touched") = 1 ]'
}
s21() {
new; touch $W/ap_off; echo down > $W/link; run 1 reload
ok "reload by hand, no network joins: the state is not left at reloading" '[ $(calls "rmmod mwifiex_usb") = 1 ] && [ $(cat $T/root/run/dp200/wifi_state) = down ] && [ ! -e $T/run/dp200-wifi-reload.lock ]'
}
s22() {
new; echo '1000 echo down > $W/link; touch $W/ap_off; echo "[1000.0] usb 2-1.1: Timeout cmd id = 0x16" >> $W/dmesg' > $W/events; run 1
ok "one timeout, then it works but the network is gone: not called hung" '[ $(calls mmod) = 0 ] && [ $(logs "answers again") = 1 ] && [ $(cat $T/root/run/dp200/wifi_state) = down ]'
}
s23() {
new; echo 6000 > $W/end; for i in $(seq 3 14); do echo "$((i * 400)) echo down > \$W/link"; echo "$((i * 400 + 240)) echo up > \$W/link"; done > $W/events; run 1
ok "a link that comes and goes for hours: one saved set" '[ $(calls "save-logs wifi") = 1 ]'
}
s24() {
new; touch $W/moonraker_silent $W/klippy $W/reload_cures; echo '1000 echo down > $W/link; touch $W/hung' > $W/events; run 1
ok "Moonraker does not answer while Klipper runs: not reloaded" '[ $(calls mmod) = 0 ]'
}
s25() {
new; echo '1000 touch $W/hung; echo "[1000.0] usb 2-1.1: Timeout cmd id = 0x16" >> $W/dmesg' > $W/events; run 1
ok "dead, but wpa_supplicant still calls it connected: seen as hung" '[ $(cat $T/root/run/dp200/wifi_state) = hung ] && [ $(logs "link down") = 1 ]'
}
s26() {
new; rmdir $T/sys/class/net/mlan0; printf 'ctrl_interface=x\n' > $T/root/etc/dp200/wpa_supplicant.conf; run 1
ok "no module and no saved network (Ethernet): no saved set" '[ ! -s $W/calls ]'
}

N=26
for i in $(seq 1 $N); do
    while [ $(jobs -rp | wc -l) -ge ${JOBS:-10} ]; do wait -n; done
    ( T=$TOP/$i; mkdir -p $T; FAIL=0; s$i > $T/result 2>&1; echo $FAIL > $T/rc ) &
done
wait
FAIL=0
for i in $(seq 1 $N); do [ "$(cat $TOP/$i/rc)" = 0 ] || FAIL=1; cat $TOP/$i/result; done
[ $FAIL = 0 ] && echo "ALL OK" || echo "FAILED"
exit $FAIL
