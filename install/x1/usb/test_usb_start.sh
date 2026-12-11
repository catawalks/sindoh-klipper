#!/bin/bash
# Run the 6270 start script (unmistakable_klipper_usb.sh) on a PC against a
# built stick image, with stand-ins for the printer: a fake /sys, /proc and
# /dev under a work folder, and stub programs for what needs a kernel
# (mount, mknod, fdisk, chown, nc, ps). Real: dd, the label and table
# reads, the arithmetic of the grow step, e2fsck and resize2fs on the copy
# of partition 3, the printer folder.
#
#   bash test_usb_start.sh OUT.img
#
# The "stick" is a copy of the image made 1 GB longer, so the first start
# must stretch partition 3 and grow its file system. Cases: a 1X, a 2X
# (board TOC), a 7X with and without KLIPPER_FULL.txt, an unknown board, a
# second call in the same power cycle. Needs: od, dd, e2fsprogs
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
if [ "$n" = 2 ]; then : > "$1"; dd if=$F/dev/sda of="$1" bs=1M skip=$((s / 2048)) count=4 status=none
else dd if=$F/dev/sda of="$1" bs=1M skip=$((s / 2048)) count=$((z / 2048)) status=none; fi
echo "mknod $*" >> $F/calls
EOF
cat > $T/bin/fdisk <<'EOF'
#!/bin/sh
# "w": the kernel reads the table again: partition 3's size from the table
cat > /dev/null
od -An -tu4 -j490 -N4 "$1" | tr -d ' ' > $F/sys/block/sda/sda3/size
echo "fdisk $*" >> $F/calls
EOF
cat > $T/bin/mount <<'EOF'
#!/bin/sh
echo "mount $*" >> $F/calls
for a; do last=$a; done
case "$*" in
*"-o bind"*) exit 0 ;;
*part2*) mkdir -p $last/stage $last/var/log $last/home/klipper/printer_data/config
         echo "test system" > $last/KLIPPER_USB
         printf '#!/bin/sh\necho "x1_boot stub: USB=$X1_USB FULL=$X1_FULL ROOT=$X1_ROOT BASE=$X1_BASE" >> %s/calls\n' "$F" > $last/stage/x1_boot.sh
         printf '#!/bin/sh\necho "# machine stub" > $1\n' > $last/stage/x1_machine_cfg.sh
         echo "skeleton" > $last/home/klipper/printer_data/config/moonraker.conf
         echo "$last ext4 " >> $F/proc/mounts ;;
*part3*) [ "$2" = ext4 ] && exit 1            # the script falls back to ext3
         debugfs -R "rdump / $last" $(echo "$*" | tr ' ' '\n' | grep part3) > /dev/null 2>&1
         echo " $last " >> $F/proc/mounts ;;
esac
exit 0
EOF
for s in chown umount sync; do printf '#!/bin/sh\necho "%s $*" >> $F/calls\n' $s > $T/bin/$s; done
cat > $T/bin/sleep <<'EOF'
#!/bin/sh
# no waiting; the third "sleep 2" of the watch loop pulls the stick
if [ "$1" = 2 ] && [ -e $F/watching ]; then
    n=$(( $(cat $F/watching) + 1 )); echo $n > $F/watching
    [ $n -ge 3 ] && rm -rf $F/sys/block/sda/sda2
