#!/bin/sh
# The all-models stick image (build_stick_image.sh): check it on the PC,
# without mounting anything.
#
#   sh verify_stick_image.sh OUT.img
#
# Checks: the partition table (four primary partitions, MBR, the last one
# ending at the end of the image), each file system clean (fsck), the
# labels as the start scripts read them (the same bytes), the start file in
# every model folder, the files each start script asks for before it stops
# stock, and that nothing of an owner is in the system (keys, network
# settings, user configs, databases, print files). Exit 1 on any failure.
# Needs: sfdisk, dd, od, e2fsck, dumpe2fs, debugfs, mdir.
IMG=${1:?usage: verify_stick_image.sh OUT.img}
W=$(mktemp -d)
trap 'rm -rf "$W"' EXIT
bad=0
ok() { echo "ok    $*"; }
no() { echo "FAIL  $*"; bad=1; }

sfdisk -d "$IMG" > $W/table || { no "no partition table"; exit 1; }
grep -q '^label: dos' $W/table && ok "MBR partition table" || no "not an MBR table"
n=$(grep -c 'start=' $W/table)
[ "$n" = 4 ] && ok "four partitions" || no "$n partitions, not four"
total=$(( $(stat -c %s "$IMG") / 512 ))
i=0
grep 'start=' $W/table | sed 's/.*start= *\([0-9]*\), *size= *\([0-9]*\), *type= *\([0-9a-f]*\).*/\1 \2 \3/' > $W/parts
while read s z t; do
    i=$((i+1))
    eval "S$i=$s Z$i=$z T$i=$t"
    dd if="$IMG" of=$W/p$i bs=1M skip=$((s / 2048)) count=$((z / 2048)) status=none
done < $W/parts
[ "$T1" = c ] && ok "partition 1 is FAT32 (type c)" || no "partition 1 type $T1"
[ "$((S4 + Z4))" = "$total" ] && ok "partition 4 ends at the end of the image" || no "partition 4 ends at $((S4 + Z4)), image has $total sectors"
[ "$Z2" = "$Z3" ] && ok "both system places have the same size" || no "partition 2 has $Z2 sectors, partition 3 $Z3"
[ "$(tr -d '\0' < $W/p3 | head -c 100)" = "empty: the second place for the system" ] && ok "partition 3 is empty but for its mark" || no "partition 3 is not empty, or its mark is missing"
# the size field the grow step rewrites (entry 4: byte 506) must hold partition 4's size
f=$(od -An -tu4 -j506 -N4 "$IMG" | tr -d ' ')
[ "$f" = "$Z4" ] && ok "table entry 4 size field at byte 506" || no "byte 506 holds $f, partition 4 has $Z4 sectors"

label() { dd if=$1 bs=1 skip=1144 count=9 2>/dev/null; }
magic() { od -An -tx1 -j1080 -N2 $1 | tr -d ' '; }
for x in "2 klip-root" "4 klip-data"; do
    set -- $x
    [ "$(magic $W/p$1)" = 53ef ] && [ "$(label $W/p$1)" = "$2" ] && ok "partition $1 label $2" || no "partition $1: label '$(label $W/p$1)', wanted $2"
    e2fsck -fn $W/p$1 > $W/fsck 2>&1 && ok "partition $1 file system clean" || { no "partition $1 fsck"; tail -n 3 $W/fsck; }
done
for p in 2 4; do
    feat=$(dumpe2fs -h $W/p$p 2>/dev/null | sed -n 's/^Filesystem features: *//p')
    for b in extent metadata_csum 64bit huge_file flex_bg dir_nlink extra_isize; do
        case " $feat " in *" $b "*) no "partition $p has $b (not ext3: the 3.2 kernel's ext3 cannot mount it)" ;; esac
    done
done
ok "file system features looked at"

has() { debugfs -R "stat $2" $W/p$1 2>/dev/null | grep -q 'Type:'; }
FOLDERS="_update_rodin_1x _update_rodin_prime _update_rodin_h _update_rodin _update_rodin_up"
for f in $FOLDERS; do
    mdir -i $W/p1 ::$f/unmistakable_klipper_usb.she > /dev/null 2>&1 && ok "start file in $f" || no "no start file in $f"
done
mdir -i $W/p1 ::README.txt > /dev/null 2>&1 && ok "README.txt" || no "no README.txt on partition 1"

