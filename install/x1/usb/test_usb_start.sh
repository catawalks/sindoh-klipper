#!/bin/bash
# Run the 6270 start script (unmistakable_klipper_usb.sh) on a PC against a
# built stick image, with stand-ins for the printer: a fake /sys, /proc and
# /dev under a work folder, and stub programs for what needs a kernel
# (mount, mknod, fdisk, chown, nc, ps). Real: dd, the label and table
# reads, the arithmetic of the grow step, e2fsck and resize2fs on the copy
# of partition 4, the printer folder, the choice between the two systems.
#
#   bash test_usb_start.sh OUT.img
#
# The "stick" is a copy of the image made 1 GB longer, so the first start
# must stretch partition 4 and grow its file system. Cases: a 1X, a 2X
# (board TOC), a 7X with and without KLIPPER_FULL.txt, an unknown board, a
# second call in the same power cycle; two systems on the stick (the newer
# one, a new one that is counted, given up after three starts and the older
# started, one that is cut off), the system's own start script. Needs: od, dd, e2fsprogs
# (e2fsck, resize2fs, dumpe2fs, debugfs), truncate. About 2 GB of disk.
IMG=${1:?usage: test_usb_start.sh OUT.img}
HERE=$(cd "$(dirname "$0")" && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
export PATH=/usr/sbin:/sbin:$PATH
fail=0
check() { if eval "$2"; then echo "ok    $1"; else echo "FAIL  $1"; fail=1; fi; }

mkdir -p $T/bin
# ---- stub programs (first in PATH)
cat > $T/bin/hexdump <<'EOF'
#!/bin/sh
# the two forms the script uses: -v -e '1/4 "%u"' and -v -e '2/1 "%02x"'
case "$3" in
*%u*) od -An -tu4 | tr -d ' \n' ;;
*) od -An -tx1 | tr -d ' \n' ;;
esac
EOF
cat > $T/bin/mknod <<'EOF'
#!/bin/sh
# mknod NODE b MAJOR MINOR: the "device" is a copy of that partition of the stick
n=$4
s=$(cat $F/sys/block/sda/sda$n/start); z=$(cat $F/sys/block/sda/sda$n/size)
if [ "$n" != 4 ]; then : > "$1"; dd if=$F/dev/sda of="$1" bs=1M skip=$((s / 2048)) count=4 status=none
else dd if=$F/dev/sda of="$1" bs=1M skip=$((s / 2048)) count=$((z / 2048)) status=none; fi
echo "mknod $*" >> $F/calls
EOF
cat > $T/bin/fdisk <<'EOF'
#!/bin/sh
# "w": the kernel reads the table again: partition 4's size from the table
cat > /dev/null
od -An -tu4 -j506 -N4 "$1" | tr -d ' ' > $F/sys/block/sda/sda4/size
echo "fdisk $*" >> $F/calls
EOF
cat > $T/bin/mount <<'EOF'
#!/bin/sh
echo "mount $*" >> $F/calls
for a; do last=$a; done
case "$*" in
*"-o bind"*) exit 0 ;;
*part2*|*part3*) n=3; case "$*" in *part2*) n=2 ;; esac       # the slot's root: a folder
         [ -d $F/slot$n ] || exit 1
         rmdir $last && ln -s $F/slot$n $last ;;
*part4*) [ "$2" = ext4 ] && exit 1            # the script falls back to ext3
         debugfs -R "rdump / $last" $(echo "$*" | tr ' ' '\n' | grep part4) > /dev/null 2>&1
         echo " $last " >> $F/proc/mounts ;;
esac
exit 0
EOF
cat > $T/bin/umount <<'EOF'
#!/bin/sh
echo "umount $*" >> $F/calls
[ -L "$1" ] && rm "$1" && mkdir "$1"
exit 0
EOF
for s in chown sync; do printf '#!/bin/sh\necho "%s $*" >> $F/calls\n' $s > $T/bin/$s; done
cat > $T/bin/sleep <<'EOF'
#!/bin/sh
# no waiting; the third "sleep 2" of the watch loop pulls the stick
if [ "$1" = 2 ] && [ -e $F/watching ]; then
    n=$(( $(cat $F/watching) + 1 )); echo $n > $F/watching
    [ $n -ge 3 ] && rm -rf $F/sys/block/sda/sda2 $F/sys/block/sda/sda3
