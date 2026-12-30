#!/bin/sh
# 3DWOX 1X: take our system off the printer (docs/1x_install_plan.md,
# "Uninstall"). PC-tested only (test_remove_update_1x.sh); not run on a
# printer yet.
#
# Run by the printer's own /app/auto_update.sh from a USB stick:
#   _update_rodin_1x/unmistakable_klipper_remove_1x.she
# (packed by pack_usb.py --model 1x-remove). It must be the only
# unmistakable*.she on the stick, with no Sindoh update next to it.
#
# What it does, each step after a touch on the screen; taking the stick
# out is always the answer that changes less:
#   1. removes /etc/init.d/S99klipper, the only file of ours on Sindoh's
#      system: every start is then Sindoh's firmware. A running Klipper is
#      stopped first (never during a print).
#   2. a second touch: deletes /userdata/klipper (our system, its settings,
#      the SSH keys). Stick out: the files stay, unused.
#   3. if there are print files, a third touch deletes them too. Stick
#      out: they are kept in /userdata/klipper/gcodes.
# Then the printer restarts. Nothing else is written: no file of Sindoh's,
# no partition, no boot loader setting, no fuse; an SD card with our system
# is left as it is. Sindoh's UIManager, motion program and screen program
# are never started here; the restart does that, as at any power-on.
# Running it again is safe: it goes on with whatever is still there.
# It cannot see a print of Sindoh's own firmware: do not put the stick in
# during one.
exec > /dev/console 2>&1
BASE=/userdata/klipper
HOOK=/etc/init.d/S99klipper
STICK=${1:-/mnt/sda1/_update_rodin_1x}
ME=unmistakable_klipper_remove_1x.she       # gone = the stick was taken out
TITLE="== KLIPPER REMOVE =="
TAG=klipper_remove_1x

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

G=$BASE/root/home/klipper/printer_data/gcodes
# is there anything in our folder besides print files kept earlier?
more_than_prints() {
    for _f in $BASE/* $BASE/.[!.]*; do
        [ -e "$_f" ] || [ -L "$_f" ] || continue
        case "$_f" in $BASE/gcodes|$BASE/gcodes_[0-9]*) ;; *) return 0 ;; esac
    done
    return 1
}
has_prints() { [ -n "$(ls -A $G 2>/dev/null)$(ls -A $BASE/gcodes $BASE/gcodes_[0-9]* 2>/dev/null)" ]; }
# $1 = keep: all but the print files; those of the running system are moved
# to $BASE/gcodes (or gcodes_2 ... next to older ones)
wipe() {
    free_mounts $BASE || return 1
    # first of all: the install stick takes a root without boot.sh for the
    # rest of a deletion that broke off, never for a system to start
    rm -f /userdata/klipper/boot.sh; sync
    if [ "$1" = keep ]; then
        if [ -n "$(ls -A $G 2>/dev/null)" ]; then
            _t=$BASE/gcodes; _i=1
            while [ -e $_t ]; do _i=$((_i+1)); _t=$BASE/gcodes_$_i; done
            mv $G $_t || return 1
            sync
            note "print files kept in $_t"
        fi
        for _f in $BASE/* $BASE/.[!.]*; do
            _n=${_f##*/}
            case "$_n" in gcodes|gcodes_[0-9]*) ;; *) rm -rf "/userdata/klipper/${_n:?}" ;; esac
        done
        sync
        ! more_than_prints
    else
        rm -rf /userdata/klipper        # (never a variable: an empty one would be /)
        sync
        [ ! -e $BASE ]
    fi
}

: > $LOG
note "start, uptime $(cut -d' ' -f1 /proc/uptime)"
checks
# (an empty one: the power went while the install stick wrote it)
[ -s $HOOK ] && ! grep -q "$BASE/boot.sh" $HOOK && refuse "S99klipper is not" "the one we know"
if [ ! -e $HOOK ] && [ ! -e $BASE ]; then
    note "not installed: nothing to do"
    screen_off
    show "Klipper is not" "on this printer" "Nothing was changed"
    sleep 10
    leave 0
fi

screen_off
if [ -e $HOOK ]; then
    ask "Touch: remove Klipper" "back to Sindoh" "Stick out: cancel" || leave 1
fi
# the files, asked before Klipper is stopped only when that is all there is
if [ ! -e $HOOK ]; then
    if more_than_prints; then
        ask "Touch: delete all" "Klipper files" "Stick out: keep them" || leave 1
    else
        ask "Touch: delete the" "kept print files" "Stick out: keep them" || leave 1
        wipe all && finish "Print files deleted" "" || finish "Could not delete" "everything, try again"
    fi
fi
# (a print can have been started from the web page in the meantime)
idle || { show "Klipper is busy" "Nothing was changed" ""; sleep 5; leave 1; }
stop_ours
case $? in
1)  show "Cannot stop Klipper" "use POWER, SINDOH" "then try again"; sleep 10; leave 1 ;;
2)  hold_check; rm -f $HOOK             # what was asked for; the rest after the restart
    show "Heater check failed" "Restarting now" "Then once more"
    restart ;;
esac
if [ -e $HOOK ]; then
    hold_check; rm -f $HOOK; sync
    [ -e $HOOK ] && finish "Could not remove" "the start file"
    note "removed $HOOK"
    [ -e $BASE ] || finish "Klipper is removed" ""
    if more_than_prints; then
        ask "Now Sindoh's. Touch:" "delete all our files" "Stick out: keep them" ||
            finish "Sindoh is back" "our files are kept"
    fi
fi
KEEP=all
if has_prints; then
    ask "Touch: delete the" "print files too" "Stick out: keep them" || KEEP=keep
fi
show "Deleting our files" "please wait" "DO NOT POWER OFF"
if wipe $KEEP; then
    [ $KEEP = keep ] && finish "Klipper is removed" "print files are kept"
    finish "Klipper is removed" ""
fi
finish "Not all is deleted" "do it once more"
