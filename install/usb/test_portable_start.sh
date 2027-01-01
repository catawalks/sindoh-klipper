#!/bin/bash
# Run the DP200-family portable start (unmistakable_klipper_portable.sh) on
# a PC, with stand-ins for the printer: its paths pointed into a work
# folder and stub programs for what needs the printer (pidof, ifconfig,
# sqlite3, mount, ps, uname, sleep, tinydebug, dp200-start.sh, chroot for
# the register read). Real: the script's own checks and order, the model
# table, the motor current arithmetic, the printer folder, the 3DWOX 1's
# board decision.
#
#   bash test_portable_start.sh
#
# Cases: a DP200 (new folder, then the same printer again), a DP201, an
# unknown model ID, a 3DWOX 1 on each driver board and with readings that
# do not agree, a model ID on the other line's firmware, another kernel, a
# printer with our system installed, a second call in the same power
# cycle, the stick pulled; a new version in the stick's second place, with
# its own start script, and one that is given up (the rest of the choice:
# ../x1/usb/test_usb_start.sh, the same text in both scripts).
HERE=$(cd "$(dirname "$0")" && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
fail=0
check() { if eval "$2"; then echo "ok    $1"; else echo "FAIL  $1"; fail=1; fi; }

mkdir -p $T/bin
printf '#!/bin/sh\n[ "$1" = UIManager ] && echo 321\n' > $T/bin/pidof
printf '#!/bin/sh\necho "          inet addr:10.0.0.5  Bcast:10.0.0.255"\n' > $T/bin/ifconfig
cat > $T/bin/sqlite3 <<'EOF'
#!/bin/sh
case "$2" in
*MachineTLI*) cat $F/tli ;;
*MOTOR_PWM*) cat $F/offsets ;;
esac
EOF
cat > $T/bin/mount <<'EOF'
#!/bin/sh
echo "mount $*" >> $F/calls
for a; do last=$a; done
case "$*" in
*"-o bind"*) echo "$last bound" >> $F/proc/mounts; exit 0 ;;
*part2*|*part3*) n=3; case "$*" in *part2*) n=2 ;; esac
        [ -d $F/slot$n ] && { rmdir $last; ln -s $F/slot$n $last; exit 0; }
        mkdir -p $F/slot$n; rmdir $last; ln -s $F/slot$n $last
        C=$last/home/klipper/printer_data/config
        mkdir -p $last/dp200 $last/etc/dp200 $last/var/log $C $last/home/klipper/printer_data/gcodes $last/tmp $last/proc $last/usr/sbin
        mkdir -p $last/usr/local/bin; echo "6270 build" > $last/usr/local/bin/upctool; echo "dp200 build" > $last/usr/local/bin/upctool.dp200
        printf '#!/bin/sh\n' > $last/usr/sbin/e2fsck; cp $last/usr/sbin/e2fsck $last/usr/sbin/resize2fs; chmod 755 $last/usr/sbin/*
        echo "test system" > $last/KLIPPER_USB
        printf '#!/bin/sh\necho "dp200-start stub: RUN=$DP200_RUN" >> %s/calls\n' "$F" > $last/dp200/dp200-start.sh
        printf '#!/bin/sh\n' > $last/etc/dp200/rc.dp200; chmod 755 $last/etc/dp200/rc.dp200
        printf '#!/bin/sh\necho "upctool $*" >> %s/calls\n' "$F" > $last/dp200/upctool
        : > $last/etc/dp200/on_nand
        for f in dp200_printer.cfg dp200_macros.cfg dp200_model_dp200.cfg dp200_model_dp201.cfg dp200_model_dp203.cfg printer_dp201.cfg dp200_moonraker.conf \
                 3dwox1_printer.cfg 3dwox1_board_trinamic.cfg 3dwox1_board_allegro.cfg; do echo "system $f v2" > $C/$f; done
        printf '[include 3dwox1_printer.cfg]\n[include 3dwox1_board.cfg]\n' > $C/printer_3dwox1.cfg
        echo "template printer.cfg" > $C/printer.cfg
        mkdir -p $last/stick; echo "version=v$n" > $last/stick/VERSION; [ -f $F/STICK_SLOT$n ] && cp $F/STICK_SLOT$n $last/STICK_SLOT
        [ -f $F/TRIAL$n ] && mkdir -p $last/STICK_TRIAL && cp $F/TRIAL$n $last/STICK_TRIAL/001122aabbcc
        [ -n "$OWN_START" ] && sed "s#^job2() {#job2() { say \"start script of slot $n\"#" $F/script.sh > $last/stick/start_6170.sh ;;
*part4*) mkdir -p $last; cp -a $F/data/. $last/ 2>/dev/null; echo " $last " >> $F/proc/mounts ;;
esac
exit 0
EOF
# chroot: the register read (our Python in the system, /dev/mem on its
# input) and the file system tools
cat > $T/bin/chroot <<'EOF'
#!/bin/sh
case "$2" in
*/python3) echo "chroot $1 $2 $3" >> $F/calls; [ -f $F/cur ] && cat $F/cur ;;
*) echo "chroot $*" >> $F/calls ;;
esac
exit 0
EOF
# a device node: a copy of the stand-in file for that partition
printf '#!/bin/sh\necho "mknod ${1##*/} $3:$4" >> $F/calls\ncp $F/dev/sda$4 $1\n' > $T/bin/mknod
# fdisk w: the kernel takes the size in the table (entry 4, offset 506)
# hexdump (not on every PC), in the two forms the script uses:
# -v -e '1/4 "%u"' and -v -e '2/1 "%02x"'
cat > $T/bin/hexdump <<'EOF'
#!/bin/sh
case "$3" in
*%u*) od -An -tu4 | tr -d ' \n' ;;
*) od -An -tx1 | tr -d ' \n' ;;
esac
EOF
cat > $T/bin/fdisk <<'EOF'
#!/bin/sh
echo "fdisk $*" >> $F/calls
dd if=$1 bs=1 skip=506 count=4 2>/dev/null | PATH=$(dirname $0):$PATH hexdump -v -e '1/4 "%u"' > $F/sys/block/sda/sda4/size
EOF
cat > $T/bin/umount <<'EOF'
#!/bin/sh
echo "umount $*" >> $F/calls
[ -L "$1" ] && rm "$1" && mkdir "$1"
exit 0
EOF
for s in chown sync; do printf '#!/bin/sh\necho "%s $*" >> $F/calls\n' $s > $T/bin/$s; done
printf '#!/bin/sh\nexit 0\n' > $T/bin/ps
cat > $T/bin/sleep <<'EOF'
#!/bin/sh
# no waiting; the third "sleep 2" of the watch loop pulls the stick
# Sindoh's update script unmounts partition 1 once our script has returned
[ "$1" = 1 ] && [ -e $F/unmount1 ] && sed -i '/sda1 /d' $F/proc/mounts
if [ "$1" = 2 ] && [ -e $F/watching ]; then
    n=$(( $(cat $F/watching) + 1 )); echo $n > $F/watching
    [ $n -ge 3 ] && rm -rf $F/sys/block/sda/sda2 $F/sys/block/sda/sda3