fi
exit 0
EOF
printf '#!/bin/sh\necho "nc $*" >> $F/calls\n' > $T/bin/nc
printf '#!/bin/sh\necho "wget $*" >> $F/calls\n' > $T/bin/wget
printf '#!/bin/sh\nexit 0\n' > $T/bin/ps
chmod 755 $T/bin/*

# one of the two systems: $1 = partition, $2 = version, $3 = seq, $4 = state, $5 = tries
slot() {
    last=$F/slot$1
    mkdir -p $last/stage $last/stick $last/var/log $last/home/klipper/printer_data/config
    echo "test system $2" > $last/KLIPPER_USB
    printf 'version=%s\nbuild=1\n' "$2" > $last/stick/VERSION
    printf 'seq=%s\nstate=%s\n' "$3" "$4" > $last/STICK_SLOT
    [ "$5" = 0 ] || { mkdir -p $last/STICK_TRIAL; echo "$5" > $last/STICK_TRIAL/001122aabbcc; }
    printf '#!/bin/sh\necho "x1_boot stub %s: USB=$X1_USB FULL=$X1_FULL ROOT=$X1_ROOT BASE=$X1_BASE" >> %s/calls\nexit %s\n' "$2" "$F" "${BOOT_RC:-0}" > $last/stage/x1_boot.sh
    printf '#!/bin/sh\necho "# machine stub" > $1\n' > $last/stage/x1_machine_cfg.sh
    echo "skeleton" > $last/home/klipper/printer_data/config/moonraker.conf
}
EXTRA=1024   # MB the stick is larger than the image
run() {     # $1 = case name, $2 = board, $3 = 1: KLIPPER_FULL.txt on partition 1
    F=$T/$1; export F
    mkdir -p $F/sys/kernel $F/sys/block/sda $F/sys/class/net/eth0 $F/proc $F/dev $F/tmp $F/mnt/sda1
    echo "$2" > $F/sys/kernel/board_name
    echo "00:11:22:AA:bb:cc" > $F/sys/class/net/eth0/address
    [ -n "$3" ] && : > $F/mnt/sda1/KLIPPER_FULL.txt
    cp --sparse=always "$IMG" $F/dev/sda
    truncate -s +${EXTRA}M $F/dev/sda
    if [ -n "$SETUP" ]; then $SETUP; else slot 2 vA 0 good 0; fi
    echo $(( $(stat -c %s $F/dev/sda) / 512 )) > $F/sys/block/sda/size
    sfdisk -d "$IMG" | grep 'start=' | sed 's/.*start= *\([0-9]*\), *size= *\([0-9]*\).*/\1 \2/' | {
        i=0
        while read s z; do
            i=$((i+1)); mkdir -p $F/sys/block/sda/sda$i
            echo $s > $F/sys/block/sda/sda$i/start; echo $z > $F/sys/block/sda/sda$i/size; echo "8:$i" > $F/sys/block/sda/sda$i/dev
        done
    }
    # a system in partition 3 too: partition 2's first MB (label, magic) there
    [ -d $F/slot3 ] && dd if=$F/dev/sda of=$F/dev/sda bs=1M skip=$(($(cat $F/sys/block/sda/sda2/start) / 2048)) seek=$(($(cat $F/sys/block/sda/sda3/start) / 2048)) count=1 conv=notrunc status=none
    : > $F/dev/sda2                      # "-b" test: see the sed below
    echo "$F/dev/sda1 $F/mnt/sda1 vfat rw 0 0" > $F/proc/mounts
    echo 0 > $F/watching
    # the script with the printer's paths pointed into the work folder; the
    # block-device test becomes an exists test, the job runs in the foreground
    sed -e "s#/sys/#$F/sys/#g" -e "s#/proc/mounts#$F/proc/mounts#g" -e "s#/proc/uptime#/proc/uptime#" \
        -e "s#^W=/tmp/x1_usb#W=$F/tmp/x1_usb#" -e "s#/dev/sd#$F/dev/sd#g" -e 's#\[ -x /usr/bin/nc \]#[ -z "$NO_NC" ]#' -e "s#/usr/bin/nc#nc#" \
        -e "s#/updating_#$F/updating_#g" -e "s#/snapshot_version.sh#$F/snapshot_version.sh#" \
        -e "s#/tmp/x1_boot.log#$F/tmp/x1_boot.log#g" -e 's#\[ ! -b \$P2 \]#[ ! -e $P2 ]#' -e 's#\[ -b \$W/part\$DATA \]#[ -e $W/part$DATA ]#' \
        -e 's#^job < /dev/null > /dev/null 2>&1 &#job < /dev/null#' -e 's#^D=${P1%1}; N=.*#D=${P1%1}; N=sda#' \
        -e "s#grep -q \"^\${D}1 \" $F/proc/mounts#false#" -e "s#grep -q \"^\$D\" $F/proc/mounts#false#" \
        $HERE/unmistakable_klipper_usb.sh > $F/script.sh
    [ -n "$OWN_START" ] && for n in 2 3; do [ -d $F/slot$n ] && sed "s#^job2() {#job2() { say \"start script of slot $n\"#" $F/script.sh > $F/slot$n/stick/start_6270.sh; done
    echo "ROD1X_200916_2" > $F/snapshot_version.sh
    : > $F/calls
    for i in ${PAR:+1 2 3}; do PATH=$T/bin:$PATH NO_NC=$NO_NC sh $F/script.sh $F/mnt/sda1/$4 > $F/out$i.par 2>&1 & done
    PATH=$T/bin:$PATH NO_NC=$NO_NC sh $F/script.sh $F/mnt/sda1/$4 > $F/out 2>&1
    wait
    L=$F/tmp/x1_usb/log
}