fi
exit 0
EOF
printf '#!/bin/sh\necho "nc $*" >> $F/calls\n' > $T/bin/nc
printf '#!/bin/sh\necho "wget $*" >> $F/calls\n' > $T/bin/wget
printf '#!/bin/sh\nexit 0\n' > $T/bin/ps
chmod 755 $T/bin/*

run() {     # $1 = case name, $2 = board, $3 = 1: KLIPPER_FULL.txt on partition 1
    F=$T/$1; export F
    mkdir -p $F/sys/kernel $F/sys/block/sda $F/sys/class/net/eth0 $F/proc $F/dev $F/tmp $F/mnt/sda1
    echo "$2" > $F/sys/kernel/board_name
    echo "00:11:22:AA:bb:cc" > $F/sys/class/net/eth0/address
    [ -n "$3" ] && : > $F/mnt/sda1/KLIPPER_FULL.txt
    cp "$IMG" $F/dev/sda
    truncate -s +1024M $F/dev/sda
    echo $(( $(stat -c %s $F/dev/sda) / 512 )) > $F/sys/block/sda/size
    sfdisk -d "$IMG" | grep 'start=' | sed 's/.*start= *\([0-9]*\), *size= *\([0-9]*\).*/\1 \2/' | {
        i=0
        while read s z; do
            i=$((i+1)); mkdir -p $F/sys/block/sda/sda$i
            echo $s > $F/sys/block/sda/sda$i/start; echo $z > $F/sys/block/sda/sda$i/size; echo "8:$i" > $F/sys/block/sda/sda$i/dev
        done
    }
    : > $F/dev/sda2                      # "-b" test: see the sed below
    echo "$F/dev/sda1 $F/mnt/sda1 vfat rw 0 0" > $F/proc/mounts
    echo 0 > $F/watching
    # the script with the printer's paths pointed into the work folder; the
    # block-device test becomes an exists test, the job runs in the foreground
    sed -e "s#/sys/#$F/sys/#g" -e "s#/proc/mounts#$F/proc/mounts#g" -e "s#/proc/uptime#/proc/uptime#" \
        -e "s#^W=/tmp/x1_usb#W=$F/tmp/x1_usb#" -e "s#/dev/sd#$F/dev/sd#g" -e 's#\[ -x /usr/bin/nc \]#[ -z "$NO_NC" ]#' -e "s#/usr/bin/nc#nc#" \
        -e "s#/updating_#$F/updating_#g" -e "s#/snapshot_version.sh#$F/snapshot_version.sh#" \
        -e "s#/tmp/x1_boot.log#$F/tmp/x1_boot.log#g" -e 's#\[ ! -b \$P2 \]#[ ! -e $P2 ]#' -e 's#\[ -b \$W/part3 \]#[ -e $W/part3 ]#' \
        -e 's#^job < /dev/null > /dev/null 2>&1 &#job < /dev/null#' -e 's#^D=${P1%1}; N=.*#D=${P1%1}; N=sda#' \
        -e "s#grep -q \"^\${D}1 \" $F/proc/mounts#false#" -e "s#grep -q \"^\$D\" $F/proc/mounts#false#" \
        $HERE/unmistakable_klipper_usb.sh > $F/script.sh
    echo "ROD1X_200916_2" > $F/snapshot_version.sh
    : > $F/calls
    PATH=$T/bin:$PATH NO_NC=$NO_NC sh $F/script.sh $F/mnt/sda1/$4 > $F/out 2>&1
    L=$F/tmp/x1_usb/log
}