for f in KLIPPER_USB STICK_SLOT stick/VERSION stick/start_6270.sh stick/start_6170.sh usr/local/bin/stick_update.py usr/bin/mount usr/bin/umount etc/ssl/certs/ca-certificates.crt stage/x1_boot.sh stage/x1_stage4.sh stage/x1_web.sh stage/x1_stop.sh stage/bin/upctool \
         stage/x1_machine_cfg.sh stage/x2_machine_cfg.sh stage/x7_machine_cfg.sh usr/bin/python3 \
         stage/printer.cfg stage/x1_printer.cfg stage/x1_macros.cfg \
         stage/x2_user_printer.cfg stage/x2_printer.cfg stage/x2_thermistors.cfg stage/x2_board_r2.cfg \
         stage/x7_stage4.cfg stage/x7_user_printer.cfg stage/x7_printer.cfg stage/x7_macros.cfg \
         stage/fw/klipper_x1_io.bin stage/fw/klipper_x1_fm.bin stage/fw/SOURCE \
         home/klipper/klipper/klippy/klippy.py home/klipper/moonraker/moonraker/moonraker.py \
         usr/local/bin/dp200_screen.py home/klipper/printer_data/config; do
    has 2 /$f || no "partition 2: no /$f"
done
ok "partition 2: the 1X, 2X, 7X and 5X start files looked at"
# one firmware pair: exactly the two files, each as its SOURCE says
fwl=$(debugfs -R 'ls -p /stage/fw' $W/p2 2>/dev/null | awk -F/ '$6 ~ /\.bin$/ {print $6}' | sort | tr '\n' ' ')
[ "$fwl" = "klipper_x1_fm.bin klipper_x1_io.bin " ] && ok "one firmware pair for every 6270 model" || no "partition 2 firmware files: $fwl"
mkdir $W/fw
for f in klipper_x1_io.bin klipper_x1_fm.bin SOURCE; do debugfs -R "cat /stage/fw/$f" $W/p2 > $W/fw/$f 2>/dev/null; done
(cd $W/fw && sed 1d SOURCE | md5sum -c --quiet - > /dev/null 2>&1) && ok "firmware matches its SOURCE ($(head -1 $W/fw/SOURCE | cut -c1-14))" || no "firmware does not match stage/fw/SOURCE"
for f in KLIPPER_USB dp200/dp200-start.sh dp200/dp200-mounts.sh dp200/dp200-netd.sh dp200/dp200-wifi.sh dp200/dp200-powerkey.sh dp200/upctool \
         etc/dp200/rc.dp200 usr/bin/python3 opt/dp200/fm.bin opt/dp200/io.bin usr/local/bin/upctool usr/local/bin/upctool.dp200 usr/local/bin/printer_name.py usr/sbin/e2fsck usr/sbin/resize2fs \
         home/klipper/klipper/klippy/klippy.py home/klipper/moonraker/moonraker/moonraker.py \
         home/klipper/printer_data/config/printer.cfg home/klipper/printer_data/config/dp200_printer.cfg \
         home/klipper/printer_data/config/dp200_macros.cfg home/klipper/printer_data/config/dp200_model_dp200.cfg \
         home/klipper/printer_data/config/dp200_model_dp201.cfg home/klipper/printer_data/config/printer_dp201.cfg              home/klipper/printer_data/config/3dwox1_printer.cfg home/klipper/printer_data/config/3dwox1_board_trinamic.cfg              home/klipper/printer_data/config/3dwox1_board_allegro.cfg home/klipper/printer_data/config/printer_3dwox1.cfg; do
    has 2 /$f || no "partition 2: no /$f"
done
# the 3DWOX 1's printer.cfg takes the board file the start script makes
[ "$(debugfs -R "cat /home/klipper/printer_data/config/printer_3dwox1.cfg" $W/p2 2>/dev/null | grep -c '^\[include 3dwox1_board')" = 1 ] &&
    debugfs -R "cat /home/klipper/printer_data/config/printer_3dwox1.cfg" $W/p2 2>/dev/null | grep -q '^\[include 3dwox1_board.cfg\]' &&
    ok "partition 2: the 3DWOX 1 printer.cfg includes 3dwox1_board.cfg only" || no "partition 2: printer_3dwox1.cfg board include"
has 2 /home/klipper/printer_data/config/3dwox1_board.cfg && no "partition 2: 3dwox1_board.cfg must not be in the image (made per printer)"
debugfs -R "cat /dp200/dp200-start.sh" $W/p2 2>/dev/null | grep -q 'DP200_RUN' && ok "partition 2 start script knows DP200_RUN" || no "partition 2: dp200-start.sh without DP200_RUN"
for f in etc/dp200/on_nand etc/dp200/model; do has 2 /$f && no "partition 2: /$f must not be there"; done
ok "partition 2: the DP200 family and 3DWOX 1 start files looked at"
# the DP200 family's own upctool is kept beside the one the 6270 start replaces
[ "$(debugfs -R 'cat /usr/local/bin/upctool' $W/p2 2>/dev/null | md5sum)" = "$(debugfs -R 'cat /usr/local/bin/upctool.dp200' $W/p2 2>/dev/null | md5sum)" ] &&
    ok "partition 2: upctool.dp200 is the payload's upctool" || no "partition 2: upctool.dp200 differs from usr/local/bin/upctool"
