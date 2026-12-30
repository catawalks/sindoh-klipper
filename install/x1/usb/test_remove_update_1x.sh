#!/bin/bash
# Run the 1X's removal and update scripts (unmistakable_klipper_remove_1x.sh,
# unmistakable_klipper_update_1x.sh) and the update archive builder
# (make_update_1x.py) on a PC, on a fake printer: the scripts' absolute
# paths are pointed into a work folder, and stand-ins take the place of what
# needs the printer (Sindoh's display.sh and tinydebug, mount, chroot,
# reboot, df, wget, kill, our x1_web.sh). Real: the scripts' own checks and
# order, tar, md5sum, every removal and exchange on real files. No program
# of Sindoh's is run, and nothing here has run on a printer.
#
#   bash test_remove_update_1x.sh [SHELL [TOOLS]]      Linux or WSL
#
# SHELL: what runs the scripts, default dash. TOOLS: a folder of BusyBox
# applet links the scripts find before the PC's tools; for the printer's
# kind of system: test_remove_update_1x.sh "/path/busybox ash" /path/links
#
# Answers to the questions on the screen come from a list per run: touch,
# pull (the stick is taken out), noise (keywait ended without a touch),
# busy (a touch, and a print is started meanwhile).
#
# test_install_1x.sh reads this file for its fake printer (LIB=1: nothing
# is run here then).
SHELL_UT=${1:-dash}; TOOLS=${2:+$2:}
HERE=$(cd "$(dirname "$0")" && pwd)
X1=$HERE/..
PORT=$HERE/../../..
T=$(mktemp -d)
trap 'rm -rf "${T:?}"' EXIT
export LC_ALL=C
RM=unmistakable_klipper_remove_1x
UP=unmistakable_klipper_update_1x
IN=unmistakable_klipper_install_1x
check() { if eval "$2"; then echo "ok    $1"; else echo "FAIL  $1"; fi; }

# ---- stand-in programs
mkdir -p $T/bin
for s in sync chown mknod; do printf '#!/bin/sh\necho "%s $*" >> $F/calls\n' $s > $T/bin/$s; done
# (pull_after = n: the stick is taken out during the nth wait)
cat > $T/bin/sleep <<'EOS'
#!/bin/sh
[ -f $F/pull_after ] || exit 0
n=$(($(cat $F/pull_after) - 1)); echo $n > $F/pull_after
[ $n -gt 0 ] && exit 0
rm $F/pull_after; mv $F/mnt/sda1 $F/mnt/out; mkdir $F/mnt/sda1
EOS
printf '#!/bin/sh\necho reboot >> $F/calls\n' > $T/bin/reboot
printf '#!/bin/sh\necho "Filesystem 1K-blocks Used Available Use%% Mounted"\necho "/dev/x 4000000 1 $(cat $F/free_kb) 1%% /userdata"\n' > $T/bin/df
printf '#!/bin/sh\n[ -f $F/moonraker.json ] || exit 1\ncat $F/moonraker.json\n' > $T/bin/wget
cat > $T/bin/mount <<'EOS'
#!/bin/sh
for a; do l=$a; done
echo "mount $*" >> $F/calls; echo "dev $l x rw 0 0" >> $F/proc/mounts
EOS
cat > $T/bin/umount <<'EOS'
#!/bin/sh
echo "umount $*" >> $F/calls
grep -qx "$1" $F/busy 2>/dev/null && exit 1
awk -v m="$1" '$2 != m' $F/proc/mounts > $F/m.new; cat $F/m.new > $F/proc/mounts
EOS
cat > $T/bin/chroot <<'EOS'
#!/bin/sh
R=$1; shift 3                       # ROOT /usr/bin/env -i
while case "$1" in *=*) true ;; *) false ;; esac; do shift; done
echo "chroot $*" | head -c 90 | tr '\n' ' ' >> $F/calls; echo >> $F/calls
case "$*" in
*/tar\ *) exec tar -xzf - -C $R/update_new ;;
*check.py*) shift 2; for a; do set -- "$@" "$R$a"; shift; done; exec python3 -B "$@" ;;
*KLIPPY_OK*) [ -e $F/klippy_bad ] && { echo "Traceback"; exit 1; }
    [ -d $R/update_new ] && R=$R/update_new/files/root
    : > $R/home/klipper/klipper/klippy/chelper/c_helper.so; echo KLIPPY_OK ;;
*MOONRAKER_OK*) [ -e $F/moonraker_bad ] && { echo "Traceback"; exit 1; }
    echo MOONRAKER_OK ;;
