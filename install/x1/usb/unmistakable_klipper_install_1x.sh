#!/bin/sh
# 3DWOX 1X: put our system on a printer with Sindoh's firmware
# (docs/1x_install_plan.md, "Install"). PC-tested only
# (test_install_1x.sh); not run on a printer yet.
#
# Run by the printer's own /app/auto_update.sh from the stick:
#   _update_rodin_1x/unmistakable_klipper_install_1x.she   this script
#                                    (pack_usb.py --model 1x-install)
#   _update_rodin_1x/x1_klipper_install.tar.gz             our system
#   _update_rodin_1x/x1_klipper_install.info               its md5 and size
#                                    (both from make_update_1x.py --root)
# It must be the only unmistakable*.she there, with no Sindoh update.
#
# Order: the archive's md5 and the room (1 GB must stay free on /userdata:
# Sindoh's own update borrows it); a touch; a Klipper of ours that somebody
# started by hand is stopped (never during a print); the archive is unpacked
# into /userdata/klipper/install_new and checked there (every file's md5,
# the scripts' syntax, and Klipper and Moonraker are loaded once inside it);
# this printer's motor currents are written from Sindoh's database (only
# read). Then it gets its name, /userdata/klipper/root, in one step. The
# last file is the start file /etc/init.d/S99klipper, and that one becomes
# executable only when it is complete: Sindoh's rcS starts no other.
#
# So a power cut at any point leaves a printer that starts Sindoh's
# firmware as before; the same stick again goes on or begins anew. On a
# printer with our system it does nothing (that is the update stick's
# work). Our files without the start file (kept by the uninstall stick, or
# Sindoh's own update took the start file away) are used again as they are,
# with all settings.
#
# Writes only inside /userdata/klipper, and /etc/init.d/S99klipper. No
# file of Sindoh's is changed, no Sindoh program is started here. It holds
# no SSH key and no network setting: the first start takes the Wi-Fi
# networks saved on Sindoh's screen (x1_web.sh net_start), and there is no
# SSH until somebody puts a key into /userdata/klipper/ssh.
# It cannot see a print of Sindoh's own firmware: do not put the stick in
# during one.
exec > /dev/console 2>&1
export PATH=$PATH:/usr/sbin:/sbin:/usr/bin:/bin   # chroot is in an sbin folder
BASE=/userdata/klipper
HOOK=/etc/init.d/S99klipper
STICK=${1:-/mnt/sda1/_update_rodin_1x}
ME=unmistakable_klipper_install_1x.she      # gone = the stick was taken out
TITLE="== KLIPPER INSTALL =="
TAG=klipper_install_1x

# ==== shared: the same text in unmistakable_klipper_install_1x.sh,
# unmistakable_klipper_remove_1x.sh and unmistakable_klipper_update_1x.sh
# (each .she holds one script; the tests compare them) ====
# Started by mdev, which runs with umask 0 in /dev: without this every folder
# we make would be writable by everyone
umask 022
cd /
LOG=/tmp/$TAG.log
# One of us at a time: a stick pulled and put back while files are being
# exchanged or deleted starts this script (or another of them) once more.
# (in RAM, so a power cut leaves none; 10 s for one that is just ending)
LOCK=/tmp/klipper_stick_1x.lock
_i=0
while ! mkdir $LOCK 2>/dev/null; do
    _p=$(cat $LOCK/pid 2>/dev/null)
    if [ -n "$_p" ]; then
        case "$({ tr '\0' ' ' < /proc/$_p/cmdline; } 2>/dev/null)" in
        *unmistakable_klipper_*_1x.sh*) ;;
        *) rm -rf /tmp/klipper_stick_1x.lock; continue ;;       # it was killed
        esac
    fi
    _i=$((_i+1)); [ $_i -gt 10 ] && { echo "[$TAG] already at work: nothing done"; exit 1; }
    sleep 1