# ---- a 1X: grows, makes the printer folder, runs x1_boot.sh, stops when the stick goes
run 1x 1X_r1 "" _update_rodin_1x
Z3=$(sfdisk -d "$IMG" | grep 'start=' | sed -n '3s/.*size= *\([0-9]*\).*/\1/p')
check "1X: grew the table" "grep -q 'grow: partition 3 from $((Z3 / 2048)) MB to $((Z3 / 2048 + 1024)) MB' $L"
check "1X: table entry 3 holds the new size" "[ \"\$(od -An -tu4 -j490 -N4 $F/dev/sda | tr -d ' ')\" = $((Z3 + 1024 * 2048)) ]"
check "1X: the other table entries are untouched" "cmp -s <(dd if=\"$IMG\" bs=1 count=490 2>/dev/null) <(dd if=$F/dev/sda bs=1 count=490 2>/dev/null)"
check "1X: file system grown" "grep -q 'grow: done' $L"
check "1X: grown file system is clean and fills the partition" "e2fsck -fn $F/tmp/x1_usb/part3 > /dev/null 2>&1 && [ \"\$(dumpe2fs -h $F/tmp/x1_usb/part3 2>/dev/null | awk '/^Block count:/{b=\$3} /^Block size:/{s=\$3} END{print b * s / 512}')\" = $((Z3 + 1024 * 2048)) ]"
check "1X: printer folder named by the MAC, lower case" "[ -d $F/tmp/x1_usb/data/printers/001122aabbcc/printer_data/config ]"
check "1X: skeleton copied into the folder" "[ -f $F/tmp/x1_usb/data/printers/001122aabbcc/printer_data/config/moonraker.conf ]"
check "1X: MODEL written" "grep -q '^1X_r1 ROD1X_200916_2' $F/tmp/x1_usb/data/printers/001122aabbcc/MODEL"
check "1X: folder bound onto printer_data" "grep -q 'mount -o bind .*printers/001122aabbcc/printer_data .*root/home/klipper/printer_data' $F/calls"
check "1X: settings folder bound onto etc/dp200" "[ -d $F/tmp/x1_usb/data/printers/001122aabbcc/etc_dp200 ] && grep -q 'mount -o bind .*printers/001122aabbcc/etc_dp200 .*root/etc/dp200' $F/calls"
check "1X: machine file written" "[ -f $F/tmp/x1_usb/root/home/klipper/printer_data/config/x1_machine.cfg ]"
check "1X: x1_boot.sh run with the stick's root" "grep -q 'x1_boot stub: USB=1 FULL= ROOT=$F/tmp/x1_usb/root BASE=$F/tmp/x1_usb/base' $F/calls"
check "1X: stick pulled: stop sent" "grep -q 'the stick is gone' $L && grep -q '^nc ' $F/calls"
rm -f $F/dev/sda $F/tmp/x1_usb/part*
# ---- a 2X
NO_NC=1 run 2x TOC "" _update_rodin_prime
check "2X: started" "grep -q 'x1_boot stub: USB=1 FULL= ' $F/calls"
check "2X: stick pulled without nc: wget makes the stop connection" "grep -q '^wget .*127.0.0.1:7126' $F/calls && ! grep -q '^nc ' $F/calls"
check "2X: no 1X machine file" "[ ! -f $F/tmp/x1_usb/root/home/klipper/printer_data/config/x1_machine.cfg ]"
check "2X: MODEL says TOC" "grep -q '^TOC ' $F/tmp/x1_usb/data/printers/001122aabbcc/MODEL"
rm -f $F/dev/sda $F/tmp/x1_usb/part*
# ---- a 7X: look only, then full
run 7x H_r1 "" _update_rodin_h
check "7X: look only by default" "grep -q 'x1_boot stub: USB=1 FULL= ' $F/calls"
rm -f $F/dev/sda $F/tmp/x1_usb/part*
run 7xfull H_r1 1 _update_rodin_h
check "7X: KLIPPER_FULL.txt asks for the full config" "grep -q 'x1_boot stub: USB=1 FULL=1 ' $F/calls"
rm -f $F/dev/sda $F/tmp/x1_usb/part*
# ---- an unknown board: nothing
run other DP200 "" _update_rodin_1x
check "unknown board: nothing done" "grep -q 'not a 1X, 2X, 7X or 5X board' $L && [ ! -s $F/calls ]"
# ---- a second call in the same power cycle: nothing
F=$T/1x; export F; : > $F/calls
PATH=$T/bin:$PATH sh $F/script.sh $F/mnt/sda1/_update_rodin_1x > $F/out2 2>&1
check "second call: nothing done" "grep -q 'already started in this power cycle' $F/out2 && [ ! -s $F/calls ]"
[ $fail = 0 ] && echo "PASS" || echo "FAILED"
exit $fail