has 4 /printers && ok "partition 4 has printers/" || no "partition 4: no printers/"
[ -z "$(debugfs -R 'ls -p /printers' $W/p4 2>/dev/null | awk -F/ '$6 != "." && $6 != ".." && $6 != ""')" ] && ok "no printer folder in the image" || no "partition 4 holds a printer folder"

has 2 /printers && no "partition 2: /printers must not be in the image (made when partition 4 cannot be used)"
# the version, and the start scripts inside the system: those of the start
# files on partition 1 (this checkout's)
v=$(debugfs -R "cat /stick/VERSION" $W/p2 2>/dev/null | tr '\n' ' ')
echo "$v" | grep -qE '^version=[0-9A-Za-z._-]+ build=[0-9]{12} $' && ok "version: $v" || no "stick/VERSION: $v"
[ "$(debugfs -R "cat /STICK_SLOT" $W/p2 2>/dev/null | tr '\n' ' ')" = "seq=0 state=good " ] && ok "the system is marked good, number 0" || no "STICK_SLOT"
HERE=$(cd "$(dirname "$0")" && pwd)
for x in "6270 $HERE/unmistakable_klipper_usb.sh" "6170 $HERE/../../usb/unmistakable_klipper_portable.sh"; do
    set -- $x
    [ "$(debugfs -R "cat /stick/start_$1.sh" $W/p2 2>/dev/null | md5sum)" = "$(md5sum < $2)" ] && ok "start script $1 in the system is this checkout's" || no "start script $1 in the system differs"
done
for f in dp200_screen.py stick_update.py; do
    [ "$(debugfs -R "cat /usr/local/bin/$f" $W/p2 2>/dev/null | md5sum)" = "$(md5sum < $HERE/../../display/$f)" ] && ok "$f in the system is this checkout's" || no "$f in the system differs from this checkout"
done
[ "$(mtype -i $W/p1 ::README.txt 2>/dev/null | md5sum)" = "$(md5sum < $HERE/README_stick_all.txt)" ] && ok "README.txt is this checkout's" || no "README.txt differs from this checkout"
for f in resolv.conf resolv.conf.stock; do
    debugfs -R "cat /etc/$f" $W/p2 2>/dev/null | grep -q nameserver && no "partition 2: /etc/$f names a name server"
done
[ "$(dumpe2fs -h $W/p4 2>/dev/null | sed -n 's/^Block size: *//p')" = 4096 ] && ok "partition 4 has 4 KB blocks (quick to grow)" || no "partition 4 block size"
# (the first start writes every file entry of the stretched partition: few of them)
n=$(dumpe2fs -h $W/p4 2>/dev/null | sed -n 's/^Inodes per group: *//p')
[ "${n:-9999}" -le 1024 ] && ok "partition 4 has $n file entries per 128 MB (quick to grow)" || no "partition 4: $n file entries per group: slow to grow"
# nothing of an owner in the system
for p in 2; do
    mkdir $W/x$p
    debugfs -R "rdump / $W/x$p" $W/p$p > /dev/null 2>&1 || true
    c=$(find $W/x$p -type f | wc -l)
    [ "$c" -gt 5000 ] || no "partition $p: only $c files could be read out for the owner-file check"
    find $W/x$p \( -name authorized_keys -o -name 'id_*' -o -name known_hosts -o -name '*_history' \
        -o -name 'wpa_supplicant*.conf' -o -name 'ssh_host_*' -o -name '*variables.cfg' \
        -o -name 'x1_machine.cfg' -o -name 'x2_machine*.cfg' -o -name 'x7_machine*.cfg' -o -name 'dp200_machine.cfg' \
        -o -name '.moonraker.uuid' \) ! -path '*/usr/share/*' > $W/found 2>/dev/null
    find $W/x$p/home/klipper/printer_data/database $W/x$p/home/klipper/printer_data/gcodes $W/x$p/home/klipper/printer_data/logs \
        $W/x$p/root -type f >> $W/found 2>/dev/null
    grep -rlE 'BEGIN [A-Z ]*PRIVATE KEY|^[[:space:]]*(psk|ssid)[[:space:]]*=' $W/x$p/etc $W/x$p/home/klipper/printer_data $W/x$p/stage $W/x$p/dp200 2>/dev/null >> $W/found
    if [ -s $W/found ]; then no "partition $p holds owner files:"; sed "s|$W/x$p|   |" $W/found; else ok "partition $p: no keys, network settings, user configs, databases or print files"; fi
    rm -rf $W/x$p
done
[ $bad = 0 ] && echo "PASS" || echo "FAILED"
exit $bad