done
echo $$ > $LOCK/pid
trap 'rm -rf /tmp/klipper_stick_1x.lock' EXIT
note() {
    echo "[$TAG] $*"
    echo "$(cut -d' ' -f1 /proc/uptime) $*" >> $LOG
    [ -f "$STICK/$ME" ] && echo "$*" >> "$STICK/$TAG.log"
}
# Sindoh's own text tool (it ends an older message of itself first)
show() { /app/display.sh "$TITLE" "$1" "$2" "$3" > /dev/null 2>&1; note "screen: $1 / $2 / $3"; }
# every process: pid and whole command line (BusyBox ps cuts long ones).
# Read to the end before anything searches it: the searching program's own
# command line holds what it looks for.
ps_list() {
    for _d in /proc/[0-9]*; do
        echo "${_d#/proc/} $({ tr '\0' ' ' < $_d/cmdline; } 2>/dev/null)"
    done
}
procs() {       # pids whose command line holds $1
    _l=$(ps_list)
    echo "$_l" | awk -v p="$1" 'index($0, p) { print $1 }'
}
ours_up() {
    case "$(ps_list)" in
    *klippy.py*|*moonraker.py*|*dp200_screen.py*|*"x1_power.sh powerd"*|*"x1_stage4.sh start"*|*"x1_web.sh start"*) return 0 ;;
    esac
    return 1
}
# the root our programs run from: the one whose /proc is mounted
our_root() {
    for _r in $BASE/root /tmp/sd /tmp/x1_usb/root; do
        grep -q " $_r/proc " /proc/mounts && { echo $_r; return; }
    done
}
# 0 = no print and no move or heating command at work. Klipper's own answer,
# through Moonraker; no clear answer counts as busy.
idle() {
    [ -n "$(procs klippy.py)" ] || return 0
    _a=$(wget -q -T 5 -O - "http://127.0.0.1:7125/printer/objects/query?print_stats&idle_timeout" 2>/dev/null)
    case "$_a" in *'"print_stats"'*) ;; *) note "Klipper runs but does not answer"; return 1 ;; esac
    case "$_a" in *'"idle_timeout"'*) ;; *) note "Klipper's answer has no idle state"; return 1 ;; esac
    ! echo "$_a" | grep -q '"state": *"\(printing\|paused\|Printing\)"'
}
# Whoever has the panel must not take the touches meant for our questions.
# Our app is ended (a stopped one would get them all afterward) and started
# again by screen_back; Sindoh's is only halted, as x1_web.sh does: started
# by hand it hangs at "Booting".
OURSCREEN=
HALTED=
screen_off() {
    if [ -n "$(procs dp200_screen.py)" ] && [ -n "$(our_root)" ]; then
        OURSCREEN=$(our_root)
        [ -f /tmp/x1_screen.pid ] && kill $(cat /tmp/x1_screen.pid) 2>/dev/null
        rm -f /tmp/x1_screen.pid
        for _p in $(procs dp200_screen.py); do kill $_p 2>/dev/null; done
    fi
    for _p in $(procs /app/appBrowser); do
        [ "$(awk '{print $3}' /proc/$_p/stat 2>/dev/null)" = T ] && continue
        kill -STOP $_p && HALTED="$HALTED $_p"
    done
}
screen_back() {
    for _p in $(procs /app/tinydebug); do kill -9 $_p 2>/dev/null; done
    for _p in $HALTED; do kill -CONT $_p 2>/dev/null; done
    [ -n "$OURSCREEN" ] && X1_ROOT=$OURSCREEN sh $OURSCREEN/stage/x1_web.sh screen > /dev/null 2>&1
}
restart() { note "restart"; sync; reboot; sleep 60; exit 0; }
# Before a file in /etc is deleted: Sindoh's file check (recovery.check.sh,
# from about a minute after its start, on every start) asks for a recovery
# boot when a file it has just listed is gone. A halted check asks for
# nothing; the restart ends it, and the next start runs it again.
hold_check() {
    for _p in $(procs "recovery.check.sh --post-file-integrity"); do kill -STOP $_p 2>/dev/null; done
}
# a cold start on which nothing of ours runs (yet, or any more)
cold_idle() { [ -e /tmp/x1_cold ] && [ ! -e $BASE/COLD_MANUAL ] && ! ours_up; }
# End with nothing changed. $1 = exit code (0: auto_update.sh goes on and
# unmounts the stick; 1: it stops).
leave() {
    # Power-on with the stick in: a cold start waits only 2 minutes for the
    # boot script that called us (x1_hook.sh); after that nobody starts
    # anything any more
    if cold_idle && [ -z "$(procs $BASE/boot.sh)" ]; then
        show "Nothing was changed" "The printer" "starts again"
        sleep 3; restart
    fi
    screen_back
    exit $1
}
# $1 $2: why; shown until the stick is out, at most 2 minutes. No limit at a
# cold power-on: nothing starts with the stick in (x1_boot.sh), and leave
# would restart the printer again and again.
refuse() {
    note "refused: $1 $2"
    screen_off
    show "$1" "$2" "Take the stick out"
    _i=0
    while [ -f "$STICK/$ME" ] && { [ $_i -lt 60 ] || cold_idle; }; do sleep 2; _i=$((_i+1)); done
    leave 1
}
# Wait until nobody touches the screen: the end of a long touch on one
# question must not answer the next one.
quiet() {
    _i=0
    while [ $_i -lt 15 ]; do
        cat /dev/event0 > /tmp/$TAG.touch 2>/dev/null &
        _c=$!
        sleep 2
        kill $_c 2>/dev/null
        [ -s /tmp/$TAG.touch ] || break
        _i=$((_i+1))
    done
    rm -f /tmp/$TAG.touch
}
# A question: 0 = the screen was touched, 1 = the stick was taken out. Only
# keywait's exit 0 is a touch: Sindoh's hotplug script kills every tinydebug
# when a stick goes, this one too.
ask() {
    quiet
    show "$1" "$2" "$3"
    while :; do
        /app/tinydebug keywait > /dev/null 2>&1
        _k=$?
        sleep 1                         # let a removal finish (unmount)
        [ -f "$STICK/$ME" ] || { note "answer: stick out"; return 1; }
        [ $_k = 0 ] && { note "answer: touch"; return 0; }
        show "$1" "$2" "$3"
    done
}
checks() {
    BOARD=$(cat /sys/kernel/board_name 2>/dev/null)
    [ "$BOARD" = 1X_r1 ] || { note "not a 3DWOX 1X (board ${BOARD:-unknown}): nothing done"; exit 1; }
    # never put a message over a print: only the log says why
    idle || { note "Klipper is printing or busy: nothing done. Try again when it is idle"; exit 1; }
    [ "$(cat /sys/kernel/watchdog_reason 2>/dev/null)" = 1 ] && refuse "Recovery is pending" "(Sindoh)"
    for _f in /updating_usb /updating_network; do [ -e $_f ] && refuse "Sindoh update" "not finished"; done
    # Sindoh's boot script writes the chip's fuses when it counts another
    # number of processors than four: never send a printer there
    [ "$(grep -c '^processor' /proc/cpuinfo)" = 4 ] || refuse "Not 4 processors" "(see the log)"
    awk '$2 == "/" { o = $4 } END { exit ("," o ",") ~ /,ro,/ }' /proc/mounts || refuse "System is read-only" "restart, try again"
    grep -q " /userdata " /proc/mounts || refuse "No /userdata" "restart, try again"
    { [ -L $BASE ] || grep -q " $BASE " /proc/mounts; } && refuse "/userdata/klipper" "is not a folder"
    grep -q " /tmp/x1_usb/root " /proc/mounts && refuse "Klipper runs from" "a USB stick"
    for _f in "$STICK"/unmistakable*.she "$STICK"/update.she; do
        [ -f "$_f" ] || continue
        [ "$_f" = "$STICK/$ME" ] || refuse "Other programs" "on this stick"
    done
}
# Our start scripts at work: let them finish, a stop half way through would
# miss what comes up after it.
starting() {
    _l=$(ps_list)
    case "$_l" in *"x1_stage4.sh start"*|*"x1_web.sh start"*) return 0 ;; esac
    case "$_l" in *stage/x1_boot.sh*) grep -q "starting Klipper" /tmp/x1_boot.log 2>/dev/null; return ;; esac
    return 1
}
# Stop our system the way SHUT DOWN and REBOOT on our screen do (x1_web.sh
# "power reboot dry": web side, Moonraker, Klipper, cores held, heater
# outputs checked, unmounted; "dry" leaves the restart to us).
# 0 = nothing of ours runs, 1 = could not begin, nothing stopped,
# 2 = stopped, but the heater check failed: restart at once
stop_ours() {
    _i=0
    while starting; do
        [ $_i = 0 ] && show "Klipper is starting" "please wait" ""
        _i=$((_i+1)); [ $_i -gt 60 ] && return 1
        sleep 2
    done
    # still waiting for their turn: they must not start it behind our back
    for _p in $(procs $BASE/boot.sh) $(procs stage/x1_boot.sh); do kill $_p 2>/dev/null; done
    R=$(our_root)
    if [ -z "$R" ]; then ours_up && return 1; return 0; fi
    [ -f $R/stage/x1_web.sh ] || return 1
    show "Stopping Klipper" "please wait" "DO NOT POWER OFF"
    # its power helper first: it would take our stop for its own work
    [ -f /tmp/x1_powerd.pid ] && kill $(cat /tmp/x1_powerd.pid) 2>/dev/null
    cp $R/stage/x1_web.sh /tmp/x1_stick_stop.sh     # (it unmounts an SD card root under itself)
    X1_ROOT=$R sh /tmp/x1_stick_stop.sh power reboot dry > /tmp/x1_stick_stop.log 2>&1
    cat /tmp/x1_stick_stop.log >> $LOG
    grep -q "HEATER CHECK FAILED\|OUTPUT IS STILL ON" /tmp/x1_stick_stop.log && return 2
    grep -q "heater outputs off" /tmp/x1_stick_stop.log || return 2
    [ -z "$(procs klippy.py)" ] || return 2
    return 0
}
mounts_in() { awk -v r="$1/" 'index($2, r) == 1 { print $2 }' /proc/mounts | sort -r; }
# 0 = nothing is mounted inside folder $1 any more
free_mounts() {
    for _s in TERM KILL; do
        for _m in $(mounts_in $1); do umount $_m 2>/dev/null; done
        [ -z "$(mounts_in $1)" ] && return 0
        for _d in /proc/[0-9]*; do      # what still runs chrooted in there
            case "$(readlink $_d/root 2>/dev/null)" in
            "$1"|"$1"/*) note "still in use by pid ${_d#/proc/}: kill -$_s"; kill -$_s ${_d#/proc/} 2>/dev/null ;;
            esac
        done
        sleep 2
    done
    for _m in $(mounts_in $1); do umount $_m 2>/dev/null; done
    [ -z "$(mounts_in $1)" ] && return 0
    note "still mounted: $(mounts_in $1 | tr '\n' ' ')"
    return 1
}
finish() {      # $1 $2: the result; then the restart
    # (the stick can be out already: then nothing would end the keywait)
    [ -f "$STICK/$ME" ] || { show "$1" "$2" "Restarting"; sleep 6; restart; }
    show "$1" "$2" "Stick out: restart"
    /app/tinydebug keywait > /dev/null 2>&1     # (a touch does it too)
    sleep 1
    restart
}
# ==== end of the shared part ====

# (removals below name /userdata/klipper literally, never only a variable:
# an empty one would be the whole system)
ROOT=$BASE/root
A=$STICK/x1_klipper_install.tar.gz
I=$STICK/x1_klipper_install.info
NEW=$BASE/install_new       # the system until it is checked; never started
FREE_KB=1048576             # stays free on /userdata
val() { sed -n "s/^$1=//p" "$I" 2>/dev/null | head -n 1 | tr -d '\r'; }
there() { [ -e "$1" ] || [ -L "$1" ]; }
# The start file: install/x1/S99klipper, word for word (the tests compare)
hook_text() {
    cat <<'EOH'
#!/bin/sh
# 3DWOX 1X: start Klipper at boot (docs/1x_install_plan.md). Installed by
# the 1X installer as /etc/init.d/S99klipper; the only file of ours on the
# stock system. Removing it (or a Sindoh firmware update, which replaces
# the root) gives a stock printer again. The work is done in the
# background by x1_hook.sh (installed as boot.sh: SSH, then x1_boot.sh), so the stock boot is not held up.
BOOT=/userdata/klipper/boot.sh
case "$1" in
start)
    # "early" must finish before the console logs in (it may cover
    # /run.sh for a cold start); the rest runs in the background
    [ -f $BOOT ] && { sh $BOOT early > /dev/null 2>&1; (sh $BOOT > /dev/null 2>&1 &); }
    ;;
stop) ;;
*)  echo "usage: $0 start|stop" ;;
esac
exit 0
EOH
}
no_hook() { hold_check; rm -f /etc/init.d/S99klipper; }
# Sindoh's rcS starts the executable files only, so chmod is the moment our
# system takes over. Before it the printer starts as Sindoh made it.
hook_on() {
    no_hook
    hook_text > $HOOK || return 1
    sync
    [ "$(cat $HOOK)" = "$(hook_text)" ] || return 1     # (a full disk)
    chmod 755 $HOOK && sync && [ -x $HOOK ]
}
# our whole system is there. (root/ gets its name when all of it is checked;
# the uninstaller deletes boot.sh first)
complete() { [ -x $ROOT/usr/bin/python3 ] && [ -f $ROOT/stage/x1_boot.sh ] && [ -f $BASE/boot.sh ]; }
drop_new() {
    there $NEW || return 0
    free_mounts $NEW && rm -rf /userdata/klipper/install_new
    sync
    ! there $NEW
}
# Our system has not got its name yet: clean up and restart
give_up() {
    note "gave up: $1"
    drop_new
    rmdir /userdata/klipper 2>/dev/null     # (only when nothing else is in it)
    sync
    finish "$1" "Nothing was changed"
}
stop_or_leave() {
    # (a print can have been started from the web page in the meantime)
    idle || { show "Klipper is busy" "Nothing was changed" ""; sleep 5; leave 1; }
    stop_ours
    case $? in
    1)  show "Cannot stop Klipper" "use POWER, SINDOH" "then try again"; sleep 10; leave 1 ;;
    2)  show "Heater check failed" "Nothing was changed" "Restarting now"; restart ;;
    esac
}
unpack() {
    show "Unpacking" "takes some minutes" "DO NOT POWER OFF"
    drop_new || give_up "Still in use"
    mkdir -p $NEW || give_up "Cannot write"
    tar -xzf "$A" -C $NEW 2>> $LOG || give_up "Unpacking failed"
    sync
}
verify() {
    show "Checking the files" "takes some minutes" "DO NOT POWER OFF"
    [ -s $NEW/MANIFEST.md5 ] && [ -f $NEW/files/boot.sh ] && [ -f $NEW/files/root/stage/x1_boot.sh ] &&
        [ -x $NEW/files/root/usr/bin/python3 ] || give_up "Not our archive"
    [ "$(ls -A $NEW/files | tr '\n' ' ')" = "boot.sh root " ] || give_up "Not our archive"
    [ -z "$(find $NEW/files ! -type f ! -type d ! -type l)" ] || give_up "Not our archive"
    # the same files with the same contents, none missing, none more. (Some
    # names have spaces. Whole lines are sorted, here and in the builder.)
    (cd $NEW/files && find . -type f -print0 | xargs -0 md5sum) | LC_ALL=C sort > $NEW/have.md5
    [ "$(md5sum < $NEW/have.md5)" = "$(md5sum < $NEW/MANIFEST.md5)" ] || give_up "Files are damaged"
    [ "$(find $NEW/files -type l | wc -l)" -eq "$LINKS" ] || give_up "Links are missing"
    for _f in $NEW/files/boot.sh $NEW/files/root/stage/*.sh $NEW/files/root/dp200/*.sh; do
        sh -n $_f 2>> $LOG || { note "syntax: $_f"; give_up "A script is damaged"; }
    done
}
# Load Klipper and Moonraker once, in our root and on this kernel. It also
# builds Klipper's C part (chelper), so the first start does not wait for it.
selfcheck() {
    show "Trying the new code" "please wait" "DO NOT POWER OFF"
    _r=$NEW/files/root
    # (like x1_stage4.sh, the few devices a compiler and Python want)
    mount -t proc proc $_r/proc
    mount -t tmpfs -o mode=755,size=512k dev $_r/dev && {
        mknod -m 666 $_r/dev/null c 1 3
        mknod -m 666 $_r/dev/zero c 1 5
        mknod -m 666 $_r/dev/urandom c 1 9
    }
    _bad=
    for _w in klippy moonraker; do
        case $_w in
        klippy)    _d=klipper/klippy; _c='import chelper; chelper.get_ffi(); import klippy, configfile, mcu; print("KLIPPY_OK")' ;;
        moonraker) _d=moonraker; _c='import moonraker.server; print("MOONRAKER_OK")' ;;
        esac
        chroot $_r /usr/bin/env -i PATH=/usr/local/bin:/usr/bin:/bin HOME=/root LC_ALL=C.UTF-8 \
            su -s /bin/sh klipper -c "cd /home/klipper/$_d && /home/klipper/$_w-env/bin/python -B -c '$_c'" > $NEW/$_w.out 2>&1
        cat $NEW/$_w.out >> $LOG
        grep -q '^[A-Z]*_OK' $NEW/$_w.out || { _bad=$_w; break; }
    done
    [ -z "$_bad" ] || { note "does not load: $_bad: $(tail -n 1 $NEW/$_bad.out)"; give_up "New code not usable"; }
    free_mounts $NEW || give_up "Still in use"
}
# This printer's own motor currents, from Sindoh's database, for the root $1.
# Without usable values x1_printer.cfg's defaults stay.
machine() {
    _m=$1/home/klipper/printer_data/config
    mkdir -p $_m
    sh $1/stage/x1_machine_cfg.sh $_m/x1_machine.cfg /app/nvram/karas.db > /tmp/$TAG.machine 2>&1
    cat /tmp/$TAG.machine >> $LOG
    note "$(tail -n 1 /tmp/$TAG.machine)"
}
# The checked system gets its place; root/ comes last and in one step.
place() {
    show "Installing" "please wait" "DO NOT POWER OFF"
    # flags and an old backup of a system that is gone
    (cd /userdata/klipper && rm -f BOOT_STOCK BOOT_STOCK_ONCE BOOT_COLD_ONCE COLD_MANUAL COLD_FAILED) || return 1
    rm -rf /userdata/klipper/update_old
    mv $NEW/files/boot.sh $BASE/boot.sh || return 1
    : > $BASE/BOOT_COLD                 # every power-on starts ours, not Sindoh's first
    echo "$MD5 $VERSION" > $BASE/update_installed   # (what the update stick calls "the version before")
    sync
    mv $NEW/files/root $ROOT || return 1
    sync
}
# The rest, for a new system and for one that was here: every step can be
# done again after a power cut.
go_live() {
    show "Installing" "the start file" "DO NOT POWER OFF"
    drop_new
    # print files the uninstall stick kept: into the folder "kept"
    _g=$ROOT/home/klipper/printer_data/gcodes
    for _d in $BASE/gcodes $BASE/gcodes_[0-9]*; do
        [ -d $_d ] && [ ! -L $_d ] || continue
        mkdir -p $_g
        _t=$_g/kept; _i=1
        while there $_t; do _i=$((_i+1)); _t=$_g/kept_$_i; done
        mv $_d $_t && note "print files from before: folder ${_t##*/}"
    done
    [ -f $ROOT/home/klipper/printer_data/config/x1_machine.cfg ] || machine $ROOT
    sync
    if ! hook_on; then
        no_hook; sync
        finish "Could not write" "the start file"
    fi
    note "wrote $HOOK"
    [ -e $BASE/BOOT_STOCK ] && finish "Klipper is on, but" "BOOT_STOCK is set"
    finish "Klipper is installed" ""
}

