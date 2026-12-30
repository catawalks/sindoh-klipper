#!/bin/sh
# 3DWOX 1X: update our installed system from a USB stick, or go back to the
# version before (docs/1x_install_plan.md, "Update"). PC-tested only
# (test_remove_update_1x.sh); not run on a printer yet.
#
# Run by the printer's own /app/auto_update.sh from the stick:
#   _update_rodin_1x/unmistakable_klipper_update_1x.she   this script
#                                    (pack_usb.py --model 1x-update)
#   _update_rodin_1x/x1_klipper_update.tar.gz             the new files
#   _update_rodin_1x/x1_klipper_update.info               their md5 and size
#                                    (both from make_update_1x.py)
# It must be the only unmistakable*.she there, with no Sindoh update.
#
# The archive holds whole parts ("units": one file, or the klipper or the
# moonraker folder) and only parts this script knows (unit_ok below): the
# start scripts, the configs in stage/, the firmware pair, the screen app,
# the host code. The owner's printer.cfg, saved variables, print files,
# logs, network settings and SSH keys are in none of them, and an archive
# that names anything else is refused. (stage/x1_printer.cfg and
# x1_macros.cfg reach printer_data at the next start, by x1_stage4.sh.)
#
# Order: the archive's md5 and the room (1 GB must stay free on /userdata:
# Sindoh's own update borrows it); a touch; Klipper is stopped (never
# during a print); the archive is unpacked beside the system and checked
# (every file's md5, the scripts' syntax, and the new host code is imported
# and its C part built inside our own root). Only then the parts are
# exchanged, by renaming: the old ones go to /userdata/klipper/update_old.
#
# The way back: put the same stick in again: "Touch: go back". An exchange
# that a power cut broke off is undone by the same stick; until then
# BOOT_STOCK (x1_hook.sh) keeps the printer on Sindoh's firmware, so a
# half-exchanged system never starts.
#
# Writes only inside /userdata/klipper. No Sindoh program is started here.
# It cannot see a print of Sindoh's own firmware: do not put the stick in
# during one.
exec > /dev/console 2>&1
BASE=/userdata/klipper
STICK=${1:-/mnt/sda1/_update_rodin_1x}
ME=unmistakable_klipper_update_1x.she       # gone = the stick was taken out
TITLE="== KLIPPER UPDATE =="
TAG=klipper_update_1x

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