# ---- a 1X: grows, makes the printer folder, runs x1_boot.sh, stops when the stick goes
run 1x 1X_r1 "" _update_rodin_1x
Z4=$(sfdisk -d "$IMG" | grep 'start=' | sed -n '4s/.*size= *\([0-9]*\).*/\1/p')
check "1X: grew the table" "grep -q 'grow: partition 4 from $((Z4 / 2048)) MB to $((Z4 / 2048 + 1024)) MB' $L"
check "1X: table entry 4 holds the new size" "[ \"\$(od -An -tu4 -j506 -N4 $F/dev/sda | tr -d ' ')\" = $((Z4 + 1024 * 2048)) ]"
check "1X: the other table entries are untouched" "cmp -s <(dd if=\"$IMG\" bs=1 count=506 2>/dev/null) <(dd if=$F/dev/sda bs=1 count=506 2>/dev/null)"
check "1X: file system grown" "grep -q 'grow: done' $L"
check "1X: grown file system is clean and fills the partition" "e2fsck -fn $F/tmp/x1_usb/part4 > /dev/null 2>&1 && [ \"\$(dumpe2fs -h $F/tmp/x1_usb/part4 2>/dev/null | awk '/^Block count:/{b=\$3} /^Block size:/{s=\$3} END{print b * s / 512}')\" = $((Z4 + 1024 * 2048)) ]"
check "1X: printer folder named by the MAC, lower case" "[ -d $F/tmp/x1_usb/data/printers/001122aabbcc/printer_data/config ]"
check "1X: skeleton copied into the folder" "[ -f $F/tmp/x1_usb/data/printers/001122aabbcc/printer_data/config/moonraker.conf ]"
check "1X: MODEL written" "grep -q '^1X_r1 ROD1X_200916_2' $F/tmp/x1_usb/data/printers/001122aabbcc/MODEL"
check "1X: folder bound onto printer_data" "grep -q 'mount -o bind .*printers/001122aabbcc/printer_data .*root/home/klipper/printer_data' $F/calls"
check "1X: settings folder bound onto etc/dp200" "[ -d $F/tmp/x1_usb/data/printers/001122aabbcc/etc_dp200 ] && grep -q 'mount -o bind .*printers/001122aabbcc/etc_dp200 .*root/etc/dp200' $F/calls"
check "1X: machine file written" "[ -f $F/tmp/x1_usb/root/home/klipper/printer_data/config/x1_machine.cfg ]"
check "1X: x1_boot.sh run with the stick's root" "grep -q 'x1_boot stub vA: USB=1 FULL= ROOT=$F/tmp/x1_usb/root BASE=$F/tmp/x1_usb/base' $F/calls"
check "1X: stick pulled: stop sent" "grep -q 'the stick is gone' $L && grep -q '^nc ' $F/calls"
rm -f $F/dev/sda $F/tmp/x1_usb/part*
# ---- a 2X
NO_NC=1 run 2x TOC "" _update_rodin_prime
check "2X: started" "grep -q 'x1_boot stub vA: USB=1 FULL= ' $F/calls"
check "2X: stick pulled without nc: wget makes the stop connection" "grep -q '^wget .*127.0.0.1:7126' $F/calls && ! grep -q '^nc ' $F/calls"
check "2X: no 1X machine file" "[ ! -f $F/tmp/x1_usb/root/home/klipper/printer_data/config/x1_machine.cfg ]"
check "2X: MODEL says TOC" "grep -q '^TOC ' $F/tmp/x1_usb/data/printers/001122aabbcc/MODEL"
rm -f $F/dev/sda $F/tmp/x1_usb/part*
# ---- a 7X: look only, then full
run 7x H_r1 "" _update_rodin_h
check "7X: look only by default" "grep -q 'x1_boot stub vA: USB=1 FULL= ' $F/calls"
rm -f $F/dev/sda $F/tmp/x1_usb/part*
run 7xfull H_r1 1 _update_rodin_h
check "7X: KLIPPER_FULL.txt asks for the full config" "grep -q 'x1_boot stub vA: USB=1 FULL=1 ' $F/calls"
rm -f $F/dev/sda $F/tmp/x1_usb/part*
# ---- two systems on the stick (a small image of the same layout: no growth here)
IMG=$T/small.img; EXTRA=0
truncate -s 41M $IMG
printf 'label: dos\n2048,16384,c\n18432,16384,83\n34816,16384,83\n51200,32768,83\n' | sfdisk -q $IMG
mke2fs -q -t ext3 -L klip-root $T/s2 8M; mkdir -p $T/d/printers; mke2fs -q -t ext3 -L klip-data -d $T/d $T/s4 16M
dd if=$T/s2 of=$IMG bs=1M seek=9 conv=notrunc status=none; dd if=$T/s4 of=$IMG bs=1M seek=25 conv=notrunc status=none
two() { slot 2 vA "$1" "$2" "$3"; slot 3 vB "$4" "$5" "$6"; }
st() { echo "$(tr '\n' ' ' < $F/slot$1/STICK_SLOT)$(cat $F/slot$1/STICK_TRIAL/001122aabbcc 2>/dev/null)"; }
go() { run $1 TOC "" _update_rodin_prime; rm -f $F/dev/sda $F/tmp/x1_usb/part*; }
SETUP="two 0 good 0 1 new 0" OWN_START=1 go newB
check "a new version in the other place: started and counted" "grep -q 'x1_boot stub vB: USB=1' $F/calls && ! grep -q 'stub vA' $F/calls && [ \"$(st 3)\" = 'seq=1 state=new 1' ] && [ \"$(st 2)\" = 'seq=0 state=good ' ]"
check "its own start script does the rest, once" "[ \"\$(grep -c 'start script of slot 3' $L)\" = 1 ] && [ \"\$(grep -c 'x1_boot stub' $F/calls)\" = 1 ] && [ \"\$(grep -c 'printer folder: ' $L)\" = 1 ]"
check "the stick pulled while the second place runs: stopped" "grep -q 'the stick is gone' $L"
SETUP="two 0 good 0 1 new 2" go try3
check "its third start is still made" "grep -q 'stub vB' $F/calls && [ \"$(st 3)\" = 'seq=1 state=new 3' ]"
SETUP="two 0 good 0 1 new 3" OWN_START=1 go fell
check "after three starts without success: the older one" "grep -q 'stub vA' $F/calls && ! grep -q 'stub vB' $F/calls && grep -q 'slot 3 did not come up in 3 starts: slot 2 instead' $L && grep -q 'start script of slot 2' $L && [ \"$(st 3)\" = 'seq=1 state=new 3' ]"
SETUP="two 0 good 0 1 new good" go goodB
check "a good newer one: started, nothing counted" "grep -q 'stub vB' $F/calls && [ \"$(st 3)\" = 'seq=1 state=new good' ]"
SETUP="two 2 good 0 1 good 0" go backA
check "the higher number wins, in whichever place" "grep -q 'stub vA' $F/calls"
SETUP="two 0 good 0 0 good 0" go tie
check "an update cut off before its mark (same number): the older one" "grep -q 'stub vA' $F/calls"
torn() { two 0 good 0 5 good 0; rm $F/slot3/stage/x1_boot.sh; }
SETUP=torn go torn
check "a system with files missing is passed over" "grep -q 'stub vA' $F/calls && grep -q 'slot 3: not our system' $L"
noslot() { slot 2 vA 0 good 0; rm $F/slot2/STICK_SLOT; }
SETUP=noslot go noslot
check "no state file: started all the same" "grep -q 'stub vA' $F/calls"
only() { slot 2 vA 4 new 3; }
SETUP=only go only
check "the only system, already given up: tried again" "grep -q 'stub vA' $F/calls"
other() { two 0 good 0 1 new 0; mkdir -p $F/slot3/STICK_TRIAL; echo good > $F/slot3/STICK_TRIAL/0a0b0c0d0e0f; }
SETUP=other go other
check "good on another printer: this one still tries it out for itself" "grep -q 'stub vB' $F/calls && [ \"$(st 3)\" = 'seq=1 state=new 1' ] && [ \"$(cat $F/slot3/STICK_TRIAL/0a0b0c0d0e0f)\" = good ]"
nocount() { two 0 good 0 1 new 0; : > $F/slot3/STICK_TRIAL; }       # a file where the folder should go
SETUP=nocount go nocount
check "a start that cannot be counted: the other system, not this one forever" "grep -q 'stub vA' $F/calls && ! grep -q 'stub vB' $F/calls && grep -q 'cannot be counted: slot 2 instead' $L"
both() { two 3 new 3 4 new 3; }
SETUP=both go both
check "both given up: the older one" "grep -q 'stub vA' $F/calls"
SETUP="two 0 good 0 1 new 1" BOOT_RC=3 OWN_START=1 go declined
check "declined, Sindoh's program goes on: not counted, let go of the stick, nothing stopped later" "[ \"$(st 3)\" = 'seq=1 state=new 1' ] && grep -q \"Sindoh's program goes on\" $L && ! grep -q 'the stick is gone' $L && ! grep -q '^nc ' $F/calls && [ ! -L $F/tmp/x1_usb/root ]"
SETUP="two 0 good 0 1 new 1" BOOT_RC=4 go fault
check "declined for its own fault: counted, let go of the stick" "[ \"$(st 3)\" = 'seq=1 state=new 2' ] && ! grep -q 'the stick is gone' $L && [ ! -L $F/tmp/x1_usb/root ]"
real() { two 0 good 0 1 new 0; sed -e "s#/sys/kernel/board_name#$F/sys/kernel/board_name#" -e "s#^LOG=.*#LOG=$F/tmp/x1_boot.log#" $HERE/../x1_boot.sh > $F/slot3/stage/x1_boot.sh; }       # the real one, its other files missing
SETUP=real go real
check "the real x1_boot.sh without its files: counted as this version's fault" "[ \"$(st 3)\" = 'seq=1 state=new 1' ] && grep -q \"Sindoh's program goes on\" $L"
# x1_boot.sh's own ending codes: $1 = what x1_stage4.sh returns, $2 = is Sindoh's program still there after it
ends() {
    B=$T/ends; rm -rf $B; mkdir -p $B/root/stage/bin $B/root/usr/bin $B/bin $B/base
    for f in x1_web.sh x1_stop.sh bin/upctool; do : > $B/root/stage/$f; done; cp $T/bin/sync $B/root/usr/bin/python3
    printf 'rm -f %s/runs\n%s\nexit %s\n' $B "$2" $1 > $B/root/stage/x1_stage4.sh; : > $B/runs
    printf '#!/bin/sh\n[ -e %s/runs ] && echo 7\n' $B > $B/bin/pidof; printf '#!/bin/sh\n' > $B/bin/sleep; chmod 755 $B/bin/*
    sed -e "s#/sys/kernel/board_name#$B/board#" -e "s#^LOG=.*#LOG=$B/log#" $HERE/../x1_boot.sh > $B/x1_boot.sh; echo TOC > $B/board
    PATH=$B/bin:$PATH X1_USB=$3 X1_BASE=$B/base X1_ROOT=$B/root sh $B/x1_boot.sh > /dev/null 2>&1; echo $?
}
check "x1_boot.sh: started 0; stopped and failed 1; failed before the stop 4" "[ $(ends 0 : 1)$(ends 1 : 1)$(ends 1 ': > '$T/ends/runs 1) = 014 ]"
echo unknown > $T/b2; check "x1_boot.sh: without the stick every ending is 0, as before" "[ $(ends 1 ': > '$T/ends/runs '') = 0 ]"
SETUP="two 0 good 0 1 new 1" BOOT_RC=1 go failed
check "Sindoh's program stopped and ours failed: counted, the stick is watched" "[ \"$(st 3)\" = 'seq=1 state=new 2' ] && grep -q 'the stick is gone' $L"
# the printer runs the start file once per partition, side by side
SETUP="two 0 good 0 1 new 0" PAR=1 go par
check "four calls at once: one start, counted once" "[ \"$(grep -c 'x1_boot stub' $F/calls)\" = 1 ] && grep -q 'stub vB' $F/calls && [ \"$(st 3)\" = 'seq=1 state=new 1' ]"
none() { :; }
SETUP=none go none
check "no system at all: stock stays" "grep -q 'no system of ours on .*: stock stays' $L && ! grep -q stub $F/calls"
SETUP=
# ---- x1_web.sh, a stock system without wpa_cli (the 2X): ours, run by its
# own loader from RAM; with one (1X, 7X, 5X): stock's, nothing copied
W=$T/wpa; mkdir -p $W/root/lib/arm $W/root/sbin $W/none $W/stock; E=$W/ram
for f in libc.so.6 libreadline.so.8; do echo $f > $W/root/lib/arm/$f; done
echo ours > $W/root/sbin/wpa_cli
printf '#!/bin/sh\necho "$@"\n' > $W/root/lib/arm/ld-linux.so.3; chmod 755 $W/root/lib/arm/ld-linux.so.3 $W/root/sbin/wpa_cli
ln -s arm/ld-linux.so.3 $W/root/lib/ld-linux.so.3
printf '#!/bin/sh\necho stock\n' > $W/stock/wpa_cli; chmod 755 $W/stock/wpa_cli
for t in sh mkdir cp mv chmod awk cat; do ln -s "$(command -v $t)" $W/none/$t; done
{ echo "ROOT=$W/root"; echo 'inroot() { printf "\tlinux-vdso.so.1 (0xbee0)\n\tlibreadline.so.8 => /lib/arm/libreadline.so.8 (0xb6)\n\tlibc.so.6 => /lib/arm/libc.so.6 (0xb6)\n\t/lib/ld-linux.so.3 (0x7f)\n"; }'
  sed -n '/^wpa_ready() {/,/^}/p' $HERE/../x1_web.sh; echo 'wpa_ready; wpa_ready; wpa_cli -B -i mlan0 -a "/x y/act.sh"'; } > $W/t.sh
out=$(WPA=$E PATH=$W/none sh $W/t.sh 2>&1)
check "no wpa_cli in the stock system: ours from RAM, with its own libraries" "[ '$out' = '--library-path $E $E/wpa_cli -B -i mlan0 -a /x y/act.sh -p /var/run/wpa_supplicant' ] && [ \"$(ls $E | tr '\n' ' ')\" = 'bin ld-linux.so.3 libc.so.6 libreadline.so.8 wpa_cli ' ] && [ ! -L $E/ld-linux.so.3 ]"
rm -rf $E; out=$(WPA=$E PATH=$W/stock:$W/none sh $W/t.sh 2>&1)
check "a stock wpa_cli is used, nothing copied" "[ '$out' = stock ] && [ ! -e $E ]"
# ---- the part both start scripts share is the same text in both
part() { sed -n '/^# ==== shared:/,/^# ==== end of the shared/p' "$1"; }
check "the shared part is the same in both start scripts" "[ \"\$(part $HERE/unmistakable_klipper_usb.sh | wc -l)\" -gt 50 ] && cmp -s <(part $HERE/unmistakable_klipper_usb.sh) <(part $HERE/../../usb/unmistakable_klipper_portable.sh)"
# ---- an unknown board: nothing
run other DP200 "" _update_rodin_1x
check "unknown board: nothing done" "grep -q 'not a 1X, 2X, 7X or 5X board' $L && [ ! -s $F/calls ]"
# ---- a second call in the same power cycle: nothing
F=$T/1x; export F; : > $F/calls
PATH=$T/bin:$PATH sh $F/script.sh $F/mnt/sda1/_update_rodin_1x > $F/out2 2>&1
check "second call: nothing done" "grep -q 'already started in this power cycle' $F/out2 && [ ! -s $F/calls ]"
[ $fail = 0 ] && echo "PASS" || echo "FAILED"
exit $fail