: > $LOG
note "start, uptime $(cut -d' ' -f1 /proc/uptime), kernel $(uname -r), Sindoh firmware $(sed -n "s/.*echo '\(ROD[^']*\)'.*/\1/p" /snapshot_version.sh 2>/dev/null | head -n 1)"
checks
# (empty or not executable: the power went while this script wrote it)
if [ -L $HOOK ] || { [ -s $HOOK ] && ! grep -q "$BASE/boot.sh" $HOOK; }; then
    refuse "S99klipper is not" "the one we know"
fi
if [ -s $HOOK ] && [ -x $HOOK ]; then
    complete && refuse "Already installed:" "use the update stick"
    refuse "Installed in part:" "uninstall it first"
fi
if there $ROOT; then
    complete || refuse "Part of an old one:" "uninstall it first"
    case "$(cat $BASE/update_old/STATE 2>/dev/null)" in
    exchanging|undoing) refuse "Last update broke off" "use the update stick" ;;
    esac
    screen_off
    ask "Klipper is here, off" "Touch: turn it on" "Stick out: cancel" || leave 1
    stop_or_leave
    go_live
fi

[ -f "$A" ] || refuse "No install file" "on the stick"
MD5=$(val md5); SIZE=$(val size_kb); LINKS=$(val links); VERSION=$(val version)
[ "$(val board)" = 1X_r1 ] || refuse "Install file is not" "for a 3DWOX 1X"
for _v in "$SIZE" "$LINKS"; do
    case "$_v" in ""|*[!0-9]*) refuse "Install info file" "not readable" ;; esac
done
[ ${#MD5} = 32 ] || refuse "Install info file" "not readable"
HAVE=$(df -k /userdata | tail -n 1 | awk '{ print $(NF-2) }')
# (what an install that broke off left behind goes first)
there $NEW && HAVE=$((HAVE + $(du -sk $NEW | cut -f1)))
[ "$HAVE" -ge $((SIZE + FREE_KB)) ] || refuse "Not enough room" "$(((SIZE + FREE_KB - HAVE) / 1024 + 1)) MB short"
screen_off
show "Checking the stick" "please wait" ""
[ "$(md5sum < "$A" | cut -d' ' -f1)" = "$MD5" ] || refuse "Install file damaged" "(md5)"
ask "Touch: install" "Klipper $VERSION" "Stick out: cancel" || leave 1
stop_or_leave
unpack
verify
selfcheck
machine $NEW/files/root
place || finish "Install failed" "do it once more"
go_live
