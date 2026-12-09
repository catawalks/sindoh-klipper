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
# cycle, the stick pulled.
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
*sda3*) C=$last/home/klipper/printer_data/config
        mkdir -p $last/dp200 $last/etc/dp200 $last/var/log $C $last/home/klipper/printer_data/gcodes
        echo "test system" > $last/KLIPPER_USB
        printf '#!/bin/sh\necho "dp200-start stub: RUN=$DP200_RUN" >> %s/calls\n' "$F" > $last/dp200/dp200-start.sh
        printf '#!/bin/sh\n' > $last/etc/dp200/rc.dp200; chmod 755 $last/etc/dp200/rc.dp200
        printf '#!/bin/sh\necho "upctool $*" >> %s/calls\n' "$F" > $last/dp200/upctool
        : > $last/etc/dp200/on_nand
        for f in dp200_printer.cfg dp200_macros.cfg dp200_model_dp200.cfg dp200_model_dp201.cfg dp200_model_dp203.cfg printer_dp201.cfg dp200_moonraker.conf \
                 3dwox1_printer.cfg 3dwox1_board_trinamic.cfg 3dwox1_board_allegro.cfg; do echo "system $f v2" > $C/$f; done
        printf '[include 3dwox1_printer.cfg]\n[include 3dwox1_board.cfg]\n' > $C/printer_3dwox1.cfg
        echo "template printer.cfg" > $C/printer.cfg
        echo " $last " >> $F/proc/mounts ;;
*sda4*) mkdir -p $last; cp -a $F/data/. $last/ 2>/dev/null; echo " $last " >> $F/proc/mounts ;;
esac
exit 0
EOF
# the register read: our Python in the system, /dev/mem on its input
printf '#!/bin/sh\necho "chroot $1 $2 $3" >> $F/calls\n[ -f $F/cur ] && cat $F/cur\n' > $T/bin/chroot
for s in chown umount sync; do printf '#!/bin/sh\necho "%s $*" >> $F/calls\n' $s > $T/bin/$s; done
printf '#!/bin/sh\nexit 0\n' > $T/bin/ps
cat > $T/bin/sleep <<'EOF'
#!/bin/sh
# no waiting; the third "sleep 2" of the watch loop pulls the stick
if [ "$1" = 2 ] && [ -e $F/watching ]; then
    n=$(( $(cat $F/watching) + 1 )); echo $n > $F/watching
    [ $n -ge 3 ] && rm -rf $F/sys/block/sda/sda3
fi
exit 0
EOF
chmod 755 $T/bin/*

run() {     # $1 = case, $2 = model ID, $3 = firmware line, $4 = kernel, $5 = keep (the same printer again)
    F=$T/$1; export F
    if [ -z "$5" ]; then
        mkdir -p $F/sys/class/net/eth0 $F/sys/block/sda/sda3 $F/proc $F/dev $F/tmp $F/mnt/sda1 $F/app $F/data/printers $F/etc
        echo "00:11:22:aa:bb:cc" > $F/sys/class/net/eth0/address
        : > $F/app/upc.ko; mkdir -p $F/app/nvram; : > $F/app/nvram/karas.db
        printf '#!/bin/sh\necho "tinydebug $*" >> %s/calls\n' "$F" > $F/app/tinydebug; chmod 755 $F/app/tinydebug
    else
        rm -rf $F/tmp/k_usb/started $F/tmp/k_usb/root
        mkdir -p $F/sys/block/sda/sda3
        rm -rf $F/data; cp -a $F/tmp/k_usb/data $F/data; rm -rf $F/tmp/k_usb/data
    fi
    echo "$2" > $F/tli
    : > $F/dev/mem
    echo "-15|20|30|50" > $F/offsets
    echo "export VER='$3'" > $F/snapshot_version.sh
    printf '#!/bin/sh\necho %s\n' "$4" > $T/bin/uname; chmod 755 $T/bin/uname
    : > $F/dev/sda3; : > $F/dev/sda4
    echo "$F/dev/sda1 $F/mnt/sda1 vfat rw 0 0" > $F/proc/mounts
    echo 0 > $F/watching
    sed -e "s#/sys/#$F/sys/#g" -e "s#/proc/mounts#$F/proc/mounts#g" -e "s#^W=/tmp/k_usb#W=$F/tmp/k_usb#" \
        -e "s#/dev/sd#$F/dev/sd#g" -e "s#< /dev/mem#< $F/dev/mem#" -e "s#/updating_#$F/updating_#g" -e "s#/snapshot_version.sh#$F/snapshot_version.sh#" \
        -e "s#/app/#$F/app/#g" -e "s#/etc/dp200-boot.sh#$F/etc/dp200-boot.sh#" -e "s#/DEBUG_MACHINE#$F/DEBUG_MACHINE#" \
        -e 's#\[ ! -b \${D}3 \]#[ ! -e ${D}3 ]#' -e 's#\[ -b \${D}4 \]#[ -e ${D}4 ]#' -e 's#^N=\${D.*#N=sda#' \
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
check "DP200: on_nand removed" "[ ! -e $F/tmp/k_usb/root/etc/dp200/on_nand ]"
# X -15: (100 - 15) * 255 / 200 = 108.375 -> 109 -> 109.25 / 255 = 0.4284; E 50: 191.25 -> 192 -> 0.7539
check "DP200: motor currents from the database" "grep -A2 'motor_current_x' $C/dp200_machine.cfg | grep -q 'value: 0.4284' && grep -A2 'motor_current_e' $C/dp200_machine.cfg | grep -q 'value: 0.7539'"
check "DP200: stock stopped in order, then our start with RAM run files" "[ \"\$(grep -n -e tinydebug -e 'dp200-start stub' $F/calls | cut -d: -f2- | tr '\n' ';')\" = 'tinydebug wdt disable;dp200-start stub: RUN=$F/tmp/k_usb/run;' ]"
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
check "the refusal's log is on the stick, with both readings" "grep -q 'select pin (GPIO 64) 1; stock.s current counts X Y Z E: 199/1 199/1 130/70 199/1' $F/tmp/k_usb/root/var/log/k_usb_last.log"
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
