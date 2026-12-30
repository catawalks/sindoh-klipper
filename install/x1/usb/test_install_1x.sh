#!/bin/bash
# Run the 1X's install script (unmistakable_klipper_install_1x.sh) and the
# builder of its archive (make_update_1x.py --root, check_stick_root.py) on a
# PC, on the fake printer of test_remove_update_1x.sh (read its head: what is
# real there and what is a stand-in). Nothing here has run on a printer.
#
#   bash test_install_1x.sh [SHELL [TOOLS]]      Linux or WSL
#   fakeroot bash test_install_1x.sh             looks at the owners too
#   BIG=DIR bash test_install_1x.sh ...          the same with a real archive
#       (DIR: x1_klipper_install.tar.gz and .info; only the runs that make
#       sense at that size, one after the other. BIGUPD=DIR: the real update
#       archive after it)
#
# A power cut: the script is killed at its nth step that changes the disk
# (a folder made or deleted, a rename, a chmod, a sync, the unpacking; a
# deletion and the unpacking are cut on the way), then what is in RAM goes. A
# cut deletion leaves the few files a look at the start files would find.
LIB=1
. "$(dirname "$0")/test_remove_update_1x.sh"

# ---- the power goes at step CUTAT
FRONT2=$T/front2.sh
cat > $FRONT2 <<'EOS'
off() { command kill -9 $$; exit 99; }
step() {
    n=$(( $(cat $F/step 2>/dev/null || echo 0) + 1 )); echo $n > $F/step; echo "$n $*" >> $F/steps
    [ "$n" = "$CUTAT" ]
}
mv() { step mv "$@" && off; command mv "$@"; }
chmod() { step chmod "$@" && off; command chmod "$@"; }
sync() { step sync && off; command sync; }
# FULL=n: the system disk is full after n characters of the start file (it is
# what a cat without a file name writes)
cat() {
    [ -n "$FULL" ] && [ $# = 0 ] && { command head -c $FULL; echo "cat: write error: No space left on device" >&2; return 1; }
    command cat "$@"
}
mkdir() { case "$*" in *userdata*) step mkdir "$@" && off ;; esac; command mkdir "$@"; }
rm() {
    case "$*" in *init.d/S99klipper) echo "delete start file" >> $F/calls ;; esac
    case "$*" in *userdata*|*init.d*)
        if step rm "$@"; then
            [ "$1" = -rf ] && find "${2:?}" -type f ! -name boot.sh ! -name x1_boot.sh ! -name 'python3*' | while read -r f; do command rm -f "${f:?}"; done
            off
        fi ;;
    esac
    command rm "$@"
}
tar() {
    if step tar; then head -c $(($(wc -c < "$2") / 2)) "$2" | command tar -xzf - -C $4 2>/dev/null; off; fi
    [ -e $F/pull_tar ] && { command mv $F/mnt/sda1 $F/mnt/out; command mkdir $F/mnt/sda1; }
    command tar "$@"
}
EOS
cat > $T/bin/sqlite3 <<'EOS'
#!/bin/sh
case "$2" in *CONF_ENGINE_PWM*) cat $F/offsets ;; *MachineTLI*) echo 3D1XAH ;; esac
EOS
chmod 755 $T/bin/sqlite3
H() { echo $F/etc/init.d/S99klipper; }
nohook() { rm -f "${F:?}/etc/init.d/S99klipper"; }
# a printer with Sindoh's firmware only
stock() {
    printer $1; rm -rf "${B:?}"; nohook; mkdir $F/app/nvram; echo db > $F/app/nvram/karas.db; echo "3|-5|0|10|0" > $F/offsets
    O=$(outside)
}
put() { stick $IN; cp $INST/x1_klipper_install.* $D/; }
# what is in RAM is gone, nobody has mounted anything
poweron() {
    rm -rf "${F:?}/tmp"; mkdir $F/tmp; grep -v " $B/" $F/proc/mounts > $F/m.new; cat $F/m.new > $F/proc/mounts; rm -f "${F:?}/step" "${F:?}/steps"
    rm -rf "${F:?}"/proc/[2-9][0-9][0-9]; proc 101 $F/app/appBrowser
}
install() { rm -f "${F:?}/step" "${F:?}/steps"; run $IN "$@" 2> /dev/null; }
hook_ok() { [ -x $(H) ] && [ "$(cat $(H))" = "$(sed "s#/userdata#$F/userdata#; s#/etc/init.d#$F/etc/init.d#" $X1/S99klipper)" ]; }
# as Sindoh made it: no start file, none of our files
clean() { [ ! -e $(H) ] && [ ! -L $(H) ] && [ ! -e $B ] && [ "$(outside)" = "$O" ]; }
sindoh() { [ ! -x $(H) ]; }         # what the next power-on starts (rcS: executable files only)
ours() { list $B; (cd $B && find . -type d -printf '%m %p\n' | sort); }
C=home/klipper/printer_data/config

# ==================== the root archive for the tests ====================
# $1 = archive, $2 = python that changes the entries E (name -> what)
rootfile() {
    python3 -I - "$1" "$2" <<'EOP'
import io, sys, tarfile
out, change = sys.argv[1:]
arm = b"\x7fELF" + bytes(14) + b"\x28\x00" + b"upctool"
sh = b"#!/bin/sh\n"
K = "home/klipper/"
E = {}
def f(name, data=b"x\n", mode=0o644, uid=0): E[name] = (data, mode, uid)
def l(name, to): E[name] = (to, None, 0)
for n in ("tar", "gcc", "python3.13", "env"): f("usr/bin/" + n, sh, 0o755)
l("usr/bin/python3", "python3.13"); l("bin", "usr/bin")
f("usr/bin/su", sh, 0o4755); f("usr/sbin/nginx", sh, 0o755); f("etc/passwd", b"klipper:x:1000:1000\n")
f("etc/shadow", b"root:*:1:0\nklipper:!:1:0\n")
for e in ("klippy-env", "moonraker-env"): f(K + e + "/bin/python", sh, 0o755, 1000)
f(K + "moonraker/moonraker/server.py", b"a = 1\n", uid=1000); f(K + "mainsail/index.html", uid=1000)
f("usr/share/a name (with) [odd] signs.txt"); f("usr/share/caf\u00e9.pem"); f("usr/bin/[", sh, 0o755)
f("usr/share/" + "long/" * 24 + "name.txt"); f("usr/share/empty", b"")
f("usr/share/packed-on-a-pc", uid=197609)
E["usr/share/hard"] = ("./etc/passwd", "hard", 0)
f("stage/bin/upctool", arm, 0o755, 197609)
# what must not come along
f("stage/x1_stage5a.cfg"); f("stage/x1_boot.sh", b"old\n"); f(K + "klipper/klippy/stale.py"); f(K + "klipper/.git/HEAD")
f(K + "printer_data/config/x1_macros.cfg"); f(K + "x1_sens.py"); f("usr/local/bin/dp200_screen.py", b"old\n")
f("usr/local/bin/dp200_screen.py.prev"); f("usr/local/bin/__pycache__/a.pyc"); f("etc/localtime"); f("lost+found/x")
f("dp200/old.sh"); f("var/log/syslog"); f("etc/resolv.conf"); f("tmp/x")
exec(change)
with tarfile.open(out, "w:gz") as t:
    for n, (d, mode, uid) in E.items():
        i = tarfile.TarInfo("./" + n)
        i.uid = i.gid = uid; i.uname = i.gname = "avahi"
        if mode is None: i.type, i.linkname = tarfile.SYMTYPE, d
        elif mode == "hard": i.type, i.linkname = tarfile.LNKTYPE, d
        elif mode == "fifo": i.type = tarfile.FIFOTYPE
        else: i.mode, i.size = mode, len(d)
        t.addfile(i, io.BytesIO(d) if isinstance(mode, int) else None)
EOP
}
MK="python3 -I $T/port/install/x1/usb/make_update_1x.py --klipper $T/klipper --fw $T/fw"
build_install() {
    rootfile $T/root.tar.gz "" && $MK --root $T/root.tar.gz --out $T/inst > $T/build2.out 2>&1
}
t_build_install() {
    check "the start file in the install script is install/x1/S99klipper" "[ \"\$(sed -n \"/<<'EOH'/,/^EOH/p\" $HERE/$IN.sh | sed '1d;\$d')\" = \"\$(cat $X1/S99klipper)\" ]"
    A=$T/inst/x1_klipper_install.tar.gz; tar -tzf $A > $T/names; tar --numeric-owner -tvzf $A > $T/long
    in_() { grep -qxF "files/root/$1" $T/names; }
    check "install archive built, info fits" "[ -s $A ] && grep -q \"^md5=\$(md5sum < $A | cut -d' ' -f1)\" $T/inst/x1_klipper_install.info && grep -qx 'links=2' $T/inst/x1_klipper_install.info"
    check "  only MANIFEST.md5, boot.sh and root in it" "[ \"\$(sed 's#files/\\([^/]*\\).*#files/\\1#' $T/names | sort -u | tr '\n' ' ')\" = 'MANIFEST.md5 files/boot.sh files/root ' ]"
    check "  nothing left of a system in use: old checkout, settings, test configs, logs, network, time zone" "! grep -E 'stage5|stale|/[.]git/|x1_sens|[.]prev|__pycache__|localtime|lost[+]found|old[.]sh|syslog|resolv|root/tmp/.|printer_data/config/.' $T/names"
    check "  our files are this checkout's, not the root's" "[ \"\$(tar -xzOf $A files/root/stage/x1_boot.sh | md5sum)\" = \"\$(tr -d '\r' < $X1/x1_boot.sh | md5sum)\" ] && ! tar -xzOf $A files/root/usr/local/bin/dp200_screen.py | grep -qx old"
    check "  the network scripts, Klipper with its version, both firmware files, upctool" "in_ dp200/dp200-wifi.sh && in_ dp200/dp200-wifi-action.sh && in_ dp200/dp200-netd.sh && in_ home/klipper/klipper/klippy/.version && in_ stage/fw/klipper_x1_io.bin && in_ stage/fw/klipper_x1_fm.bin && in_ stage/bin/upctool"
    check "  owners by number only; none of a PC; klipper's files are 1000's" "! grep -qE '197609|avahi' $T/long && grep -q ' 1000/1000 .*klippy/klippy.py' $T/long && ! tar -tvzf $A | grep -q avahi"
    check "  su keeps its setuid bit" "grep -q '^-rwsr-xr-x 0/0 .*usr/bin/su' $T/long"
    no() {      # $1 = what, $2 = change to the root, $3 = text of the refusal, $4... = more options
        w=$1; x=$3; d=$(mktemp -d $T/no.XXXXXX); rootfile $d/root.tgz "$2"; shift 3
        check "builder refuses: $w" "! $MK --root $d/root.tgz --out $d/o $* > $d/out 2>&1 && grep -q '$x' $d/out && [ -z \"\$(ls $d/o 2>/dev/null)\" ]"
        cat $d/out >> $T/no.out
    }
    M='must not leave'
    no "an SSH key file" 'f("etc/authorized_keys")' "$M"
    no "host keys" 'f("etc/ssh/ssh_host_rsa")' "$M"
    no "a key inside a text file" 'f("usr/local/etc/a.conf", b"-----BEGIN OPENSSH PRIVATE " + b"KEY-----\n")' "$M"
    no "a network name line" 'f("etc/a.conf", b"  ss" + b"id=\"somewhere\"\n")' "$M"
    no "the Wi-Fi settings file" 'f("etc/wpa_supplicant/wpa_supplicant.conf")' "$M"
    no "a hardware address" 'f("etc/a.conf", b"hw 02:11:22:aa:bb:cc\n")' "$M"
    no "a network name in a file without an ending" 'f("etc/network/interfaces", b"  ss" + b"id = x\n")' "$M"
    no "a key in a file with any name" 'f("home/klipper/notes", b"-----BEGIN OPENSSH PRIVATE " + b"KEY-----\n")' "$M"
    no "a host key of dropbear" 'f("etc/dropbear/dropbear_ecdsa_host_key", b"\0\1")' "$M"
    no "a serial number line" 'f("etc/a.txt", b"serial" + b"=X1\n")' "$M"
    no "a password in etc/shadow" 'f("etc/shadow", b"root:$6$aa:1:0\n")' "$M"
    no "a file with the name of a Sindoh program" 'f("usr/bin/UIManager")' "$M"
    no "a kernel module" 'f("lib/modules/upc_6270.ko")' "$M"
    no "Sindoh's database" 'f("usr/share/karas.db")' "$M"
    mkdir -p $T/vendor/app; head -c 300 /dev/urandom > $T/vendor/app/prog; cp $T/vendor/app/prog $T/prog
    no "a Sindoh file under another name (--stock)" "f('usr/bin/harmless', open('$T/prog', 'rb').read())" "the same file" --stock $T/vendor
    echo ABC-12345 > $T/private
    no "a private text in a binary file (--private)" 'f("usr/bin/harmless", b"\0\1ABC-12345\0")' "private text" --private $T/private
    check "  and names the place, not the text" "grep -q 'usr/bin/harmless' $T/no.out && ! grep -q 'ABC-12345' $T/no.out"
    no "a root without gcc" 'del E["usr/bin/gcc"]' "not a root of ours"
    no "a device or pipe" 'E["usr/x"] = (b"", "fifo", 0)' "neither a file"
    no "a path out of the root" 'f("../x")' "not a path"
    no "an upctool for a PC" 'f("stage/bin/upctool", b"\x7fELF" + bytes(14) + b"\x3e\x00")' "not an ARM program"
    check "builder refuses an install archive without firmware" "! python3 -I $T/port/install/x1/usb/make_update_1x.py --klipper $T/klipper --no-fw --root $T/root.tar.gz --out $T/nofw > /dev/null 2>&1 && [ ! -e $T/nofw ]"
    check "with --stock and --private and nothing to find: built" "$MK --root $T/root.tar.gz --stock $T/vendor --private $T/private --out $T/inst2 > /dev/null 2>&1 && [ -s $T/inst2/x1_klipper_install.info ]"
}

# ==================== install ====================
t_install() {
    stock i_ok; put; install touch touch; cp $F/steps $T/steps.ok
    check "install: done, restart" "said 'Klipper is installed' && rebooted && [ $RC = 0 ]"
    check "install: the start file is ours, word for word, and executable" "hook_ok && [ \$(stat -c %a $(H)) = 755 ]"
    check "install: the start file came last, executable only when written" "[ \$(grep -c 'chmod 755' $F/steps) = 1 ] && [ \$(grep -c . $F/steps) = \$(( \$(grep 'chmod 755' $F/steps | cut -d' ' -f1) + 2 )) ] && [ \"\$(tail -n 2 $F/steps | cut -d' ' -f2 | tr '\n' ' ')\" = 'sync sync ' ]"
    check "install: Klipper's hook, start scripts, Klipper, firmware, chelper are there" "cmp -s $B/boot.sh $X1/x1_hook.sh && cmp -s $B/root/stage/x1_boot.sh $X1/x1_boot.sh && [ -s $B/root/home/klipper/klipper/klippy/klippy.py ] && [ -f $B/root/home/klipper/klipper/klippy/chelper/c_helper.so ] && [ -s $B/root/stage/fw/klipper_x1_io.bin ] && [ -x $B/root/usr/bin/python3 ]"
    check "install: this printer's motor currents; no printer.cfg (the first start puts it)" "grep -q 'MOTOR_PWM_X2OFFSET 3' $B/root/$C/x1_machine.cfg && grep -q 'MOTOR_PWM_YOFFSET -5' $B/root/$C/x1_machine.cfg && [ ! -e $B/root/$C/printer.cfg ]"
    check "install: cold start on, no other flag, no SSH" "[ \"\$(ls -A $B | tr '\n' ' ')\" = 'BOOT_COLD boot.sh root update_installed ' ]"
    mv $(H) $F/hook
    check "install: nothing else of Sindoh's changed, none of its programs started" '[ "$(outside)" = "$O" ] && no_vendor'; mv $F/hook $(H)
    check "install: nothing of ours writable by everyone except tmp folders" "[ -z \"\$(find $B ! -type l -perm -002 ! -perm -1000)\" ]"
    check "install: no mount, no lock left; the log is on the stick" "! grep -q '$B/' $F/proc/mounts && [ ! -e $F/tmp/klipper_stick_1x.lock ] && [ -s $D/klipper_install_1x.log ]"
    check "install: Sindoh's screen only halted" "grep -q '^kill -STOP 101' $F/calls && ! grep -q '^kill -\(TERM\|KILL\) 10[01]' $F/calls"
    [ "$(id -u)" = 0 ] && check "install: owners and setuid as in the archive (needs fakeroot)" "[ \$(stat -c %u:%g:%a $B/root/usr/bin/su) = 0:0:4755 ] && [ \$(stat -c %u $B/root/home/klipper/klipper/klippy/klippy.py) = 1000 ] && [ \$(stat -c %u $B/root/stage/x1_boot.sh) = 0 ]"
    [ -n "$BIG" ] && return
    BEFORE=$(ours); proc 101 $F/app/appBrowser; put; run $IN touch touch
    check "the same stick again: refused, points to the update stick" "said 'Already installed: / use the update stick' && [ \"\$(ours)\" = \"\$BEFORE\" ] && hook_ok && ! rebooted && ! said 'keywait'"
    rm "${B:?}/root/usr/bin/python3"; run $IN touch touch
    check "started by us but not whole: refused, uninstall first" "said 'Installed in part: / uninstall it first' && ! rebooted && hook_ok"
}
t_install2() {
    stock i_cancel; put; install noise pull
    check "cancelled (no real touch, then stick out): nothing changed" "clean && ! rebooted && [ $RC = 1 ] && [ \"\$(awk '{print \$3}' $F/proc/101/stat)\" = S ]"
    stock i_noval; echo "3|900|0|0|0" > $F/offsets; put; install touch
    check "no usable motor values: installed, defaults stay" "hook_ok && said 'is installed' && [ ! -e $B/root/$C/x1_machine.cfg ] && [ -z \"\$(find $B -name '*.new')\" ]"
    stock i_nodb; rm "${F:?}/app/nvram/karas.db"; put; install touch
    check "no database: installed, defaults stay" "hook_ok && [ ! -e $B/root/$C/x1_machine.cfg ]"
    stock i_out; put; : > $F/pull_tar; install touch
    check "stick taken out while unpacking: cleaned up, restart" "clean && rebooted"
    # the hotplug script starts it once more while it is at work
    stock i_lock; put; proc 500 "sh /tmp/$IN.sh /mnt/sda1/x"; mkdir $F/tmp/klipper_stick_1x.lock; echo 500 > $F/tmp/klipper_stick_1x.lock/pid; install touch
    check "stick put back while one is at work: does nothing, leaves its lock" "clean && [ $RC = 1 ] && [ ! -s $F/screen ] && ! rebooted && [ -e $F/tmp/klipper_stick_1x.lock/pid ]"
    proc 500 "sh /tmp/$UP.sh /mnt/sda1/x"; install touch
    check "  the same while the update script is at work" "clean && [ $RC = 1 ] && [ ! -s $F/screen ]"
    rm -rf "${F:?}/proc/500"; install touch
    check "  its owner is gone (killed): installs, lock removed" "hook_ok && [ ! -e $F/tmp/klipper_stick_1x.lock ]"
}
t_run_first() {     # our system, started by hand from an SD card
    card() { stock f_$1; mkdir -p $F/tmp/sd/stage; web $F/tmp/sd; klipper_up $F/tmp/sd; put; }
    card idle; install touch touch
    check "Klipper from the SD card, idle: stopped first, then installed" "grep -q 'x1_web power reboot dry X1_ROOT=$F/tmp/sd' $F/calls && hook_ok && [ ! -e $F/proc/200 ]"
    card print; sed -i s/standby/printing/ $F/moonraker.json; install touch touch
    check "  printing: nothing done, nothing shown" "clean && [ $RC = 1 ] && [ ! -s $F/screen ] && [ -d $F/proc/200 ] && ! rebooted"
    card late; install busy
    check "  a print started during the question: nothing changed" "clean && said 'Klipper is busy' && [ -d $F/proc/200 ] && ! rebooted"
    card hot; : > $F/hot; install touch
    check "  heater check failed: restart at once, nothing written" "clean && rebooted && said 'Heater check failed'"
}
t_no() {
    n() { stock n_$1; put; }
    no() { install touch touch; check "install refused: $1" "clean && said '$2' && ! said 'keywait touch' && ! rebooted && [ $RC = 1 ] && no_vendor"; }
    n board; echo TOC > $F/sys/kernel/board_name; O=$(outside); install touch touch
    check "install refused: another board (nothing on the screen)" "clean && [ $RC = 1 ] && [ ! -s $F/screen ] && ! rebooted"
    n cpu; sed -i '3,4d' $F/proc/cpuinfo; no "two processors (Sindoh's start would write fuses)" "Not 4 processors"
    n ro; sed -i 's/ext4 rw,relatime/ext4 ro,relatime/' $F/proc/mounts; no "read-only system" "System is read-only"
    n rec; echo 1 > $F/sys/kernel/watchdog_reason; O=$(outside); no "recovery boot pending" "Recovery is pending"
    n upd; : > $F/updating_usb; no "Sindoh update unfinished" "Sindoh update"
    n she; : > $D/update.she; no "Sindoh update on the stick" "Other programs"
    n two; : > $D/$UP.she; no "our update script on the same stick" "Other programs"
    n nomount; sed -i '/userdata/d' $F/proc/mounts; no "/userdata not mounted" "No .*userdata"
    n none; rm "${D:?}/x1_klipper_install.tar.gz"; no "no archive on the stick" "No install file"
    n md5; printf x >> $D/x1_klipper_install.tar.gz; no "damaged archive" "Install file damaged"
    n other; sed -i s/1X_r1/TOC/ $D/x1_klipper_install.info; no "archive for another model" "not / for a 3DWOX 1X"
    for k in size_kb links md5; do n i$k; sed -i /^$k=/d $D/x1_klipper_install.info; no "info file without $k" "Install info file"; done
    S=$(sed -n s/^size_kb=//p $INST/x1_klipper_install.info)
    n room; echo $((S + 1048575)) > $F/free_kb; no "1 KB less than the system and 1 GB" "Not enough room / 1 MB short"
    n room2; echo $((S + 1048576)) > $F/free_kb; install touch; check "  just enough room: installed" "hook_ok"
    n room3; mkdir -p $B/install_new; head -c 2000000 /dev/zero > $B/install_new/x; echo $((S + 1048576 - 1900)) > $F/free_kb; install touch
    check "  what a broken-off install left behind counts as room" "hook_ok && [ ! -e $B/install_new ]"
}
t_no2() {
    n() { stock o_$1; put; }
    n foreign; echo "someone else's" > $(H); chmod 755 $(H); O=$(outside); install touch touch
    check "install refused: an S99klipper that is not ours" "[ ! -e $B ] && [ \"\$(outside)\" = \"\$O\" ] && said 'S99klipper is not' && ! rebooted"
    n hlink; ln -s S21watchdog $(H); O=$(outside); install touch touch
    check "install refused: S99klipper is a link" "[ ! -e $B ] && [ \"\$(outside)\" = \"\$O\" ] && said 'S99klipper is not'"
    n blink; mkdir $F/userdata/real; ln -s real $B; install touch touch
    check "install refused: our folder is a link" "[ -z \"\$(ls -A $F/userdata/real)\" ] && said 'is not a folder' && sindoh"
    n part; mkdir -p $B/root/home/klipper; echo mine > $B/root/home/klipper/x; BEFORE=$(list $B); install touch touch
    check "install refused: part of an old system, not touched" "same && sindoh && said 'Part of an old one' && ! rebooted"
}
# an archive with a right md5 and something wrong in it
bad() {     # $1 name, $2 what, $3 command in the unpacked archive, $4 remake, $5 text
    stock b_$1; put; mkdir $F/x; tar -xzf $D/x1_klipper_install.tar.gz -C $F/x
    (cd $F/x && eval "$3"; [ "$4" = remake ] && { (cd files && find . -type f -print0 | xargs -0 md5sum | sort) > MANIFEST.md5; }; tar -czf $D/x1_klipper_install.tar.gz *)
    [ "$1" = short ] && { head -c 60000 $D/x1_klipper_install.tar.gz > $F/a; mv $F/a $D/x1_klipper_install.tar.gz; }
    sed -i "s/^md5=.*/md5=$(md5sum < $D/x1_klipper_install.tar.gz | cut -d' ' -f1)/" $D/x1_klipper_install.info
    [ "$1" = klippy ] && : > $F/klippy_bad; [ "$1" = moon ] && : > $F/moonraker_bad
    [ "$1" = busy ] && echo $B/install_new/files/root/dev > $F/busy
    install touch touch
    [ "$1" = busy ] && return
    if [ "$1" = good ]; then check "  (the same way of packing with nothing wrong: installed)" "hook_ok"; return; fi
    check "install stopped by the check: $2" "clean && said '$5 / Nothing was changed' && rebooted && no_vendor && ! grep -q '$B/' $F/proc/mounts"
}
t_bad() {
    bad good "" "" remake
    bad file "a file with another content" "echo x >> files/boot.sh" "" "Files are damaged"
    bad more "a file that is not in the list" "echo x > files/root/stage/extra" "" "Files are damaged"
    bad less "a file is missing" "rm files/root/usr/share/empty" "" "Files are damaged"
    bad link "a link is missing" "rm files/root/bin" "" "Links are missing"
    bad link2 "a link more" "ln -s /etc files/root/l" "" "Links are missing"
    bad top "something next to root" "echo x > files/x" remake "Not our archive"
}
t_bad2() {
    bad pipe "a pipe in it" "mkfifo files/root/p" "" "Not our archive"
    bad short "an archive that ends early" "" "" "Unpacking failed"
    bad sh "a script with a syntax error" "echo 'if then' >> files/root/stage/x1_boot.sh" remake "A script is damaged"
    bad klippy "Klipper does not load" "" "" "New code not usable"
    bad moon "Moonraker does not load" "" "" "New code not usable"
    bad busy
    check "something stays mounted in the new folder: not deleted, not started, restart" "[ -d $B/install_new ] && [ ! -e $B/root ] && [ ! -e $(H) ] && rebooted"
}
# ---- install, then the other two sticks
t_then() {
    stock t_upd; put; install touch; L1=$(list $B | grep -v ' ./update_'); poweron; load; run $UP touch touch
    check "install, then the update stick: updated" "said 'Updated to' && rebooted && hook_ok && [ \"\$(cat $B/update_old/STATE)\" = done ]"
    load; run $UP touch touch
    check "  and back to the installed version" "said 'version before / is back' && [ \"\$(list $B | grep -v ' ./update_')\" = \"\$L1\" ]"
    stick $RM; run $RM touch touch touch
    check "  then the uninstall stick: as Sindoh made it" "clean && rebooted"
    stock t_rm; put; install touch; poweron; stick $RM; run $RM touch touch touch
    check "install, then the uninstall stick: as Sindoh made it" "clean && rebooted && no_vendor"
    poweron; put; install touch; check "  and installed once more" "hook_ok && said 'is installed'"
}
t_then2() {
    stock t_keep; put; install touch; poweron; echo "my own" > $B/root/$C/printer.cfg; echo G1 > $B/root/home/klipper/printer_data/gcodes/a.gcode; : > $B/BOOT_STOCK; mkdir $B/ssh; echo k > $B/ssh/authorized_keys
    BEFORE=$(list $B); stick $RM; run $RM touch pull
    check "our files kept by the uninstall stick" "same && sindoh"
    poweron; put; install pull
    check "  install stick, stick out: nothing changed" "same && sindoh && said 'Klipper is here, off'"
    stick $IN; install touch touch
    check "  install stick (no archive needed), touch: only the start file comes back, every setting stays" "same && hook_ok && rebooted && said 'Klipper is on, but / BOOT_STOCK is set'"
    nohook; mkdir $B/update_old; echo exchanging > $B/update_old/STATE; put; BEFORE=$(list $B); install touch
    check "  with an update that broke off: refused" "same && sindoh && said 'Last update broke off'"

    stock t_prints; put; install touch; poweron; echo G1 > $B/root/home/klipper/printer_data/gcodes/a.gcode; stick $RM; run $RM touch touch pull
    mkdir $B/gcodes_2; echo G2 > $B/gcodes_2/b.gcode; mkdir $B/ssh; echo k > $B/ssh/authorized_keys; poweron; put; install touch
    check "only the print files kept, then installed: they are in the folders kept, kept_2" "hook_ok && [ \"\$(cd $B/root/home/klipper/printer_data/gcodes && find . -type f | sort | tr '\n' ' ')\" = './kept/a.gcode ./kept_2/b.gcode ' ] && [ ! -e $B/gcodes ] && [ ! -e $B/gcodes_2 ]"
    check "  a key put there before the install stays" "[ \"\$(cat $B/ssh/authorized_keys)\" = k ]"
    # Sindoh's own update replaces the system: the start file is gone, our files are not
    nohook; poweron; BEFORE=$(list $B); stick $IN; install touch
    check "after a Sindoh update: the start file comes back" "same && hook_ok"
}
# the uninstall cut off at its step $1: never taken for a whole system
t_rmcut() {
    stock t_rmcut$1; put; install touch; poweron; W=$(list $B); stick $RM
    CUTAT=$1; export CUTAT; run $RM touch touch touch 2> /dev/null; unset CUTAT; S=$(tail -n 1 $F/steps | sed "s#$F##g" | cut -c1-60); poweron
    if ! sindoh; then check "uninstall cut off at step $S: nothing gone yet" "hook_ok && [ \"\$(list $B)\" = \"\$W\" ]"; return; fi
    [ -e $B ] || { check "uninstall cut off at step $S: all gone" "clean"; return; }
    N=$(list $B); put; BEFORE=$N; install touch touch
    check "uninstall cut off at step $S, then the install stick: whole or refused" "if hook_ok; then [ \"\$(list $B)\" = \"\$W\" ] || said 'is installed' && [ -f $B/boot.sh ] && [ \"\$(list $B/root)\" = \"\$(echo \"\$W\" | sed -n 's# ./root/# ./#p')\" ]; else same && said 'Part of an old one'; fi"
}
# ---- the start file cut off while it was written
t_hook() {
    for n in 0 40 700; do
        stock h_full$n; put; FULL=$n; export FULL; install touch touch; unset FULL
        check "system disk full after $n characters of the start file: none left behind, the next start is Sindoh's" "[ ! -e $(H) ] && [ \"\$(outside)\" = \"\$O\" ] && said 'Could not write / the start file' && rebooted && [ -f $B/boot.sh ]"
        poweron; BEFORE=$(list $B); put; install touch; check "  the same stick with room again: start file whole, the rest as it was" "hook_ok && same"
    done
    # Sindoh's file check runs (it wants a recovery boot when a file it has listed is gone)
    stock h_fcheck; put; install touch; poweron; chmod 644 $(H); proc 110 "/bin/sh /app/recovery.check.sh --post-file-integrity all"; put; install touch
    check "Sindoh's file check at work: halted before the old start file is deleted" "hook_ok && grep -A9 'kill -STOP 110' $F/calls | grep -q '^delete start file'"
    for w in empty noexec; do
        stock h_$w; put; install touch; poweron; BEFORE=$(list $B)
        [ $w = empty ] && : > $(H); chmod 644 $(H)
        check "start file $w after a power cut: the next start is Sindoh's" "sindoh"
        put; install touch; check "  the same stick: start file whole, the rest as it was" "hook_ok && same"
        poweron; [ $w = empty ] && : > $(H); chmod 644 $(H); stick $RM; run $RM touch touch touch
        check "  or the uninstall stick: as Sindoh made it" "clean"
    done
}
# ---- power cuts: $1 = the step
t_cut_install() {
    stock c_$1; mkdir -p $B/gcodes; echo G1 > $B/gcodes/a.gcode; put; CUTAT=$1; export CUTAT; install touch; unset CUTAT
    S=$(tail -n 1 $F/steps | sed "s#$F##g" | cut -c1-70); poweron
    check "power cut at step $S" "[ $RC = 137 ]"
    if sindoh; then check "  $1: the next start is Sindoh's, nothing of its files changed" "[ \"\$(outside | grep -v S99klipper)\" = \"\$O\" ]"
    else check "  $1: the start file is on: everything is there" "hook_ok && [ \"\$(ours)\" = \"\$(cat $T/final)\" ]"; fi
    check "  $1: the print files from before are safe" "[ \$(find $B -name a.gcode | wc -l) = 1 ]"
    cp -a $B $F/copy; cp -a $(H) $F/copy.hook 2>/dev/null
    put; install touch
    check "  $1: second try: as an install without a cut" "hook_ok && [ \"\$(ours)\" = \"\$(cat $T/final)\" ]"
    rm -rf "${B:?}"; nohook; cp -a $F/copy $B; [ -e $F/copy.hook ] && mv $F/copy.hook $(H); poweron
    stick $RM; run $RM touch touch touch; [ -e $B ] && { stick $RM; run $RM touch touch; }
    check "  $1: or the uninstall stick: as Sindoh made it" "clean"
}
t_big() {
    stock b_cut; put; CUTAT=$(sed -n 's/ tar$//p' $T/steps.ok); export CUTAT; install touch; unset CUTAT; poweron
    check "real archive, power cut while unpacking: Sindoh's" "[ $RC = 137 ] && sindoh && [ -d $B/install_new ] && [ ! -e $B/root ]"
    put; install touch; check "  second try: installed, as without a cut" "hook_ok && [ \"\$(ours)\" = \"\$(B=$T/i_ok/userdata/klipper; ours)\" ]"
    if [ -n "$BIGUPD" ]; then
        poweron; stick $UP; cp $BIGUPD/x1_klipper_update.* $D/; run $UP touch touch
        check "  then the real update archive" "said 'Updated to' && [ \"\$(cat $B/update_old/STATE)\" = done ]"
    fi
    stick $RM; run $RM touch touch touch; check "  then uninstalled: as Sindoh made it" "clean"
}

build && build_install || { echo "FAIL  the archives for the tests"; cat $T/build.out $T/build2.out; exit 1; }
INST=$T/inst
if [ -n "$BIG" ]; then
    INST=$(cd "$BIG" && pwd)
    { t_install; t_big; } > $T/result.1 2>&1
else
    # an install and an uninstall without a cut, to compare with
    stock c_ref; mkdir -p $B/gcodes; echo G1 > $B/gcodes/a.gcode; put; install touch; hook_ok || { echo "FAIL  the plain install"; cat $F/out $F/console; exit 1; }
    ours > $T/final; N1=$(cat $F/step); poweron; stick $RM; run $RM touch touch touch; N2=$(cat $F/step)
    i=0
    for t in t_build_install t_install t_install2 t_run_first t_no t_no2 t_bad t_bad2 t_then t_then2 t_hook \
        $(seq -f 't_cut_install:%g' 1 $N1) $(seq -f 't_rmcut:%g' 1 $N2); do
        i=$((i+1)); (trap - EXIT; s0=$SECONDS; ${t%:*} ${t#*:}; echo "$t $((SECONDS - s0)) s" >> $T/times) > $T/result.$(printf %03d $i) 2>&1 &
        while [ $(jobs -rp | wc -l) -ge 8 ]; do wait -n; done
    done
    wait
fi
cat $T/result.*
[ -n "$TIMES" ] && cat $T/times
echo "$(cat $T/result.* | grep -c '^ok') ok, $(cat $T/result.* | grep -vc '^ok') not ($SHELL_UT)"
if cat $T/result.* | grep -qv '^ok'; then echo FAILED; exit 1; fi
echo PASS