esac
exit 0
EOS
chmod 755 $T/bin/*
# put in front of the script under test. kill is a shell builtin, and no
# process of this PC may ever get one: it works on the fake /proc only.
cat > $T/front.sh <<'EOS'
kill() {
    s=TERM; case "$1" in -*) s=${1#-}; shift ;; esac
    for k; do
        [ -d $F/proc/$k ] || continue
        echo "kill -$s $k $(tr '\0' ' ' < $F/proc/$k/cmdline)" >> $F/calls
        case $s in STOP) echo "$k (x) T 1" > $F/proc/$k/stat ;; CONT) echo "$k (x) S 1" > $F/proc/$k/stat ;;
        *) mv $F/proc/$k $F/ended.$k ;; esac
    done
}
# CUT=n: the power goes at the nth exchange step; FAIL=n: that one fails
mv() {
    case "$*" in *update_old/files*|*update_new/files*)
        n=$(( $(cat $F/mv 2>/dev/null || echo 0) + 1 )); echo $n > $F/mv
        [ "$n" = "$CUT" ] && exit 99
        [ "$n" = "$FAIL" ] && return 1 ;;
    esac
    command mv "$@"
}
# CUTRM=n: the power goes in the middle of the nth deletion in our folder
rm() {
    case "$*" in *init.d/S99klipper) echo "delete start file" >> $F/calls ;; esac
    case "$*" in "-rf "*userdata/klipper*)
        n=$(( $(cat $F/rm 2>/dev/null || echo 0) + 1 )); echo $n > $F/rm
        [ "$n" = "$CUTRM" ] && { command rm -rf "${2:?}/stage" "${2:?}/boot.sh"; exit 99; } ;;
    esac
    command rm "$@"
}
EOS

proc() { mkdir -p $F/proc/$1; printf '%s\0' $2 > $F/proc/$1/cmdline; echo "$1 (x) S 1" > $F/proc/$1/stat; ln -sfn "${3:-/}" $F/proc/$1/root; }
stick() { rm -rf "${F:?}/mnt/sda1"; mkdir -p $D; : > $D/$1.she; }
# a fake printer: $1 = name. Stock is running, our system is installed.
printer() {
    F=$T/$1; export F; D=$F/mnt/sda1/_update_rodin_1x; B=$F/userdata/klipper
    mkdir -p $F/sys/kernel $F/proc $F/etc/init.d $F/app $F/tmp $F/dev $B/ssh $B/root/{proc,sys,dev,usr/bin,usr/local/bin,stage/fw,stage/bin,dp200,etc/dp200} \
        $B/root/home/klipper/{klipper/klippy/chelper,moonraker} $B/root/home/klipper/printer_data/{config,gcodes,logs}
    echo 1X_r1 > $F/sys/kernel/board_name; echo 2 > $F/sys/kernel/watchdog_reason
    echo "12.3 4" > $F/proc/uptime; echo 3000000 > $F/free_kb; : > $F/dev/event0
    for i in 0 1 2 3; do printf 'processor\t: %s\n' $i; done > $F/proc/cpuinfo
    printf 'rootfs / rootfs rw 0 0\n/dev/root / ext4 rw,relatime 0 0\n/dev/mmcblk0p6 %s ext4 rw 0 0\n' $F/userdata > $F/proc/mounts
    sed "s#/userdata#$F/userdata#" $X1/S99klipper > $F/etc/init.d/S99klipper
    echo "a Sindoh file" > $F/etc/init.d/S21watchdog
    # Sindoh's programs: any start is an error
    for p in UIManager appBrowser marvell_lspsdk_3dp_granite2-debug_stripped.elf powerkeyd; do
        printf '#!/bin/sh\necho "VENDOR STARTED %s" >> $F/calls\n' $p > $F/app/$p; done
    printf '#!/bin/sh\necho "$2 / $3 / $4" >> $F/screen\n' > $F/app/display.sh
    cat > $F/app/tinydebug <<'EOS'
#!/bin/sh
a=$(head -n 1 $F/answers); sed -i 1d $F/answers
echo "keywait ${a:-pull}" >> $F/screen
case "$a" in
touch) exit 0 ;;
busy) sed -i s/standby/printing/ $F/moonraker.json; exit 0 ;;
noise) exit 1 ;;
*) mv $F/mnt/sda1 $F/mnt/out; mkdir $F/mnt/sda1; exit 137 ;;
esac
EOS
    chmod 755 $F/app/*
    proc 100 $F/app/UIManager; proc 101 $F/app/appBrowser
    # our files
    echo "hook 1" > $B/boot.sh; echo key > $B/ssh/authorized_keys; : > $B/BOOT_COLD
    printf '#!/bin/sh\n' > $B/root/usr/bin/python3; chmod 755 $B/root/usr/bin/python3
    for f in x1_boot.sh x1_stage4.sh x1_printer.cfg printer.cfg fw/klipper_x1_io.bin bin/upctool; do echo "old $f" > $B/root/stage/$f; done
    echo "old screen" > $B/root/usr/local/bin/dp200_screen.py
    echo "old stale module" > $B/root/home/klipper/klipper/klippy/stale.py
    echo "owner's printer.cfg" > $B/root/home/klipper/printer_data/config/printer.cfg
    echo "owner's variables" > $B/root/home/klipper/printer_data/config/x1_variables.cfg
    echo "owner's network" > $B/root/etc/dp200/network.json
    echo "G28" > $B/root/home/klipper/printer_data/gcodes/part.gcode
    web $B/root
}
web() {     # the stand-in for x1_web.sh in root $1
    cat > $1/stage/x1_web.sh <<'EOS'
#!/bin/sh
echo "x1_web $* X1_ROOT=$X1_ROOT hook=$(ls $F/etc/init.d | grep -c S99)" >> $F/calls
[ "$1" = power ] || exit 0
for p in 200 201 202 203; do [ -d $F/proc/$p ] && mv $F/proc/$p $F/ended.$p; done
for m in dev/pts dev sys proc; do umount $X1_ROOT/$m; done
[ -e $F/hot ] && { echo "x1_power: HEATER CHECK FAILED - going on"; exit 0; }
echo "x1_stop: cores held, heater outputs off"
EOS
}
klipper_up() {  # our system is running, from root $1
    R=${1:-$B/root}
    for m in proc sys dev dev/pts; do echo "x $R/$m x rw 0 0" >> $F/proc/mounts; done
    proc 200 "/home/klipper/klippy-env/bin/python /home/klipper/klipper/klippy/klippy.py" $R
    proc 201 "python moonraker.py" $R; proc 202 "python3 /usr/local/bin/dp200_screen.py" $R
    proc 203 "sh $F/tmp/x1_power.sh powerd"; echo 203 > $F/tmp/x1_powerd.pid
    echo '{"result": {"status": {"print_stats": {"filename": "", "state": "standby"}, "idle_timeout": {"state": "Idle"}}}}' > $F/moonraker.json
}
# run script $1 with the answers that follow; RC, $F/calls, $F/screen
run() {
    s=$1; shift
    printf '%s\n' "$@" > $F/answers; : > $F/calls; : > $F/screen; rm -f $F/mv $F/rm; rm -rf "${F:?}/mnt/out"
    sed -e 's#/tmp/#@F@/tmp/#g' -e 's#/proc/#@F@/proc/#g' -e 's#/sys/kernel#@F@/sys/kernel#g' -e 's#/etc/init.d#@F@/etc/init.d#g' \
        -e 's#/userdata#@F@/userdata#g' -e 's#/app/#@F@/app/#g' -e 's#/dev/console#@F@/console#' -e 's#/dev/event0#@F@/dev/event0#' \
        -e 's#/updating_#@F@/updating_#g' $HERE/$s.sh > $F/s.sh
    # nothing of this PC may be in reach
    if sed 's/#.*//' $F/s.sh | grep -nE "(^|[^A-Za-z0-9_@}/.])/(userdata|etc/init|tmp/|proc/|sys/|app/|updating)"; then echo "FAIL  $s: a path is not in the work folder"; exit 1; fi
    { cat $T/front.sh $FRONT2; sed "s#@F@#$F#g" $F/s.sh; } > $F/tmp/$s.sh
    # (umask 0, as under mdev)
    (umask 0; CUT=$CUT FAIL=$FAIL CUTRM=$CUTRM PATH=$T/bin:$TOOLS$PATH exec $SHELL_UT $F/tmp/$s.sh $D) > $F/out 2>&1
    RC=$?
}
# every file of a folder: mode, name, link target, contents
list() { (cd "$1" && { find . \( -type f -o -type l \) -printf '%m %p %l\n' | sort; find . -type f -print0 | sort -z | xargs -0 -r md5sum; }); }
outside() { list $F/app; list $F/etc; list $F/sys; }          # Sindoh's side
rebooted() { grep -q '^reboot' $F/calls; }
no_vendor() { ! grep -q "VENDOR STARTED" $F/calls; }
same() { [ "$(list $B)" = "$BEFORE" ]; }
said() { grep -q "$1" $F/screen; }