fi
exit 0
EOF
chmod 755 $T/bin/*

# a partition start with our magic and label
oursb() { dd if=/dev/zero of=$1 bs=2048 count=1 2>/dev/null; printf '\123\357' | dd of=$1 bs=1 seek=1080 conv=notrunc 2>/dev/null; printf $2 | dd of=$1 bs=1 seek=1144 conv=notrunc 2>/dev/null; }
run() {     # $1 = case, $2 = model ID, $3 = firmware line, $4 = kernel, $5 = keep (the same printer again)
    F=$T/$1; export F
    if [ -z "$5" ]; then
        mkdir -p $F/sys/class/net/eth0 $F/sys/block/sda/sda2 $F/proc $F/dev $F/tmp $F/mnt/sda1 $F/app $F/data/printers $F/etc
        echo "00:11:22:aa:bb:cc" > $F/sys/class/net/eth0/address
        : > $F/app/upc.ko; mkdir -p $F/app/nvram; : > $F/app/nvram/karas.db
        printf '#!/bin/sh\necho "tinydebug $*" >> %s/calls\n' "$F" > $F/app/tinydebug; chmod 755 $F/app/tinydebug
    else
        rm -rf $F/tmp/k_usb/started $F/tmp/k_usb/root $F/slot2 $F/slot3
        mkdir -p $F/sys/block/sda/sda2
        rm -rf $F/data; cp -a $F/tmp/k_usb/data $F/data; rm -rf $F/tmp/k_usb/data
    fi
    [ -n "$NODATA" ] && rm -rf $F/data/printers
    echo "$2" > $F/tli
    : > $F/dev/mem
    echo "-15|20|30|50" > $F/offsets
    echo "export VER='$3'" > $F/snapshot_version.sh
    printf '#!/bin/sh\necho %s\n' "$4" > $T/bin/uname; chmod 755 $T/bin/uname
    oursb $F/dev/sda2 klip-root; [ -e $F/STICK_SLOT3 ] && oursb $F/dev/sda3 klip-root || : > $F/dev/sda3
    [ -e $F/dev/sda4 ] || : > $F/dev/sda4
    for n in 2 3 4; do mkdir -p $F/sys/block/sda/sda$n; echo 8:$n > $F/sys/block/sda/sda$n/dev; done
    echo "$F/dev/sda1 $F/mnt/sda1 vfat rw 0 0" > $F/proc/mounts
    echo 0 > $F/watching
    sed -e "s#/sys/#$F/sys/#g" -e "s#/proc/mounts#$F/proc/mounts#g" -e "s#^W=/tmp/k_usb#W=$F/tmp/k_usb#" \
        -e "s#/dev/sd#$F/dev/sd#g" -e "s#< /dev/mem#< $F/dev/mem#" -e "s#/updating_#$F/updating_#g" -e "s#/snapshot_version.sh#$F/snapshot_version.sh#" \
        -e "s#/app/#$F/app/#g" -e "s#/etc/dp200-boot.sh#$F/etc/dp200-boot.sh#" -e "s#/DEBUG_MACHINE#$F/DEBUG_MACHINE#" \
        -e 's#^N=\${D.*#N=sda#' \
        -e 's#^job < /dev/null > /dev/null 2>&1 &#job < /dev/null#' \
        $HERE/unmistakable_klipper_portable.sh > $F/script.sh
    : > $F/calls
    PATH=$T/bin:$PATH sh $F/script.sh $F/mnt/sda1/${FOLDER:-_update_rodin} > $F/out 2>&1
    L=$F/tmp/k_usb/log
    P=$F/tmp/k_usb/data/printers/001122aabbcc
    C=$F/tmp/k_usb/root/home/klipper/printer_data/config
}

K=3.2.0-g67a8e16
# ---- a DP200Q
run dp200 3DP200Q RODIN_200730_2 $K
check "DP200: model found" "grep -q 'model: 3DP200Q -> dp200' $L"
check "DP200: new printer folder, by MAC" "[ -f $P/printer_data/config/printer.cfg ] && grep -q 'new printer folder' $L"
check "DP200: MODEL written" "grep -q '^3DP200Q RODIN_200730_2' $P/MODEL"
check "DP200: folder bound onto printer_data" "grep -q 'mount -o bind .*printers/001122aabbcc/printer_data .*root/home/klipper/printer_data' $F/calls"
check "DP200: model file and model ID" "grep -q 'dp200_model_dp200.cfg' $C/dp200_model.cfg && grep -q '^model=3DP200Q' $F/tmp/k_usb/root/etc/dp200/model"
check "DP200: settings folder has the start files and is bound over etc/dp200" "[ -x $P/etc_dp200/rc.dp200 ] && grep -q 'mount -o bind .*printers/001122aabbcc/etc_dp200 .*root/etc/dp200' $F/calls"
check "DP200: its own upctool back in usr/local/bin (the 6270 start leaves another build there)" "grep -q 'dp200 build' $F/tmp/k_usb/root/usr/local/bin/upctool"
check "DP200: on_nand removed" "[ ! -e $F/tmp/k_usb/root/etc/dp200/on_nand ]"
# X -15: (100 - 15) * 255 / 200 = 108.375 -> 109 -> 109.25 / 255 = 0.4284; E 50: 191.25 -> 192 -> 0.7539
check "DP200: motor currents from the database" "grep -A2 'motor_current_x' $C/dp200_machine.cfg | grep -q 'value: 0.4284' && grep -A2 'motor_current_e' $C/dp200_machine.cfg | grep -q 'value: 0.7539'"
check "DP200: stock stopped in order, then our start with RAM run files" "[ \"\$(grep -n -e tinydebug -e 'dp200-start stub' $F/calls | cut -d: -f2- | tr '\n' ';')\" = 'tinydebug wdt disable;dp200-start stub: RUN=$F/tmp/k_usb/run;' ]"
check "DP200: an image-sized stick is not grown" "grep -q 'grow: partition 4 is not our data partition' $L && ! grep -q -e fdisk -e e2fsck $F/calls"
check "DP200: stick pulled: cores held from the RAM copy" "grep -q 'the stick is gone' $L && grep -q '^upctool --force stop' $F/calls"
# ---- the same printer again, with a newer system and an owner's change
echo "owner edit" > $F/tmp/k_usb/data/printers/001122aabbcc/printer_data/config/printer.cfg
echo "system dp200_macros.cfg v1" > $F/tmp/k_usb/data/printers/001122aabbcc/printer_data/config/dp200_macros.cfg
echo "owner network" > $F/tmp/k_usb/data/printers/001122aabbcc/etc_dp200/wpa_supplicant.conf
echo "old start file" > $F/tmp/k_usb/data/printers/001122aabbcc/etc_dp200/rc.dp200
run dp200 3DP200Q RODIN_200730_2 $K keep
check "again: the owner's network settings kept, the start file renewed" "grep -q 'owner network' $P/etc_dp200/wpa_supplicant.conf && ! grep -q 'old start file' $P/etc_dp200/rc.dp200"
check "again: no new folder" "! grep -q 'new printer folder' $F/out && grep -q 'printer folder: printers/001122aabbcc' $L"
check "again: the owner's printer.cfg kept" "grep -q 'owner edit' $P/printer_data/config/printer.cfg"
check "again: the system's files brought along" "grep -q 'v2' $P/printer_data/config/dp200_macros.cfg"
# ---- a larger stick: the table first, then the file system from our system
fakestick() {    # $1 = case, $2 = partition 4 sectors in the table, $3 = file system blocks (4 KiB), $4 = stick sectors
    F=$T/$1; mkdir -p $F/dev $F/sys/block/sda/sda4
    python3 - $F $2 $3 <<'PYEOF'
import struct, sys
f, size, blocks = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])
mbr = bytearray(512); struct.pack_into('<I', mbr, 506, size); open(f + '/dev/sda', 'wb').write(mbr)
sb = bytearray(2048); struct.pack_into('<I', sb, 1028, blocks); struct.pack_into('<I', sb, 1048, 2)
sb[1080:1082] = b'\x53\xef'; sb[1144:1153] = b'klip-data'; open(f + '/dev/sda4', 'wb').write(sb)
PYEOF
    echo $4 > $F/sys/block/sda/size; echo 2048000 > $F/sys/block/sda/sda4/start; echo $2 > $F/sys/block/sda/sda4/size
    : > $F/unmount1
}
# 1000 MB partition and file system on a stick with 3000 MB after its start
fakestick big 2048000 256000 8192000
run big 3DP200Q RODIN_200730_2 $K
check "larger stick: table entry rewritten to the end of the stick" "grep -q 'grow: partition 4 from 1000 MB to 3000 MB' $L && [ \"\$(dd if=$F/dev/sda bs=1 skip=506 count=4 2>/dev/null | PATH=$T/bin:\$PATH hexdump -v -e '1/4 \"%u\"')\" = 6144000 ]"
check "larger stick: the table before our system is mounted, the file system before partition 4 is" "[ \"\$(grep -n -e '^fdisk' -e '^mount .*part2' -e 'chroot .*e2fsck -fy /tmp/klip_part4' -e 'chroot .*resize2fs /tmp/klip_part4' -e '^mount .*part4' $F/calls | cut -d: -f2 | cut -d' ' -f1 | tr '\n' ' ')\" = 'fdisk mount mount chroot chroot mount ' ]"
check "larger stick: grown, /proc mounted for it and released, node removed, then started" "grep -q 'grow: file system from 1000 MB to 3000 MB' $L && grep -q 'grow: done' $L && grep -q 'mount -t proc proc' $F/calls && [ ! -e $F/tmp/k_usb/root/tmp/klip_part4 ] && grep -q 'dp200-start stub' $F/calls"
# the table was grown at an earlier start, the file system was not
fakestick half 6144000 256000 8192000
run half 3DP200Q RODIN_200730_2 $K
check "table already grown: only the file system" "! grep -q '^fdisk' $F/calls && grep -q 'grow: file system from 1000 MB to 3000 MB' $L && grep -q 'grow: done' $L"
# the table disagrees with the kernel
fakestick odd4 2048000 256000 8192000; echo 2000000 > $F/sys/block/sda/sda4/size
run odd4 3DP200Q RODIN_200730_2 $K
check "table and kernel disagree: not grown, still started" "grep -q 'partition table does not match the kernel' $L && ! grep -q '^fdisk' $F/calls && grep -q 'dp200-start stub' $F/calls"
# partition 1 stays mounted
fakestick busy 2048000 256000 8192000; rm $F/unmount1
run busy 3DP200Q RODIN_200730_2 $K
check "stick still mounted: not grown, still started" "grep -q 'the stick is still mounted: not grown' $L && ! grep -q '^fdisk' $F/calls && grep -q 'dp200-start stub' $F/calls"
# ---- a new version in the second place, then one that is given up
two() { F=$T/$1; mkdir -p $F; printf 'seq=0\nstate=good\n' > $F/STICK_SLOT2; printf 'seq=1\nstate=new\n' > $F/STICK_SLOT3; echo $2 > $F/TRIAL3; }
trial() { cat $F/slot3/STICK_TRIAL/001122aabbcc; }
export OWN_START=1
two newB 0; run newB 3DP200Q RODIN_200730_2 $K
check "a new version in the other place: started, counted, by its own start script, once" "grep -q 'slot 3: a new version, start 1 of 3' $L && [ \"\$(trial)\" = 1 ] && [ \"\$(grep -c 'start script of slot 3' $L)\" = 1 ] && [ \"\$(grep -c 'dp200-start stub' $F/calls)\" = 1 ] && [ \"\$(grep -c 'model: 3DP200Q -> dp200' $L)\" = 1 ]"
check "the stick pulled while the second place runs: cores held" "grep -q '^upctool --force stop' $F/calls"
two fell 3; run fell 3DP200Q RODIN_200730_2 $K
check "after three starts without success: the older one" "grep -q 'slot 3 did not come up in 3 starts: slot 2 instead' $L && grep -q 'start script of slot 2' $L && grep -q 'dp200-start stub' $F/calls"
two tmcB 0; mkdir -p $F/sys/class/gpio/gpio64; echo 0 > $F/sys/class/gpio/gpio64/value; echo 0 > $F/sys/class/gpio/gpio64/active_low; echo "199/1 199/1 130/70 199/1" > $F/cur
FOLDER=_update_rodin_up run tmcB 3D1AH RODUP_200730_4 $K
check "3DWOX 1 through the second place's start script: board found, started" "grep -q 'model: 3D1AH -> 3dwox1 (trinamic board)' $L && grep -q 'dp200-start stub' $F/calls"
two refuse 1; mkdir -p $F/sys/class/gpio/gpio64; echo 1 > $F/sys/class/gpio/gpio64/value; echo 0 > $F/sys/class/gpio/gpio64/active_low; echo "199/1 199/1 130/70 199/1" > $F/cur
FOLDER=_update_rodin_up run refuse 3D1AH RODUP_200730_4 $K
check "a start this printer refuses (board not certain) does not count against the version" "grep -q 'driver board cannot be told for certain' $L && [ \"\$(trial)\" = 1 ] && ! grep -q 'dp200-start' $F/calls"
two nopy 1; mkdir -p $F/sys/class/gpio/gpio64; echo 0 > $F/sys/class/gpio/gpio64/value; echo 0 > $F/sys/class/gpio/gpio64/active_low
FOLDER=_update_rodin_up run nopy 3D1AH RODUP_200730_4 $K
check "currents not readable (this version's Python?): the start counts" "grep -q 'driver board cannot be told for certain' $L && [ \"\$(trial)\" = 2 ]"
OWN_START=
# ---- no usable data partition: the printer's folder in the system partition
NODATA=1 run nodata 3DP200Q RODIN_200730_2 $K
check "no data partition: the folder is made in the system partition and bound" "grep -q 'folder is made in the system partition' $L && [ -f $F/tmp/k_usb/root/printers/001122aabbcc/printer_data/config/printer.cfg ] && grep -q 'mount -o bind .*root/printers/001122aabbcc/printer_data .*root/home/klipper/printer_data' $F/calls && grep -q 'dp200-start stub' $F/calls"
# ---- a DP201: its own printer.cfg at the first start
run dp201 3DP201K RODIN_200730_2 $K
check "DP201: model and its printer.cfg" "grep -q 'model: 3DP201K -> dp201' $L && grep -q 'printer_dp201.cfg' $C/printer.cfg"
# ---- refusals: nothing is stopped
run unknown 3DX999 RODIN_200730_2 $K
check "unknown model ID: stock stays" "grep -q 'unknown model ID (3DX999): stock stays' $L && ! grep -q -e tinydebug -e 'dp200-start' $F/calls"
run line1 3D1Q RODIN_200730_2 $K
check "3DWOX 1 ID on DP200 firmware: stock stays" "grep -q 'model ID 3D1Q does not go with firmware RODIN_200730_2: stock stays' $L && ! grep -q -e tinydebug -e 'dp200-start' $F/calls"
FOLDER=_update_rodin_up
run line2 3DP200Q RODUP_220111_1 $K
check "DP200 ID on 3DWOX 1 firmware: stock stays" "grep -q 'model ID 3DP200Q does not go with firmware RODUP_220111_1: stock stays' $L && ! grep -q -e tinydebug -e 'dp200-start' $F/calls"
# ---- a 3DWOX 1: the board from the pin and stock's current counts
up() {      # $1 = case, $2 = pin value, $3 = active_low, $4 = counts X Y Z E
    F=$T/$1; mkdir -p $F/sys/class/gpio/gpio64
    [ -n "$2" ] && echo "$2" > $F/sys/class/gpio/gpio64/value
    echo "$3" > $F/sys/class/gpio/gpio64/active_low
    [ -n "$4" ] && echo "$4" > $F/cur
    run $1 3D1Q RODUP_220111_1 $K
}
stays() { grep -q 'driver board cannot be told for certain' $L && ! grep -q -e tinydebug -e 'dp200-start' $F/calls; }
up tmc 0 0 "199/1 199/1 130/70 199/1"
check "3DWOX 1, TMC2224: board found, started" "grep -q 'model: 3D1Q -> 3dwox1 (trinamic board)' $L && grep -q 'dp200-start stub' $F/calls"
check "3DWOX 1, TMC2224: its board file, its printer.cfg, the DP200 model file" "grep -q '3dwox1_board_trinamic.cfg' $C/3dwox1_board.cfg && grep -q 'include 3dwox1_board.cfg' $C/printer.cfg && grep -q 'dp200_model_dp200.cfg' $C/dp200_model.cfg"
check "3DWOX 1, TMC2224: no currents from the database" "[ ! -e $C/dp200_machine.cfg ] && ! grep -q 'karas.db motor offsets' $L"
check "3DWOX 1, TMC2224: the read went through the system's Python" "grep -q 'chroot .*/k_usb/root /usr/bin/python3 -I' $F/calls"
check "3DWOX 1: files in the printer folder" "[ -f $P/printer_data/config/3dwox1_printer.cfg ] && [ -f $P/printer_data/config/printer_3dwox1.cfg ] && grep -q '^3D1Q RODUP_220111_1' $P/MODEL"
echo "owner edit [include 3dwox1_printer.cfg]" > $F/tmp/k_usb/data/printers/001122aabbcc/printer_data/config/printer.cfg
run tmc 3D1Q RODUP_220111_1 $K keep
check "3DWOX 1 again: the owner's printer.cfg kept" "grep -q 'owner edit' $P/printer_data/config/printer.cfg && grep -q 'trinamic' $C/3dwox1_board.cfg"
up tmcz 0 0 "199/1 199/1 199/1 199/1"
check "3DWOX 1, TMC2224 before Z has moved (Z 199): board found" "grep -q '(trinamic board)' $L"
up a4982 1 0 "85/115 120/80 130/70 150/50"
check "3DWOX 1, A4982: board found, started" "grep -q 'model: 3D1Q -> 3dwox1 (allegro board)' $L && grep -q 'dp200-start stub' $F/calls"
check "3DWOX 1, A4982: its board file and the database currents" "grep -q '3dwox1_board_allegro.cfg' $C/3dwox1_board.cfg && grep -A2 'motor_current_x' $C/dp200_machine.cfg | grep -q 'value: 0.4284'"
up inv 1 1 "199/1 199/1 130/70 199/1"
check "3DWOX 1: an inverted pin setting is followed (1 read as 0)" "grep -q '(trinamic board)' $L"
up dis1 1 0 "199/1 199/1 130/70 199/1"
check "pin says A4982, currents say TMC2224: stock stays" "stays"
check "the refusal's log is on the stick, with both readings" "grep -q 'select pin (GPIO 64) 1; stock.s current counts X Y Z E: 199/1 199/1 130/70 199/1' $F/slot2/var/log/k_usb_last.log"
up dis2 0 0 "85/115 120/80 130/70 150/50"
check "pin says TMC2224, currents say A4982: stock stays" "stays"
up nocur 0 0 ""
check "currents not readable: stock stays" "stays"
up nopin "" 0 "199/1 199/1 130/70 199/1"
check "pin not readable: stock stays" "stays"
up odd 0 0 "199/1 199/1 130/70 0/0"
check "a current output that is not stock's (period not 200): stock stays" "stays"
FOLDER=
run kern 3DP200Q RODIN_170117_1 3.2.0-other
check "another kernel: nothing done" "grep -q 'kernel 3.2.0-other, not' $L && [ ! -s $F/calls ]"
F=$T/inst; mkdir -p $F/etc; : > $F/etc/dp200-boot.sh
run inst 3DP200Q RODIN_200730_2 $K
check "our system installed: nothing done" "grep -q 'our system is installed on this printer' $L && [ ! -s $F/calls ]"
F=$T/dp201; export F; : > $F/calls
PATH=$T/bin:$PATH sh $F/script.sh $F/mnt/sda1/_update_rodin > $F/out2 2>&1
check "second call: nothing done" "grep -q 'already started in this power cycle' $F/out2 && [ ! -s $F/calls ]"
[ $fail = 0 ] && echo "PASS" || echo "FAILED"
exit $fail