# (recursive removals below name /userdata/klipper literally, never only a
# variable: an empty one would be the whole system)
ROOT=$BASE/root
A=$STICK/x1_klipper_update.tar.gz
I=$STICK/x1_klipper_update.info
NEW=$ROOT/update_new        # inside the root: its own tar and Python work on it
OLD=$BASE/update_old        # the version before, and how far an exchange got (STATE)
NOW=$BASE/update_installed  # md5 and version of the update that is in
FREE_KB=1048576             # stays free on /userdata
val() { sed -n "s/^$1=//p" "$I" 2>/dev/null | head -n 1 | tr -d '\r'; }
inroot() { chroot $ROOT /usr/bin/env -i PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin HOME=/root LC_ALL=C.UTF-8 "$@"; }
there() { [ -e "$1" ] || [ -L "$1" ]; }
unit_ok() {
    case "$1" in ""|/*|*..*|*[!A-Za-z0-9_./-]*|*/) return 1 ;; esac
    case "$1" in
    boot.sh|root/etc/dp200/build) return 0 ;;
    root/home/klipper/klipper|root/home/klipper/moonraker) return 0 ;;
    root/stage/*|root/dp200/*|root/usr/local/bin/*) return 0 ;;
    esac
    return 1
}
drop_new() { rm -rf /userdata/klipper/root/update_new; }
# Stopped, but nothing exchanged: clean up and restart
give_up() {
    note "gave up: $1"
    free_mounts $ROOT && drop_new
    sync
    finish "$1" "Nothing was changed"
}
unpack() {
    show "Unpacking" "please wait" "DO NOT POWER OFF"
    free_mounts $ROOT || give_up "Still in use"
    drop_new; mkdir $NEW || give_up "Cannot write"
    inroot /usr/bin/tar -xzf - -C /update_new < "$A" 2>> $LOG || give_up "Unpacking failed"
    sync
}
verify() {
    show "Checking the files" "please wait" "DO NOT POWER OFF"
    [ -s $NEW/UNITS ] && [ -s $NEW/MANIFEST.md5 ] && [ -d $NEW/files ] || give_up "Not our update"
    while read -r _u; do
        unit_ok "$_u" || { note "not allowed: $_u"; give_up "Not our update"; }
        there $NEW/files/$_u || { note "missing: $_u"; give_up "Update incomplete"; }
    done < $NEW/UNITS
    # (a part named twice would be exchanged twice, and its old files lost)
    [ -z "$(sort $NEW/UNITS | uniq -d)" ] || give_up "Not our update"
    [ -z "$(find $NEW/files ! -type f ! -type d)" ] || give_up "Not our update"      # no links
    # the same files with the same contents, none missing, none more
    (cd $NEW/files && find . -type f | LC_ALL=C sort | xargs md5sum) > $NEW/have.md5
    [ "$(md5sum < $NEW/have.md5)" = "$(md5sum < $NEW/MANIFEST.md5)" ] || give_up "Files are damaged"
    for _f in $NEW/files/boot.sh $NEW/files/root/stage/*.sh $NEW/files/root/dp200/*.sh; do
        [ -f $_f ] || continue
        sh -n $_f 2>> $LOG || { note "syntax: $_f"; give_up "A script is damaged"; }
    done
}
# The new Python code, in our root, before it takes anyone's place. It also
# builds Klipper's C part (chelper), so the first start does not wait for it.
selfcheck() {
    show "Trying the new code" "please wait" "DO NOT POWER OFF"
    _h=/update_new/files/root/home/klipper
    chown -R 0:0 $NEW/files
    if [ -d $ROOT$_h ]; then inroot chown -R klipper:klipper $_h || give_up "Check failed"; fi
    chmod 755 $NEW
    # (like x1_stage4.sh, the few devices a compiler and Python want)
    mount -t proc proc $ROOT/proc
    mount -t tmpfs -o mode=755,size=512k dev $ROOT/dev && {
        mknod -m 666 $ROOT/dev/null c 1 3
        mknod -m 666 $ROOT/dev/zero c 1 5
        mknod -m 666 $ROOT/dev/urandom c 1 9
    }
    cat > $NEW/check.py <<'EOP'
import os, sys
for top in sys.argv[1:]:
    files = [top] if os.path.isfile(top) else [
        os.path.join(d, f) for d, _, fs in os.walk(top) for f in fs if f.endswith('.py')]
    for f in files:
        with open(f, 'rb') as h:
            compile(h.read(), f, 'exec')
print('SYNTAX_OK')
EOP
    _bad=
    # (not Klipper's scripts folder: some of it is still Python 2)
    inroot /usr/bin/python3 -B /update_new/check.py /update_new/files/root/stage /update_new/files/root/usr \
        $_h/klipper/klippy $_h/moonraker/moonraker >> $LOG 2>&1 || _bad="syntax"
    if [ -z "$_bad" ] && [ -d $ROOT$_h/klipper ]; then
        inroot su -s /bin/sh klipper -c "cd $_h/klipper/klippy && /home/klipper/klippy-env/bin/python -B -c 'import chelper; chelper.get_ffi(); import klippy, configfile, mcu; print(\"KLIPPY_OK\")'" > $NEW/klippy.out 2>&1
        cat $NEW/klippy.out >> $LOG
        grep -q '^KLIPPY_OK' $NEW/klippy.out || _bad="Klipper"
    fi
    if [ -z "$_bad" ] && [ -d $ROOT$_h/moonraker ]; then
        inroot su -s /bin/sh klipper -c "cd $_h/moonraker && /home/klipper/moonraker-env/bin/python -B -c 'import moonraker.server; print(\"MOONRAKER_OK\")'" > $NEW/moonraker.out 2>&1
        cat $NEW/moonraker.out >> $LOG
        grep -q '^MOONRAKER_OK' $NEW/moonraker.out || _bad="Moonraker"
    fi
    [ -z "$_bad" ] || { note "the new code does not load: $_bad"; give_up "New code not usable"; }
    free_mounts $ROOT || give_up "Still in use"
}
# While parts are being exchanged a power cut must not start the mixture:
# BOOT_STOCK is x1_hook.sh's own switch for that. One set by the owner stays.
guard_on() {    # $1 = STATE to write
    [ -e $BASE/BOOT_STOCK ] || : > $OLD/OUR_BOOT_STOCK
    echo $1 > $OLD/STATE; sync
    [ "$(cat $OLD/STATE)" = $1 ] || return 1
    : > $BASE/BOOT_STOCK; sync
    [ -e $BASE/BOOT_STOCK ]
}
guard_off() { if [ -e $OLD/OUR_BOOT_STOCK ]; then rm -f $BASE/BOOT_STOCK; sync; rm -f $OLD/OUR_BOOT_STOCK; fi; }
drop_old() { rm -f $OLD/STATE; sync; rm -rf /userdata/klipper/update_old; sync; }   # STATE first: half a backup is none
drop_live() { rm -rf "/userdata/klipper/${1:?}"; }  # $1 = a unit (unit_ok)
exchange() {
    show "Exchanging files" "please wait" "DO NOT POWER OFF"
    drop_old
    mkdir -p $OLD/files || return 1
    : > $OLD/ADDED
    while read -r _u; do there $BASE/$_u || echo "$_u" >> $OLD/ADDED; done < $NEW/UNITS
    cp $NEW/UNITS $OLD/UNITS || return 1
    [ -f $NOW ] && cp $NOW $OLD/INSTALLED
    [ -e $BASE/COLD_FAILED ] && : > $OLD/COLD_FAILED
    sync                                # UNITS and ADDED are on the disk before STATE says so
    guard_on exchanging || return 1
    while read -r _u; do
        mkdir -p "$(dirname $OLD/files/$_u)" "$(dirname $BASE/$_u)" || return 1
        if there $BASE/$_u; then mv $BASE/$_u $OLD/files/$_u || return 1; fi
        mv $NEW/files/$_u $BASE/$_u || return 1
    done < $NEW/UNITS
    echo "$MD5 $VERSION" > $NOW
    sync
    echo "done" > $OLD/STATE; sync
    guard_off
}
# Back to the version before; every step can be repeated after a power cut:
# a part still in update_old goes back, one that was new is deleted, one
# that is neither was never exchanged (or is back already).
undo() {
    show "Going back" "please wait" "DO NOT POWER OFF"
    [ -s $OLD/UNITS ] || return 1       # never drop_old without having put it back
    guard_on undoing || return 1
    while read -r _u; do
        unit_ok "$_u" || return 1
        if there $OLD/files/$_u; then
            drop_live "$_u"
            mv $OLD/files/$_u $BASE/$_u || return 1
        elif grep -qxF "$_u" $OLD/ADDED; then
            drop_live "$_u"
        fi
    done < $OLD/UNITS
    if [ -f $OLD/INSTALLED ]; then cp $OLD/INSTALLED $NOW; else rm -f $NOW; fi
    # a cold start that failed with the newer version counts no more
    [ -e $OLD/COLD_FAILED ] || rm -f $BASE/COLD_FAILED
    drop_new
    sync
    guard_off
    drop_old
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
go_back() {
    stop_or_leave
    free_mounts $ROOT || finish "Still in use" "do it once more"
    undo && finish "The version before" "is back"
    finish "Going back failed" "do it once more"
}

: > $LOG
note "start, uptime $(cut -d' ' -f1 /proc/uptime)"
checks
STATE=$(cat $OLD/STATE 2>/dev/null)
case "$STATE" in
exchanging|undoing)
    screen_off
    ask "Last update broke off" "Touch: undo it" "Stick out: not now" || leave 1
    go_back ;;
esac
[ -x $ROOT/usr/bin/python3 ] && [ -f $BASE/boot.sh ] && [ -f $ROOT/stage/x1_boot.sh ] ||
    refuse "No installed Klipper" "to update"
# (cut off between the end of an exchange and guard_off)
[ "$STATE" = "done" ] && guard_off

MD5=$(val md5); SIZE=$(val size_kb); VERSION=$(val version)
if [ ! -f "$A" ] || { [ -n "$MD5" ] && [ "$MD5" = "$(cut -d' ' -f1 $NOW 2>/dev/null)" ]; }; then
    if [ "$STATE" = "done" ]; then
        B=$(cut -d' ' -f2- $OLD/INSTALLED 2>/dev/null)
        screen_off
        ask "Touch: go back to" "${B:-the version before}" "Stick out: cancel" || leave 1
        go_back
    fi
    [ -f "$A" ] || refuse "No update file" "on the stick"
    refuse "Already installed:" "$VERSION"
fi
[ "$(val board)" = 1X_r1 ] || refuse "Update is not" "for a 3DWOX 1X"
case "$SIZE" in ""|*[!0-9]*) refuse "Update info file" "not readable" ;; esac
[ ${#MD5} = 32 ] || refuse "Update info file" "not readable"
HAVE=$(df -k $BASE | tail -n 1 | awk '{ print $(NF-2) }')
[ "$HAVE" -ge $((SIZE + FREE_KB)) ] || refuse "Not enough room" "$(((SIZE + FREE_KB - HAVE) / 1024 + 1)) MB short"
screen_off
show "Checking the update" "please wait" ""
[ "$(md5sum < "$A" | cut -d' ' -f1)" = "$MD5" ] || refuse "Update is damaged" "(md5)"
ask "Touch: update to" "$VERSION" "Stick out: cancel" || leave 1
stop_or_leave
unpack
verify
selfcheck
if exchange; then
    drop_new; sync
    finish "Updated to" "$VERSION"
fi
note "exchange failed: undoing"
if [ -f $OLD/STATE ] && ! undo; then finish "Update failed" "do it once more"; fi
give_up "Update failed"