# ==================== removal ====================
t_remove() {
    printer r_all; stick $RM; rm -f $F/etc/init.d/S99klipper; O=$(outside); sed "s#/userdata#$F/userdata#" $X1/S99klipper > $F/etc/init.d/S99klipper
    run $RM touch touch touch touch
    check "remove, stock running: hook and files gone, restart" "[ ! -e $F/etc/init.d/S99klipper ] && [ ! -e $B ] && rebooted && [ $RC = 0 ]"
    check "remove: nothing of Sindoh's changed or started" '[ "$(outside)" = "$O" ] && no_vendor'
    check "remove: three questions, files and prints each their own" '[ "$(grep -c "Touch" $F/screen)" = 3 ]'
    check "remove: Sindoh's screen only halted, never ended" 'grep -q "^kill -STOP 101" $F/calls && ! grep -q "^kill -\(TERM\|KILL\) 10[01]" $F/calls'
    proc 101 $F/app/appBrowser                  # (as after the restart)
    stick $RM; run $RM touch touch
    check "remove, run twice: nothing to do, no restart, Sindoh's screen goes on" "said 'Klipper is not' && ! rebooted && [ $RC = 0 ] && [ \"\$(awk '{print \$3}' $F/proc/101/stat)\" = S ]"

    printer r_cancel; stick $RM; BEFORE=$(list $B); run $RM noise pull
    check "remove, no real touch, then stick out: nothing changed" "same && [ -e $F/etc/init.d/S99klipper ] && ! rebooted && [ $RC = 1 ]"
    # Sindoh's file check wants a recovery boot when a file it has listed is gone
    printer r_fcheck; proc 110 "/bin/sh /app/recovery.check.sh --post-file-integrity all"; stick $RM; run $RM pull
    check "remove cancelled: Sindoh's file check goes on" "! grep -q 'kill -[A-Z]* 110' $F/calls && ! grep -q '^delete start file' $F/calls"
    stick $RM; run $RM touch touch touch
    check "remove, Sindoh's file check at work: halted before the start file is deleted" "[ ! -e $F/etc/init.d/S99klipper ] && grep -A1 'kill -STOP 110' $F/calls | grep -q '^delete start file'"
    printer r_steps; stick $RM; run $RM touch pull
    check "remove, stick out at the second question: hook gone, files kept, restart" "[ ! -e $F/etc/init.d/S99klipper ] && [ -f $B/boot.sh ] && rebooted && said 'our files are kept / Restarting'"
    stick $RM; run $RM touch pull
    check "remove, again: files gone, prints kept" "[ \"\$(cd $B && find . -type f)\" = ./gcodes/part.gcode ] && rebooted"
    stick $RM; BEFORE=$(list $B); run $RM pull
    check "remove, only kept prints, stick out: they stay" "same && ! rebooted"
    stick $RM; run $RM touch touch
    check "remove, only kept prints, touch: gone" "[ ! -e $B ] && rebooted"
    printer r_two; mkdir $B/gcodes; echo old > $B/gcodes/a; stick $RM; run $RM touch touch pull
    check "remove, prints kept twice: both there" "[ \"\$(cd $B && find . -type f | sort | tr '\n' ' ')\" = './gcodes/a ./gcodes_2/part.gcode ' ]"
}
t_more() {
    printer m_cut; stick $RM; CUTRM=2 run $RM touch touch pull
    check "remove, power cut while deleting: hook already gone, prints already safe" "[ $RC = 99 ] && [ ! -e $F/etc/init.d/S99klipper ] && [ -d $B/root ] && [ -f $B/gcodes/part.gcode ]"
    stick $RM; run $RM touch pull
    check "  and once more: the rest deleted, prints kept" "[ \"\$(cd $B && find . -type f)\" = ./gcodes/part.gcode ] && rebooted"
    check "  nothing of ours writable by everyone" "[ -z \"\$(find $B ! -type l -perm -002)\" ]"
    printer m_cut2; stick $RM; CUTRM=1 run $RM touch touch touch
    stick $RM; run $RM touch touch
    check "remove, power cut while deleting everything, then once more: all gone" "[ ! -e $B ] && rebooted"
    # the stick pulled and put back while one of the two is at work
    printer m_lock; stick $RM; BEFORE=$(list $B); proc 500 "sh /tmp/$UP.sh /mnt/sda1/x"; mkdir $F/tmp/klipper_stick_1x.lock; echo 500 > $F/tmp/klipper_stick_1x.lock/pid
    run $RM touch touch touch
    check "started again while one is at work: does nothing, leaves its lock" "same && [ $RC = 1 ] && [ ! -s $F/screen ] && ! rebooted && [ -e $F/tmp/klipper_stick_1x.lock/pid ]"
    proc 500 "sh something else"; run $RM pull
    check "a lock whose owner is gone does not stop it, and is removed at the end" "said 'keywait pull' && [ ! -e $F/tmp/klipper_stick_1x.lock ]"
    # refused at a cold power-on: nothing starts while the stick is in
    printer m_cold; : > $F/tmp/x1_cold; stick $RM; : > $D/update.she; BEFORE=$(list $B); echo 300 > $F/pull_after; run $RM
    check "refused at a cold power-on: the message stays until the stick is out, then a restart" "same && [ ! -e $F/pull_after ] && rebooted && said 'Other programs'"
    printer m_stock; stick $RM; : > $D/update.she; echo 300 > $F/pull_after; run $RM
    check "refused on a stock start: after 2 minutes Sindoh's start goes on" "[ -e $F/pull_after ] && ! rebooted && [ $RC = 1 ]"
}
t_running() {
    printer r_run; klipper_up; : > $F/tmp/x1_cold; stick $RM; run $RM touch touch pull
    check "remove, Klipper running and idle: stopped with the hook still in place, then removed" "grep -q '^x1_web power reboot dry X1_ROOT=$B/root hook=1' $F/calls && [ ! -e $F/etc/init.d/S99klipper ] && [ -f $B/gcodes/part.gcode ] && [ ! -e $B/root ] && rebooted"
    check "remove, Klipper running: its power helper ended before the stop" "[ \$(grep -n 'kill -TERM 203' $F/calls | cut -d: -f1) -lt \$(grep -n 'x1_web power' $F/calls | cut -d: -f1) ]"
    printer r_back; klipper_up; stick $RM; BEFORE=$(list $B); run $RM pull
    check "remove cancelled, Klipper running: goes on, our screen started again" "same && [ -d $F/proc/200 ] && grep -q '^x1_web screen X1_ROOT=$B/root' $F/calls && ! rebooted"
    for w in printing paused Printing; do
        printer r_$w; klipper_up; stick $RM; BEFORE=$(list $B)
        [ $w = Printing ] && sed -i 's/"Idle"/"Printing"/' $F/moonraker.json || sed -i "s/standby/$w/" $F/moonraker.json
        run $RM touch touch touch
        check "remove, Klipper $w: nothing done, nothing shown, the log says why" "same && [ $RC = 1 ] && [ ! -s $F/screen ] && ! grep -q '^kill' $F/calls && grep -q 'printing or busy' $D/klipper_remove_1x.log"
    done
    printer r_mute; klipper_up; rm -f $F/moonraker.json; stick $RM; BEFORE=$(list $B); run $RM touch touch
    check "remove, Klipper does not answer: nothing done" "same && [ $RC = 1 ] && [ ! -s $F/screen ]"
    printer r_late; klipper_up; stick $RM; BEFORE=$(list $B); run $RM busy touch touch
    check "remove, a print started during the question: nothing changed" "same && [ -e $F/etc/init.d/S99klipper ] && said 'Klipper is busy' && [ -d $F/proc/200 ] && ! rebooted"
}
t_running2() {
    printer r_hot; klipper_up; : > $F/hot; stick $RM; run $RM touch touch touch
    check "remove, heater check failed: hook out, restart at once, no more questions" "[ ! -e $F/etc/init.d/S99klipper ] && [ -d $B/root ] && rebooted && [ \$(grep -c keywait $F/screen) = 1 ]"
    printer r_mnt; klipper_up; echo $B/root/dev > $F/busy; stick $RM; run $RM touch touch touch
    check "remove, something stays mounted inside: no file deleted, said so" "[ -f $B/root/home/klipper/printer_data/gcodes/part.gcode ] && [ -f $B/boot.sh ] && said 'Not all is deleted' && rebooted"
    printer r_card; mkdir -p $F/tmp/sd/stage; web $F/tmp/sd; echo card > $F/tmp/sd/file; klipper_up $F/tmp/sd; stick $RM; C=$(list $F/tmp/sd); run $RM touch touch touch
    check "remove, Klipper running from the SD card: card unchanged" "[ ! -e $B ] && grep -q 'x1_web power reboot dry X1_ROOT=$F/tmp/sd' $F/calls && [ \"\$(list $F/tmp/sd)\" = \"\$C\" ]"
    printer r_wait; proc 300 "sh $B/boot.sh"; proc 301 "sh $B/root/stage/x1_boot.sh"; stick $RM; run $RM touch touch touch
    check "remove, our boot scripts still waiting: ended first" "grep -q 'kill -TERM 300' $F/calls && grep -q 'kill -TERM 301' $F/calls && [ ! -e $B ]"
    printer r_coldstick; : > $F/tmp/x1_cold; stick $RM; BEFORE=$(list $B); run $RM pull
    check "remove cancelled at a cold power-on nobody goes on with: restart" "same && rebooted"
    printer r_coldwait; : > $F/tmp/x1_cold; proc 300 "sh $B/boot.sh"; stick $RM; run $RM pull
    check "remove cancelled at a cold power-on with the starter waiting: no restart" "! rebooted && [ -d $F/proc/300 ]"
}
refused() { check "$SC refused: $1" "same && [ -e $F/etc/init.d/S99klipper ] && [ $RC != 0 ] && ! rebooted && ! grep -q 'keywait touch' $F/screen && no_vendor"; }
t_refuse() {        # $1 = script: every refusal both have
    SC=${1##*klipper_}; r() { printer x_${SC}_$1; stick $S; }; S=$1
    r board; echo H_r1 > $F/sys/kernel/board_name; BEFORE=$(list $B); run $S touch touch touch; refused "another board"
    r cpu; sed -i '3,4d' $F/proc/cpuinfo; BEFORE=$(list $B); run $S touch touch touch; refused "two processors (Sindoh's start would write fuses)"
    r ro; sed -i 's/ext4 rw,relatime/ext4 ro,relatime/' $F/proc/mounts; BEFORE=$(list $B); run $S touch touch touch; refused "read-only system"
    r rec; echo 1 > $F/sys/kernel/watchdog_reason; BEFORE=$(list $B); run $S touch touch touch; refused "recovery boot pending"
    r upd; : > $F/updating_usb; BEFORE=$(list $B); run $S touch touch touch; refused "Sindoh update unfinished"
    r she; : > $D/update.she; BEFORE=$(list $B); run $S touch touch touch; refused "Sindoh update on the stick"
    r two; : > $D/unmistakable_other.she; BEFORE=$(list $B); run $S touch touch touch; refused "a second program on the stick"
    r usb; echo "x $F/tmp/x1_usb/root ext3 rw 0 0" >> $F/proc/mounts; BEFORE=$(list $B); run $S touch touch touch; refused "running from our USB stick"
    r nomount; sed -i '/userdata/d' $F/proc/mounts; BEFORE=$(list $B); run $S touch touch touch; refused "/userdata not mounted"
    if [ $S = $RM ]; then
        r foreign; echo "someone else's" > $F/etc/init.d/S99klipper; BEFORE=$(list $B); run $S touch touch touch; refused "an S99klipper that is not ours"
        r link; mv $B $F/userdata/real; ln -s real $B; BEFORE=$(list $F/userdata/real); run $S touch touch touch
        check "remove refused: our folder is a link" "[ \"\$(list $F/userdata/real)\" = \"\$BEFORE\" ] && [ $RC = 1 ]"
    fi
}

# ==================== the archive ====================
# a small checkout: this one's files, and a Klipper repository of our own
build() {
    P=$T/port; K=$T/klipper; export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
    G="git -c user.name=t -c user.email=t@t.invalid -c init.defaultBranch=m"
    mkdir -p $K/klippy/chelper $K/klippy/extras $K/scripts $K/src
    echo "print('new klippy')" > $K/klippy/klippy.py; echo "int x;" > $K/klippy/chelper/a.c; echo "a = 1" > $K/klippy/extras/new.py
    echo req > $K/scripts/klippy-requirements.txt; echo 'print "old"' > $K/scripts/python2.py; echo c > $K/COPYING; echo r > $K/README.md; echo fw > $K/src/fw.c
    (cd $K && $G init -q && $G add . && $G commit -qm k) || return 1
    echo "a change in the checkout, not in the commit" >> $K/klippy/klippy.py
    python3 - $PORT $P <<'EOP'
import os, re, shutil, sys
port, out = sys.argv[1:]
src = open(port + '/install/x1/usb/make_update_1x.py').read()
ns = {'__file__': port + '/install/x1/usb/make_update_1x.py', '__name__': 'x'}
exec(compile(src, 'make_update_1x.py', 'exec'), ns)
for f in list(ns['FILES'].values()) + ['install/x1/usb/make_update_1x.py', 'install/x1/usb/check_stick_root.py']:
    os.makedirs(os.path.dirname(out + '/' + f), exist_ok=True)
    shutil.copyfile(port + '/' + f, out + '/' + f)
EOP
    mkdir -p $P/klipper; echo "COMMIT=$(git -C $K rev-parse HEAD)" > $P/klipper/FORK
    (cd $P && $G init -q && $G add . && $G commit -qm p) || return 1
    mkdir $T/fw; echo io > $T/fw/klipper_x1_io.bin; echo fm > $T/fw/klipper_x1_fm.bin
    { echo "fork $(git -C $K rev-parse HEAD)"; (cd $T/fw && md5sum klipper_x1_io.bin klipper_x1_fm.bin); } > $T/fw/SOURCE
    python3 -I $P/install/x1/usb/make_update_1x.py --klipper $K --fw $T/fw --out $T/upd > $T/build.out 2>&1
}
t_build() {
    A=$T/upd/x1_klipper_update.tar.gz
    check "archive built" "[ -s $A ] && grep -q '^md5='\$(md5sum < $A | cut -d' ' -f1) $T/upd/x1_klipper_update.info || { cat $T/build.out; false; }"
    check "archive: no printer_data, no ssh, only build of etc/dp200, no Klipper sources of the firmware" "! tar -tzf $A | grep -e printer_data -e /ssh -e klipper/src && [ \"\$(tar -tzf $A | grep etc/dp200)\" = files/root/etc/dp200/build ]"
    check "archive: Klipper from the commit, not from the changed checkout" "! tar -xzOf $A files/root/home/klipper/klipper/klippy/klippy.py | grep -q 'not in the commit'"
    check "archive: version of the commit in .version" "[ \"\$(tar -xzOf $A files/root/home/klipper/klipper/klippy/.version)\" = \$(git -C $T/klipper rev-parse --short HEAD) ]"
    cp -r $T/fw $T/fw2; sed -i '1s/.*/fork 0000/' $T/fw2/SOURCE
    check "builder refuses firmware of another commit" "! python3 -I $T/port/install/x1/usb/make_update_1x.py --klipper $T/klipper --fw $T/fw2 --out $T/upd2 > /dev/null 2>&1 && [ ! -e $T/upd2 ]"
    echo x >> $T/fw2/klipper_x1_io.bin; cp $T/fw/SOURCE $T/fw2/
    check "builder refuses firmware that does not match its md5" "! python3 -I $T/port/install/x1/usb/make_update_1x.py --klipper $T/klipper --fw $T/fw2 --out $T/upd2 > /dev/null 2>&1"
    check "what the scripts rely on is in ours: the dry stop, its two answers, the flags" "grep -q 'power reboot|poweroff|stock \[dry\]' $X1/x1_web.sh && grep -q 'HEATER CHECK FAILED' $X1/x1_web.sh && grep -q 'cores held, heater outputs off' $X1/x1_stop.sh && grep -q 'say \"starting Klipper\"' $X1/x1_boot.sh && grep -q 'BASE/BOOT_STOCK ' $X1/x1_hook.sh && grep -q 'COLD_MANUAL' $X1/x1_hook.sh"
    sh_part() { sed -n '/^# ==== shared:/,/^# ==== end of the shared part/p' $HERE/$1.sh; }
    check "the shared part is the same in all three scripts" "[ \"\$(sh_part $RM | wc -l)\" -gt 100 ] && [ \"\$(sh_part $RM)\" = \"\$(sh_part $UP)\" ] && [ \"\$(sh_part $RM)\" = \"\$(sh_part $IN)\" ]"
}
load() { stick $UP; cp $T/upd/x1_klipper_update.* $D/; }
# an archive with something wrong in it, but with the right outer md5:
# $1 = a command run in the unpacked archive ("remake": a new manifest too)
spoil() {
    load; mkdir $F/x; tar -xzf $D/x1_klipper_update.tar.gz -C $F/x
    (cd $F/x && eval "$1"; [ "$2" = remake ] && { (cd files && find . -type f | sort | xargs md5sum) > MANIFEST.md5; }; tar -czf $D/x1_klipper_update.tar.gz *)
    sed -i "s/^md5=.*/md5=$(md5sum < $D/x1_klipper_update.tar.gz | cut -d' ' -f1)/" $D/x1_klipper_update.info
}
V=$(date +%Y-%m-%d)

t_update() {
    printer u_ok; klipper_up; : > $B/root/stage/keep.log; BEFORE=$(list $B); OWN=$(list $B/root/home/klipper/printer_data; list $B/ssh; cat $B/root/etc/dp200/network.json); O=$(outside)
    load; run $UP touch touch
    check "update: done, restart" "said 'Updated to / $V' && rebooted && [ $RC = 0 ] && [ \"\$(cat $B/update_old/STATE)\" = done ]"
    check "update: Klipper stopped first" "grep -q '^x1_web power reboot dry' $F/calls && [ ! -e $F/proc/200 ]"
    check "update: the new files are in, a file the new version lacks is gone, others stay" "cmp -s $B/boot.sh $X1/x1_hook.sh && cmp -s $B/root/stage/x1_printer.cfg $T/port/klipper/config/x1/x1_printer.cfg && grep -q 'new klippy' $B/root/home/klipper/klipper/klippy/klippy.py && [ -f $B/root/home/klipper/klipper/klippy/chelper/c_helper.so ] && [ ! -e $B/root/home/klipper/klipper/klippy/stale.py ] && [ -e $B/root/stage/keep.log ] && [ \"\$(cat $B/root/stage/fw/klipper_x1_io.bin)\" = io ]"
    check "update: the owner's settings, prints, keys and network unchanged" '[ "$(list $B/root/home/klipper/printer_data; list $B/ssh; cat $B/root/etc/dp200/network.json)" = "$OWN" ]'
    check "update: Sindoh's side and our hook unchanged, no Sindoh program started" '[ "$(outside)" = "$O" ] && no_vendor'
    check "update: no leftovers (work folder, boot flag, mounts, lock)" "[ ! -e $B/root/update_new ] && [ ! -e $B/BOOT_STOCK ] && ! grep -q '$B/' $F/proc/mounts && [ ! -e $F/tmp/klipper_stick_1x.lock ]"
    check "update: nothing writable by everyone" "[ -z \"\$(find $B ! -type l -perm -002)\" ]"
    AFTER=$(list $B); load; run $UP pull
    check "same stick again, stick out: stays updated" "[ \"\$(list $B)\" = \"\$AFTER\" ] && said 'go back' && ! rebooted"
    : > $B/COLD_FAILED; load; run $UP touch touch
    check "same stick again, touch: every file as before the update" "same && said 'version before / is back' && rebooted"
    load; run $UP touch touch
    check "and updated once more" "! same && said 'Updated to'"
    stick $UP; run $UP touch touch
    check "stick without an archive: goes back too" "same && rebooted"
    stick $UP; run $UP touch touch
    check "stick without an archive, nothing to go back to: refused" "same && said 'No update file' && ! rebooted"

    printer u_twice; load; run $UP touch touch; echo "0123 older version" > $B/update_installed; BEFORE=$(list $B | grep -v ' ./update_old'); load; run $UP touch touch
    check "an update over an update: the earlier one's name is kept for the way back" "[ \"\$(cat $B/update_old/INSTALLED)\" = '0123 older version' ]"
    load; run $UP touch touch
    check "back over it: the question names it, the files are as before" "said 'Touch: go back to / older version' && same"
    printer u_stock; : > $B/BOOT_STOCK; load; run $UP touch touch
    check "update with BOOT_STOCK set by the owner: it stays" "[ -e $B/BOOT_STOCK ] && [ -s $B/update_installed ]"
}
helpers_no() {
    bad() { check "update refused: $1" "same && ! grep -q 'keywait touch' $F/screen && ! rebooted && [ $RC = 1 ]"; }
    undone() { check "update stopped by the check: $1" "same && said 'Nothing was changed' && rebooted && ! grep -q '$B/' $F/proc/mounts"; }
    n() { printer un_$1; BEFORE=$(list $B); }
}
t_update_no() {
    helpers_no
    n cancel; load; run $UP pull; check "update cancelled: nothing changed" "same && ! rebooted && [ $RC = 1 ]"
    n md5; load; printf x >> $D/x1_klipper_update.tar.gz; run $UP touch touch; bad "damaged archive"
    n room; load; echo 1048600 > $F/free_kb; run $UP touch touch; bad "not 1 GB left"; check "update refused: says how much is short" "said 'Not enough room / [0-9]* MB short'"
    n other; load; sed -i s/1X_r1/TOC/ $D/x1_klipper_update.info; run $UP touch touch; bad "archive for another model"
    n info; load; sed -i /size/d $D/x1_klipper_update.info; run $UP touch touch; bad "info file incomplete"
    n print; klipper_up; sed -i s/standby/printing/ $F/moonraker.json; load; run $UP touch touch; bad "Klipper printing"
    printer un_none; rm -f $B/root/usr/bin/python3; BEFORE=$(list $B); load; run $UP touch touch; bad "no installed system"
    n file; spoil "echo x >> files/boot.sh"; run $UP touch touch; undone "a file with another content"
    n more; spoil "echo x > files/root/stage/extra"; run $UP touch touch; undone "a file that is not in the list"
    n own; spoil "mkdir -p files/root/home/klipper/printer_data/config; echo x > files/root/home/klipper/printer_data/config/printer.cfg; echo root/home/klipper/printer_data/config/printer.cfg >> UNITS" remake; run $UP touch touch; undone "wants to replace the owner's printer.cfg"
    n dots; spoil "echo root/stage/../../../../etc >> UNITS"; run $UP touch touch; undone "a path out of our folder"
    n double; spoil "echo boot.sh >> UNITS"; run $UP touch touch; undone "a part named twice"
    n short; load; head -c 60000 $D/x1_klipper_update.tar.gz > $F/a; mv $F/a $D/x1_klipper_update.tar.gz; sed -i "s/^md5=.*/md5=$(md5sum < $D/x1_klipper_update.tar.gz | cut -d' ' -f1)/" $D/x1_klipper_update.info
    run $UP touch touch; undone "an archive that ends early"
    n whole; spoil "echo root/etc/dp200 >> UNITS"; run $UP touch touch; undone "wants the network settings"
}
t_update_no2() {
    helpers_no
    n link; spoil "ln -s /etc files/root/stage/l"; run $UP touch touch; undone "a link in it"
    n sh; spoil "echo 'if then' >> files/root/stage/x1_boot.sh" remake; run $UP touch touch; undone "a script with a syntax error"
    n py; spoil "echo 'def (' >> files/root/usr/local/bin/dp200_screen.py" remake; run $UP touch touch; undone "a Python file with a syntax error"
    n py2; spoil "echo 'def (' >> files/root/home/klipper/klipper/klippy/extras/new.py" remake; run $UP touch touch; undone "a Klipper module with a syntax error"
    n load; load; : > $F/klippy_bad; run $UP touch touch; undone "the new Klipper does not load"
    n hot; klipper_up; : > $F/hot; load; run $UP touch touch; check "update, heater check failed: restart at once, nothing changed" "same && rebooted && [ \$(grep -c keywait $F/screen) = 1 ]"
    n mv; load; FAIL=9 run $UP touch touch; check "an exchange step fails: undone by itself" "same && said 'Update failed' && rebooted"
}
t_cut() {       # $1 = the exchange step at which the power goes
    printer cut_$1; BEFORE=$(list $B); load; CUT=$1 run $UP touch touch
    check "power cut at exchange step $1: the next start is Sindoh's" "[ $RC = 99 ] && [ -e $B/BOOT_STOCK ] && [ \"\$(cat $B/update_old/STATE)\" = exchanging ]"
    load; run $UP pull
    check "  step $1: stick in, stick out: still Sindoh's" "[ -e $B/BOOT_STOCK ]"
    load; CUT=2 run $UP touch touch
    if [ $RC = 99 ]; then
        check "  step $1: power cut while going back too: still Sindoh's" "[ -e $B/BOOT_STOCK ] && [ \"\$(cat $B/update_old/STATE)\" = undoing ]"
        load; run $UP touch touch
    fi
    check "  step $1: stick in, touch: every file as before, our start again" "same && rebooted"
}

[ -n "$LIB" ] && return 0
build || { echo "FAIL  the archive for the tests"; cat $T/build.out; exit 1; }
N=$(( $(tar -xzOf $T/upd/x1_klipper_update.tar.gz UNITS | wc -l) + 5 ))
i=0
for t in t_build t_remove t_more t_running t_running2 "t_refuse $RM" "t_refuse $UP" t_update t_update_no t_update_no2 \
    "t_cut 1" "t_cut 2" "t_cut 3" "t_cut 4" "t_cut 15" "t_cut $N"; do
    i=$((i+1)); (trap - EXIT; s0=$SECONDS; $t; echo "$t $((SECONDS - s0)) s" >> $T/times) > $T/result.$(printf %02d $i) 2>&1 &
done
wait
cat $T/result.*
[ -n "$TIMES" ] && cat $T/times
echo "$(cat $T/result.* | grep -c '^ok') ok, $(cat $T/result.* | grep -vc '^ok') not ($SHELL_UT)"
if cat $T/result.* | grep -qv '^ok'; then echo FAILED; exit 1; fi
echo PASS
