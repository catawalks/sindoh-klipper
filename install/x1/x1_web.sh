#!/bin/sh
# 3DWOX 1X bring-up: Moonraker and the Mainsail web page next to the
# Klipper that install/x1/x1_stage4.sh started (same Debian root on the SD
# card). Run on the printer's own Linux as root:
#   sh /tmp/sd/stage/x1_web.sh start|status|stop|screen   (screen: restart the touch app)
# The page is on port 80 (owner 11-22): Sindoh's own web server
# (lighttpd, started once at boot by /test/run.sh) is stopped first; only
# a reboot brings it back. Its camera server is replaced too (webcam_start).
# Moonraker is on 7125.
# It also puts our touch screen app (install/display/dp200_screen.py,
# copied to the card's /usr/local/bin) on the panel. Sindoh's screen
# program is not killed, only frozen (SIGSTOP), so nothing restarts it
# and it keeps its state; "stop" lets it run again. Restarting it by
# hand left it stuck at "Booting" on 2026-11-20: never do that.
# Nothing is written to the eMMC; logs go to the card and /tmp.
# It also starts the power helper (powerd, below) for the touch screen's
# SHUT DOWN and REBOOT, and writes what SYSTEM -> INFO shows about the
# stock side. By hand: sh /tmp/sd/stage/x1_web.sh power reboot|poweroff [dry]
# The same helper serves Mainsail's power menu (power_shims, below).
# A shell over SSH (dropbear) has only /usr/bin:/bin: chroot, ip and
# killall are in the sbin folders (1X 2026-11-24).
export PATH=/usr/sbin:/sbin:/usr/bin:/bin:$PATH
# the Debian root: the installed copy when there is one, else the SD card
ROOT=$X1_ROOT
[ -n "$ROOT" ] || { ROOT=/tmp/sd; [ -x /userdata/klipper/root/usr/bin/python3 ] && ROOT=/userdata/klipper/root; }
ST=$ROOT/stage
RUN=$ROOT/run/dp200                # the screen app's /run/dp200 (in the Debian root)
BASE=${X1_BASE:-/userdata/klipper}  # our folder on the printer: boot.sh and its flags
K=/home/klipper
PORT=80
# The 2X on its NAND board (board name TOC; sindoh docs/2x.md): the power
# button's line is GPIO 130 (1X: 116), there is no /userdata, and stock's
# power-off also stops its watcher and sets the NAND write-protect line.
BOARD=$(cat /sys/kernel/board_name 2>/dev/null)
CONF=/tmp/x1_nginx.conf            # inside the Debian root
inroot() { chroot $ROOT /usr/bin/env -i PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin HOME=/root "$@"; }
pids() { ps | grep "$1" | grep -v grep | awk '{print $1}'; }
screen_start() {
    [ -f $ROOT/usr/local/bin/dp200_screen.py ] || { echo "no screen app on the card"; return; }
    [ -n "$(pids dp200_screen.py)" ] && return
    for p in $(pids /app/appBrowser); do kill -STOP $p; done
    mkdir -p $ROOT/dev/input $ROOT/etc/dp200
    [ -e $ROOT/dev/fb0 ] || cp -a /dev/fb0 $ROOT/dev/
    [ -e $ROOT/dev/input/event0 ] || cp -a /dev/input/event0 $ROOT/dev/input/
    inroot /bin/sh -c "while :; do /usr/bin/python3 /usr/local/bin/dp200_screen.py; sleep 3; done"         >> $ROOT/tmp/x1_screen.log 2>&1 &
    echo $! > /tmp/x1_screen.pid
}
# Camera: Sindoh's mjpg_streamer (YUYV, 5 fps, re-encoded on the CPU, and
# it only delivers frames while Sindoh's engine runs) is stopped and
# ustreamer passes the camera's own MJPEG through: 1280x720, up to 30 fps,
# about 0 % CPU. Same camera and same time32 shim as the DP200
# (install/camera/v4l2_time32_shim.c, built on the card). The flag file
# keeps Sindoh's /test/restart.sh from starting its server again.
webcam_start() {
    [ -x $ROOT/usr/bin/ustreamer ] && [ -f $ROOT/usr/local/lib/v4l2_time32_shim.so ] || { echo "no ustreamer or shim on the card: camera left as it is"; return; }
    [ -n "$(pidof ustreamer)" ] && return
    touch /tmp/mjpg_flag.txt
    for p in $(pidof mjpg_streamer); do kill -2 $p; done
    sleep 2
    [ -e $ROOT/dev/video0 ] || cp -a /dev/video0 $ROOT/dev/
    inroot chgrp video /dev/video0; chmod 660 $ROOT/dev/video0
    inroot su -s /bin/sh klipper -c "LD_PRELOAD=/usr/local/lib/v4l2_time32_shim.so exec /usr/bin/ustreamer         --device=/dev/video0 --format=MJPEG --encoder=HW --resolution=1280x720 --desired-fps=30         --device-timeout=5 --persistent --host=127.0.0.1 --port=8080" > /dev/null 2>&1 &
}
# Time zone: the one set on the stock screen. Stock links /etc/localtime
# to its zone file at every boot (from its database); the Debian root gets
# a copy of that file, so the touch screen's clock and the logs show the
# same local time as stock did. No zone names involved.
# Time zone: ours (the touch screen's SYSTEM -> TIME ZONE writes
# etc/dp200/timezone) if set, else stock's (the 1X's stock setting is a
# fixed offset such as "EST", without daylight saving)
time_zone() {
    z=$(cat $ROOT/etc/dp200/timezone 2>/dev/null)
    if [ -n "$z" ] && [ -f $ROOT/usr/share/zoneinfo/$z ]; then
        rm -f $ROOT/etc/localtime; ln -s /usr/share/zoneinfo/$z $ROOT/etc/localtime
        return
    fi
    [ -e /etc/localtime ] || return
    rm -f $ROOT/etc/localtime
    cp -L /etc/localtime $ROOT/etc/localtime
}
# SYSTEM -> INFO: the stock side's part. /snapshot_version.sh is read as
# text, NEVER run (it writes the boot loader's settings). The database is
# only read.
stock_info() {
    mkdir -p $RUN
    fw=$(sed -n "s/.*echo '\([A-Z0-9]*_[0-9]*_[0-9]*\)'.*/\1/p" /snapshot_version.sh 2>/dev/null | head -n 1)
    tli=$(sqlite3 /app/nvram/karas.db 'select MachineTLI from INST_MACHINE' 2>/dev/null | head -n 1)
    sn=$(sqlite3 /app/nvram/karas.db 'select MachineSerialNo from INST_MACHINE' 2>/dev/null | head -n 1)
    { echo "kernel=$(uname -r)"; echo "firmware=$fw"; echo "model=$tli"; echo "serial=$sn"; } > $RUN/stock_info
    # for the POWER page: after a cold start a reboot comes back to Klipper
    rm -f $RUN/boot_cold; [ -e /tmp/x1_cold ] && : > $RUN/boot_cold
}
# SHUT DOWN / REBOOT (touch screen, SYSTEM -> POWER). The screen app turns
# heaters and motors off through Klipper, draws its progress frames and
# writes "poweroff" or "reboot" to $RUN/power. powerd (this script, run
# from a copy in /tmp because the card gets unmounted) then stops our
# programs, holds the cores, checks the heater outputs (x1_stop.sh),
# unmounts the card and
#   reboot:   runs "reboot", as Sindoh's own tools do. The printer starts
#             Sindoh's firmware; Klipper has to be started again.
#   poweroff: the power board cuts the power only after a hold of the
#             front button: it then pulls GPIO 116 low for 3 s and waits
#             for GPIO 158 at 1 as the answer (measured 2026-11-27: 158
#             with no hold before it does nothing; an answer 1.5 s, 5 s
#             and about 10 s after the pulse began each switched it off).
#             After a hold ($RUN/power.key, or "key" as third word):
#             sync, remount read-only, 1 s, GPIO 158 to 1, as Sindoh's
#             /app/powerkeyd does. From the POWER menu or Mainsail: the
#             same shutdown, then the frame "hold the power button" and
#             a wait for that hold. Linux is not halted, so the usual
#             3 s hold is enough (halted, as on 11-27, the power stays
#             on until the button is held longer: owner, the hardware
#             then cuts it by itself).
#   stock:    a reboot with $BASE/BOOT_STOCK_ONCE set: x1_hook.sh then
#             leaves that one start to Sindoh's firmware (SSH still
#             starts); the start after it is ours again.
# "dry" as third word stops before that last step (the stack stays down).
POWER_GPIO=/sys/class/gpio/gpio158/value
power_do() {
    what=$1; dry=$2
    cd /
    say() { echo "x1_power: $*"; echo "x1_power: $*" > /dev/console 2>/dev/null; }
    frame() { [ -f /tmp/x1_shut/$1.fb ] && cat /tmp/x1_shut/$1.fb > /dev/fb0 2>/dev/null; }
    key=; [ "$dry" = key ] && { key=1; dry=; }
    stock=; [ "$what" = stock ] && { stock=1; what=reboot; }
    [ -f $RUN/power.key ] && key=1
    say "$what requested${dry:+ (dry run)}${key:+ (button held)}"
    n=0                             # the screen app's frames (in the card's /tmp)
    while [ ! -f $ROOT/tmp/dp200-shutdown/done.fb ] && [ $n -lt 5 ]; do sleep 1; n=$((n+1)); done
    rm -rf /tmp/x1_shut; mkdir -p /tmp/x1_shut
    cp $ROOT/tmp/dp200-shutdown/*.fb /tmp/x1_shut/ 2>/dev/null
    # the screen app goes first, so the frames stay up; Sindoh's screen
    # program stays frozen (its motion program is gone anyway)
    [ -f /tmp/x1_screen.pid ] && kill $(cat /tmp/x1_screen.pid) 2>/dev/null
    rm -f /tmp/x1_screen.pid
    for p in $(pids dp200_screen.py); do kill $p; done
    frame 1; say "web page and camera"
    inroot /usr/sbin/nginx -c $CONF -s quit 2>/dev/null
    for p in $(pidof ustreamer); do kill $p; done
    frame 2; say "Moonraker"
    for p in $(pids moonraker.py); do kill $p; done
    sleep 2
    frame 3; say "Klipper"
    sh $ST/x1_stage4.sh stop
    frame 4; say "heaters and motors"
    sh $ST/x1_stop.sh $ST/bin/upctool || say "HEATER CHECK FAILED - going on, the $what ends it"
    frame 5; say "saving files"
    soundd_stop
    net_stop
    rm -f $RUN/power.ok $RUN/power $RUN/power.key
    sync
    for m in dev/pts dev/shm dev sys proc; do umount $ROOT/$m 2>/dev/null; done
    # the SD card is a mount of its own; an installed root is a folder on
    # /userdata, which the system's own shutdown takes care of
    grep -q " $ROOT " /proc/mounts && { umount $ROOT 2>/dev/null || { sleep 2; umount $ROOT 2>/dev/null; } || {
        # e.g. a console shell standing in a folder of the card
        mount -o remount,ro $ROOT 2>/dev/null
        grep -q " $ROOT ext4 ro" /proc/mounts && say "card busy: set read-only instead"             || say "card busy and still writable (synced; the $what remounts it)"
    }; }
    sync
    frame done
    if [ -n "$dry" ]; then say "dry run: stopping before the $what"; return 0; fi
    if [ "$what" = reboot ]; then
        [ -n "$stock" ] && [ -d $BASE ] && { : > $BASE/BOOT_STOCK_ONCE; sync; say "the next start is Sindoh's firmware, once"; }
        say "reboot"
        reboot
        return 0
    fi
    say "power off"
    # Sindoh's /app/recovery_watchdog.sh asks for a RECOVERY BOOT (a full
    # reinstall from the recovery partition) when / stays read-only for
    # 10 s. The remount below makes it read-only; if the power did not go
    # off after all, that must not happen: freeze the watchdog script
    # first (a reboot brings it back).
    for p in $(pids recovery_watchdog); do kill -STOP $p; done
    # 2X (NAND board): stock's /app/screen_pwroff.sh ends its watcher
    # (/recovery/recovery.check.sh, which would ask for a recovery boot
    # from the SD card on finding / read-only) before the remount, and
    # drives GPIO 111 low after it ("write-protect"). The same here.
    [ "$BOARD" = 1X_r1 ] || for p in $(pids recovery.check.sh); do kill -9 $p; done
    echo s > /proc/sysrq-trigger
    echo u > /proc/sysrq-trigger
    sleep 1
    if [ "$BOARD" = TOC ]; then
        [ -d /sys/class/gpio/gpio111 ] || echo 111 > /sys/class/gpio/export
        echo out > /sys/class/gpio/gpio111/direction
        echo 0 > /sys/class/gpio/gpio111/value
    fi
    if [ -n "$key" ]; then
        echo 1 > $POWER_GPIO
        sleep 5
        echo 0 > $POWER_GPIO        # still here: the power board was not waiting (any more)
    fi
    # No hold of the button before this, or its answer came too late: stay
    # up (everything is stopped and saved) and answer the next hold.
    while :; do
        frame hold; say "hold the power button about 3 s to switch off"
        while [ "$(cat $KEY_GPIO 2>/dev/null)" != 0 ]; do usleep 100000; done
        frame done; say "power button held: power off"
        echo 1 > $POWER_GPIO
        sleep 5
        echo 0 > $POWER_GPIO
        while [ "$(cat $KEY_GPIO 2>/dev/null)" = 0 ]; do usleep 100000; done
    done
}
# Mainsail's power menu and "reboot" typed in the Debian root: Moonraker
# runs "sudo reboot" / "sudo poweroff" there, which cannot restart the
# printer from inside. dp200-power-request (install/rootfs/usr/local/sbin,
# the same on every model) stands in for those commands and writes the
# request powerd acts on. A root with sudo gets a rule for it; the card's
# root has none, so it gets a stand-in "sudo" that only passes those two
# on, and /run/dp200 is opened to the klipper user.
power_shims() {
    [ -f $ST/dp200-power-request ] || { echo "no dp200-power-request in $ST: Mainsail's reboot stays off"; return; }
    mkdir -p $ROOT/usr/local/sbin $ROOT/usr/local/bin $RUN
    cp $ST/dp200-power-request $ROOT/usr/local/sbin/dp200-power-request
    chmod 755 $ROOT/usr/local/sbin/dp200-power-request
    for n in reboot poweroff halt; do ln -sf dp200-power-request $ROOT/usr/local/sbin/$n; done
    if [ -x $ROOT/usr/bin/sudo ]; then
        grep -q "Stand-in for sudo" $ROOT/usr/local/bin/sudo 2>/dev/null && rm -f $ROOT/usr/local/bin/sudo
        if [ -f $ST/dp200-power.sudoers ] && [ -d $ROOT/etc/sudoers.d ]; then
            cp $ST/dp200-power.sudoers $ROOT/etc/sudoers.d/dp200-power
            chmod 440 $ROOT/etc/sudoers.d/dp200-power
        fi
    elif [ -f $ST/sudo-standin ]; then
        cp $ST/sudo-standin $ROOT/usr/local/bin/sudo
        chmod 755 $ROOT/usr/local/bin/sudo
        inroot chgrp klipper /run/dp200
        chmod 775 $RUN
    fi
}
# The front power button. The power circuit pulls GPIO 116 low for about
# 3 s once the button has been held about 3 s. Sindoh's /app/powerkeyd
# shuts the printer down on that pulse. While our screen app runs, the
# button is ours (dp200_screen.py: first hold opens the POWER page, a
# second hold there shuts down), so powerkeyd is frozen, not killed;
# "stop" lets it run again. powerd below covers the screen app being
# gone: then a pulse shuts down, as stock does.
KEY_GPIO=/sys/class/gpio/gpio116/value
[ "$BOARD" = TOC ] && KEY_GPIO=/sys/class/gpio/gpio130/value
# 7X and 5X (H_r1): key GPIO 165, power output 158 (stock's powerkeyd.sh),
# but how its power board answers is not known: the button stays stock's
# (powerkeyd runs its screen_pwroff.sh and cuts the power) and powerd is
# not started, so the screen's SHUT DOWN and REBOOT stay off.
[ "$BOARD" = H_r1 ] && KEY_GPIO=/sys/class/gpio/gpio165/value
powerkey_hold() { for p in $(pidof powerkeyd); do kill -STOP $p; done; }
powerkey_release() { for p in $(pidof powerkeyd); do kill -CONT $p; done; }
powerd_start() {
    [ "$BOARD" = H_r1 ] && { echo "x1_web: 7X: the power button stays stock's"; return; }
    [ -f /tmp/x1_powerd.pid ] && kill $(cat /tmp/x1_powerd.pid) 2>/dev/null
    cp $ST/x1_web.sh /tmp/x1_power.sh
    sh /tmp/x1_power.sh powerd > /tmp/x1_power.log 2>&1 &
    powerkey_hold
}
powerd_stop() {
    [ -f /tmp/x1_powerd.pid ] && kill $(cat /tmp/x1_powerd.pid) 2>/dev/null
    rm -f /tmp/x1_powerd.pid $RUN/power.ok
    powerkey_release
}
# Stock asks for an Ethernet address once at boot and gives up if none
# comes ("No lease, failing"; seen after a warm reboot, 2026-11-23): the
# printer is then on WiFi only. With a cable in and no address, ask again
# with stock's own command, in the background.
eth_retry() {
    [ "$(cat /sys/class/net/eth0/carrier 2>/dev/null)" = 1 ] || return
    ifconfig eth0 2>/dev/null | grep -q 'inet addr' && return
    (udhcpc -R -n -p /var/run/udhcpc.eth0.pid -i eth0 > /tmp/udhcpc_eth0.out 2>&1 &)
}
# Our own network side, on a cold start, and from the run-from-USB stick
# (X1_USB, install/x1/usb: there Sindoh's screen is stopped by the takeover,
# so nobody else can join a network). On a takeover from the installed system
# Sindoh's screen program has joined the WiFi and set the addresses. The
# scripts leave a running stock wpa_supplicant as it is and load our saved
# networks into it; a first run imports the secured networks saved on
# Sindoh's screen. On the stick all of it is kept on the stick.
# These are the DP200's scripts, used as they are: the 1X has the same
# WiFi module, wpa_supplicant and settings database.
#   dp200-wifi.sh   first run: copies the secured networks saved on
#                   Sindoh's screen into <root>/etc/dp200/wpa_supplicant.conf
#                   (from then on that file is ours: the touch screen's
#                   WIFI page scans, joins and forgets); starts
#                   wpa_supplicant and the DHCP-on-connect helper
#   dp200-netd.sh   applies <root>/etc/dp200/network.json (DHCP or fixed
#                   address per port, set on the screen)
# First run only: a fixed WiFi address set on Sindoh's screen is taken
# over into network.json, so the printer keeps its address (written
# without spaces: dp200-wifi-action.sh looks for "mode":"static").
net_seed() {
    J=$ROOT/etc/dp200/network.json
    [ -f $J ] && return
    DNS=$(sed -n 's/^nameserver *//p' /etc/resolv.conf 2>/dev/null | head -n 1)
    awk -v dns="$DNS" '
        /^iface mlan0 inet static/ { f = 1; next }
        /^iface|^auto/ { f = 0 }
        f && $1 == "address" { a = $2 }
        f && $1 == "netmask" { m = $2 }
        f && $1 == "gateway" { g = $2 }
        END { if (a != "" && m != "") {
                  if (dns == "") dns = g
                  printf "{\"mlan0\":{\"mode\":\"static\",\"ip\":\"%s\",\"mask\":\"%s\",\"gw\":\"%s\",\"dns\":\"%s\"}}\n", a, m, g, dns } }
    ' /etc/network/interfaces > $J.new 2>/dev/null
    [ -s $J.new ] && mv $J.new $J || rm -f $J.new
}
# The 2X's stock system has no wpa_cli (the 1X, 7X and 5X have one; found
# on the 2X, 2027-01-01: "wpa_cli: command not found"), and without it
# nothing asks for an address after a reconnect or on a network joined on
# our screen. Then our root's own copy is used: run by its own loader, as
# the stock C library is another one, and from RAM, so that it never keeps
# the card or the stick busy. Only this one program gets our libraries
# (--library-path), not the stock programs the action script starts.
WPA=/tmp/x1_wpa
wpa_ready() {
    command -v wpa_cli > /dev/null 2>&1 && return
    if [ ! -x $WPA/bin/wpa_cli ]; then
        mkdir -p $WPA/bin
        for f in /lib/ld-linux.so.3 $(inroot ldd /sbin/wpa_cli | awk '$2 == "=>" && $3 ~ /^\// {print $3}'); do
            cp -L $ROOT$f $WPA/ || return
        done
        cp -L $ROOT/sbin/wpa_cli $WPA/wpa_cli || return
        printf '#!/bin/sh\nexec %s/ld-linux.so.3 --library-path %s %s/wpa_cli "$@" -p /var/run/wpa_supplicant\n' $WPA $WPA $WPA > $WPA/bin/wpa_cli.new
        chmod 755 $WPA/bin/wpa_cli.new && mv $WPA/bin/wpa_cli.new $WPA/bin/wpa_cli
    fi
    PATH=$PATH:$WPA/bin
}
net_start() {
    [ -e /tmp/x1_cold ] || [ -n "$X1_USB" ] || return
    D=$ROOT/dp200
    [ -f $D/dp200-wifi.sh ] && [ -f $D/dp200-netd.sh ] && [ -f $D/dp200-wifi-action.sh ] ||
        { echo "x1_web: the network scripts are not in $D: WiFi not started"; return; }
    mkdir -p $ROOT/etc/dp200 $ROOT/run/wpa_supplicant /var/run/wpa_supplicant $RUN $ROOT/var/log
    net_seed
    wpa_ready
    DP200_WIFI_KEEP_REGION=1 sh $D/dp200-wifi.sh $ROOT
    if ! { [ -f /var/run/dp200-netd.pid ] && kill -0 $(cat /var/run/dp200-netd.pid) 2>/dev/null; }; then
        sh $D/dp200-netd.sh $ROOT < /dev/null >> $ROOT/var/log/dp200-netd.log 2>&1 &
        echo $! > /var/run/dp200-netd.pid
    fi
    grep -q " $ROOT/run/wpa_supplicant " /proc/mounts ||
        mount --bind /var/run/wpa_supplicant $ROOT/run/wpa_supplicant
    cp /lib/modules/8782/mlanutl $ROOT/run/mlanutl 2>/dev/null
    inroot /usr/bin/python3 /usr/local/bin/dp200_wifi.py apply
    touch $RUN/net.ok
}
net_stop() {                        # before the card is unmounted
    rm -f $RUN/net.ok
    [ -f /var/run/dp200-netd.pid ] && kill $(cat /var/run/dp200-netd.pid) 2>/dev/null
    rm -f /var/run/dp200-netd.pid
    for p in $(pids "wpa_cli -B"); do kill $p; done
    umount $ROOT/run/wpa_supplicant 2>/dev/null
}
# The speaker (2026-11-24): a USB sound card with its own amplifier,
# GPIO 180 (bank 5 pin 20, the registers stock's /app/audio_amp.sh
# writes). Klipper's [sindoh_sound] (the fork, klippy/extras/
# sindoh_sound.py) leaves one line in $RUN/sound/request: "wav NAME" (a
# file it wrote there), "tts LANG/FILE" (Sindoh's voice files, /app/TTS)
# or "file NAME" (printer_data/config/sounds). soundd plays it with
# stock's mplayer, amplifier on only while it plays. Names are checked:
# no paths outside those three folders.
SND=$RUN/sound
amp() {
    devmem 0xD401951C 32 0x00100000                     # GPIO 180 an output
    [ "$1" = on ] && devmem 0xD4019508 32 0x00100000 || devmem 0xD401950C 32 0x00100000
}
sound_play() {
    case "$1" in
    wav)  f=$SND/$2 ;;
    tts)  f=/app/TTS/$2 ;;
    file) f=$ROOT$K/printer_data/config/sounds/$2 ;;
    *)    echo "x1_sound: unknown request '$1'"; return ;;
    esac
    case "$2" in *..*|/*|"") echo "x1_sound: bad name '$2'"; return ;; esac
    [ -f "$f" ] || { echo "x1_sound: no file $f"; return; }
    amp on
    /bin/mplayer -really-quiet -noconsolecontrols -nolirc -vo null "$f" < /dev/null > /dev/null 2>&1
    amp off
}
soundd_start() {
    [ -x /bin/mplayer ] || return 0
    [ -f /tmp/x1_soundd.pid ] && kill $(cat /tmp/x1_soundd.pid) 2>/dev/null
    mkdir -p $SND; rm -f $SND/request
    inroot chown klipper:klipper /run/dp200/sound
    cp $ST/x1_web.sh /tmp/x1_sound.sh
    setsid sh /tmp/x1_sound.sh soundd < /dev/null > /tmp/x1_sound.log 2>&1 &
}
soundd_stop() {
    [ -f /tmp/x1_soundd.pid ] && kill $(cat /tmp/x1_soundd.pid) 2>/dev/null
    rm -f /tmp/x1_soundd.pid
    for p in $(pidof mplayer); do kill $p; done
    amp off
}
screen_stop() {
    [ -f /tmp/x1_screen.pid ] && kill $(cat /tmp/x1_screen.pid) 2>/dev/null
    rm -f /tmp/x1_screen.pid
    for p in $(pids dp200_screen.py); do kill $p; done
    for p in $(pids /app/appBrowser); do kill -CONT $p; done
}
case "$1" in
net)                                # the network side alone (it checks the same conditions)
    net_start
    ;;
start)
    grep -q " $ROOT/proc " /proc/mounts || { echo "start Klipper first (x1_stage4.sh start)"; exit 1; }
    [ -n "$(pids moonraker.py)" ] && { echo "already running"; exit 0; }
    for p in $(pids /sbin/lighttpd); do kill $p; done
    sleep 1
    mkdir -p $ROOT/var/log/nginx $ROOT/var/lib/nginx $ROOT/run
    time_zone
    eth_retry
    net_start
    stock_info
    cp $ST/x1_moonraker.conf $ROOT$K/printer_data/config/moonraker.conf
    # Klipper (our fork) and Moonraker stay at the commits on the card:
    # Moonraker's updater only offers the web page (Mainsail)
    for r in klipper moonraker; do
        c=$(inroot su -s /bin/sh klipper -c "git -C $K/$r rev-parse HEAD" 2>/dev/null)
        [ ${#c} -eq 40 ] && printf '\n[update_manager %s]\npinned_commit: %s\n' $r $c >> $ROOT$K/printer_data/config/moonraker.conf
    done
    mkdir -p $ROOT$K/printer_data/gcodes
    inroot chown -R klipper:klipper $K/printer_data
    cat > $ROOT$CONF <<EOF
user www-data;
worker_processes 1;
pid /run/x1_nginx.pid;
error_log /var/log/nginx/error.log;
events { worker_connections 64; }
http {
    include /etc/nginx/mime.types;
    default_type application/octet-stream;
    access_log off;
    sendfile on;
    map \$http_upgrade \$connection_upgrade { default upgrade; '' close; }
    upstream moonraker { server 127.0.0.1:7125; }
    server {
        listen $PORT default_server;
        root $K/mainsail;
        index index.html;
        server_name _;
        client_max_body_size 0;
        location / { try_files \$uri \$uri/ /index.html; }
        location = /index.html { add_header Cache-Control "no-store, no-cache, must-revalidate"; }
        location /websocket {
            proxy_pass http://moonraker/websocket;
            proxy_http_version 1.1;
            proxy_set_header Upgrade \$http_upgrade;
            proxy_set_header Connection \$connection_upgrade;
            proxy_set_header Host \$http_host;
            proxy_set_header X-Real-IP \$remote_addr;
            proxy_read_timeout 86400;
        }
        location ~ ^/(printer|api|access|machine|server)/ {
            proxy_pass http://moonraker\$request_uri;
            proxy_set_header Host \$http_host;
            proxy_set_header X-Real-IP \$remote_addr;
            proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
            proxy_set_header X-Scheme \$scheme;
        }
        location /webcam/ { proxy_pass http://127.0.0.1:8080/; proxy_buffering off; }
    }
}
EOF
    inroot su -s /bin/sh klipper -c "cd $K && exec $K/moonraker-env/bin/python \
        $K/moonraker/moonraker/moonraker.py -d $K/printer_data" > $ROOT/tmp/moonraker.out 2>&1 &
    inroot /usr/sbin/nginx -c $CONF
    # Mainsail's printer name from the model, if never set (printer_name.py)
    [ -f $ROOT/usr/local/bin/printer_name.py ] && inroot /usr/bin/python3 /usr/local/bin/printer_name.py > $ROOT/tmp/printer_name.log 2>&1 &
    webcam_start
    power_shims
    powerd_start
    soundd_start
    screen_start
    echo "x1_web: started. Page on port $PORT, Moonraker on 7125 (give it about 30 s)"
    ;;
status)
    for p in moonraker.py "nginx: master" dp200_screen.py "x1_power.sh powerd" "x1_sound.sh soundd"; do
        [ -n "$(pids "$p")" ] && echo "$p: running" || echo "$p: not running"
    done
    ;;
screen)
    screen_stop; time_zone; stock_info; screen_start ;;
powerd)                             # the loop behind SHUT DOWN / REBOOT (started by "start")
    cd /
    mkdir -p $RUN
    rm -f $RUN/power                # a request left on the card by an earlier run
    echo $$ > /tmp/x1_powerd.pid
    : > $RUN/power.ok
    was=1
    while :; do
        # the button, when the screen app is not running to handle it
        k=$(cat $KEY_GPIO 2>/dev/null)
        if [ "$k" = 0 ] && [ "$was" != 0 ] && [ -z "$(pids dp200_screen.py)" ]; then
            echo "x1_power: power button held and no screen app: shutting down, as stock does"
            power_do poweroff key; exit 0
        fi
        was=$k
        if [ -f $RUN/power ]; then
            w=$(cat $RUN/power)
            # empty: caught between create and write; read it again next round
            [ -n "$w" ] && rm -f $RUN/power
            case "$w" in poweroff|reboot|stock) power_do $w; exit 0 ;; esac
        fi
        sleep 1
    done
    ;;
power)
    case "$2" in poweroff|reboot|stock) power_do $2 $3 ;; *) echo "usage: $0 power reboot|poweroff|stock [dry]"; exit 1 ;; esac
    ;;
soundd)                             # the speaker loop (started by "start")
    cd /
    echo $$ > /tmp/x1_soundd.pid
    while :; do
        if [ -f $SND/request ]; then
            read what name < $SND/request
            rm -f $SND/request
            [ -n "$what" ] && sound_play "$what" "$name"
        fi
        usleep 200000
    done
    ;;
sound)                              # by hand: x1_web.sh sound tts eng/NAME.mp3
    sound_play "$2" "$3" ;;
stop)
    soundd_stop
    powerd_stop
    screen_stop
    inroot /usr/sbin/nginx -c $CONF -s quit 2>/dev/null
    for p in $(pids moonraker.py); do kill $p; done
    for p in $(pidof ustreamer); do kill $p; done
    sleep 2
    echo "x1_web: stopped"
    ;;
*)  echo "usage: $0 start|status|stop|screen|power reboot|poweroff [dry]|sound wav|tts|file NAME"; exit 1 ;;
esac
