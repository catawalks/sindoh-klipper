#!/bin/sh
# 3DWOX 1X (or 7X/5X) run-from-USB stick: build the disk image the tester
# writes to a stick. Runs on a Linux PC or in WSL; no loop device and no
# mount needed.
#
#   sh build_stick_image.sh ROOT.tar.gz HOOK.she OUT.img [SIZE_MB]
#   STICK_MODEL=7x FW_DIR=DIR sh build_stick_image.sh ROOT.tar.gz HOOK.she OUT.img [SIZE_MB]
#
# 7x: the same root (made from a 1X's), with the 7X's configs
# (klipper/config/x7, its look-only bringup/x7_stage4.cfg) put into
# stage/, and the firmware from FW_DIR: klipper_x7_fm.bin (fork
# config/x7_fm.config) and klipper_x1_io.bin (fork config/x1_io.config, from
# 2026-11-30 on: the chamber's ADC input 10). HOOK.she is then the one
# pack_usb.py --model 7x made. Labels KLIPPER7X / klipper7x, folder
# _update_rodin_h, README_stick_7x.txt.
#
#   ROOT.tar.gz  the clean root made by make_stick_root.sh and passed by
#                check_stick_root.py
#   HOOK.she     _update_rodin_1x/unmistakable_klipper_usb.she from pack_usb.py
#   SIZE_MB      size of the image (default 1800: fits a "2 GB" stick; the first
#                start grows partition 2 to the end of a bigger stick)
#
# Layout: MBR; partition 1 FAT32, 64 MB, label KLIPPER1X, with
# _update_rodin_1x/unmistakable_klipper_usb.she and README.txt; partition 2
# ext4, the rest, label klipper1x, our root with the marker file
# KLIPPER_USB (one line: build date and the Klipper fork's commit).
#
# Needs: sfdisk, mkfs.vfat, mtools (mmd, mcopy), mke2fs with -d, tar, and
# either root or fakeroot (file owners and device nodes in the root must
# survive). It never uses sudo: run it as root in WSL, or install fakeroot.
set -e
ROOTTAR=${1:?usage: build_stick_image.sh ROOT.tar.gz HOOK.she OUT.img [SIZE_MB]}
HOOK=${2:?}; OUT=${3:?}; SIZE=${4:-1800}
HERE=$(cd "$(dirname "$0")" && pwd)
CFGS=$HERE/../../../klipper/config
case "${STICK_MODEL:-1x}" in
1x) L1=KLIPPER1X; L2=klipper1x; FOLDER=_update_rodin_1x; README=README_stick.txt ;;
7x) L1=KLIPPER7X; L2=klipper7x; FOLDER=_update_rodin_h; README=README_stick_7x.txt
    for f in klipper_x7_fm.bin klipper_x1_io.bin; do
        [ -f "$FW_DIR/$f" ] || { echo "7x: FW_DIR must hold $f"; exit 1; }
    done ;;
*) echo "STICK_MODEL: 1x or 7x"; exit 1 ;;
esac
for t in sfdisk mkfs.vfat mmd mcopy mke2fs tar dd; do
    command -v $t >/dev/null || { echo "missing tool: $t"; exit 1; }
done
if [ "$(id -u)" = 0 ]; then FR=""; else
    FR=""
    for f in fakeroot fakeroot-tcp; do          # WSL 1 has no SysV IPC: only the TCP flavor works there
        command -v $f >/dev/null && $f true 2>/dev/null && { FR=$f; break; }
    done
    [ -n "$FR" ] || { echo "run as root or install a working fakeroot"; exit 1; }
fi
W=$(mktemp -d)
trap 'rm -rf "$W"' EXIT
P1MB=64
P2MB=$((SIZE - P1MB - 1))
echo "== partition 1 (FAT32, $P1MB MB)"
dd if=/dev/zero of=$W/p1.img bs=1M count=$P1MB status=none
mkfs.vfat -F 32 -n $L1 $W/p1.img >/dev/null
mmd -i $W/p1.img ::$FOLDER
mcopy -i $W/p1.img "$HOOK" ::$FOLDER/unmistakable_klipper_usb.she
[ -f $HERE/$README ] && mcopy -i $W/p1.img $HERE/$README ::README.txt
echo "== partition 2 (ext4, $P2MB MB)"
STAMP="built $(date -u +%Y-%m-%d) from $(basename "$ROOTTAR")"
$FR sh -c "
    set -e
    mkdir $W/root
    tar -xzf '$ROOTTAR' -C $W/root
    for d in proc sys dev run tmp var/log var/tmp root; do mkdir -p $W/root/\$d; done
    chmod 1777 $W/root/tmp $W/root/var/tmp
    echo '$STAMP' > $W/root/KLIPPER_USB
    # owner-specific leftovers a root in use can still hold: recordings, build
    # files, staged configs, saved variables, Moonraker's identity, DNS setting
    rm -f $W/root/stage/*.log $W/root/stage/rootfs.tar.gz $W/root/stage/movewatch* $W/root/stage/regwatch*
    rm -f $W/root/home/klipper/printer_data/config/printer.cfg.* $W/root/home/klipper/printer_data/config/*variables.cfg
    rm -rf $W/root/home/klipper/printer_data/.moonraker.uuid $W/root/home/klipper/printer_data/certs $W/root/home/klipper/printer_data/misc
    : > $W/root/etc/resolv.conf
    # the user config a first start gets: this checkout's template, never a copy in use
    cp $CFGS/x1/printer.cfg $W/root/stage/printer.cfg
    if [ '${STICK_MODEL:-1x}' = 7x ]; then
        for f in x7_printer.cfg x7_macros.cfg x7_thermistors.cfg x7_model_7x.cfg x7_model_5x.cfg; do cp $CFGS/x7/\$f $W/root/stage/; done
        cp $CFGS/x7/printer.cfg $W/root/stage/x7_user_printer.cfg
        cp $CFGS/x7/bringup/x7_stage4.cfg $W/root/stage/
        mkdir -p $W/root/stage/fw
        cp '$FW_DIR/klipper_x7_fm.bin' '$FW_DIR/klipper_x1_io.bin' $W/root/stage/fw/
    fi
    # git checkouts on the stick: files keep their times but get new inode
    # numbers and change times, and git would then read every file again at
    # each git describe --dirty (Klipper does that at start: 4.5 minutes on
    # a slow stick, first test 2026-11-29). Compare time and size only.
    for g in $W/root/home/klipper/*/.git; do
        if [ -f \$g/config ]; then printf '[core]\n\tcheckStat = minimal\n\ttrustctime = false\n' >> \$g/config; fi
    done
    # the start scripts as they are in this checkout (the root in use can hold older ones)
    for f in x1_boot.sh x1_machine_cfg.sh x1_web.sh x1_stage4.sh x1_stop.sh x7_machine_cfg.sh x2_machine_cfg.sh; do cp $HERE/../\$f $W/root/stage/\$f; chmod 755 $W/root/stage/\$f; done
    cp $HERE/../../display/dp200_screen.py $W/root/usr/local/bin/dp200_screen.py
    cp $HERE/../../display/printer_name.py $W/root/usr/local/bin/printer_name.py; chmod 755 $W/root/usr/local/bin/printer_name.py
    [ -f $W/root/stage/x1_boot.sh ] || { echo 'no stage/x1_boot.sh in the root archive'; exit 1; }
    mke2fs -q -t ext4 -L $L2 -O ^metadata_csum,^64bit,^orphan_file -d $W/root $W/p2.img ${P2MB}M
"
[ -s $W/p2.img ] || { echo "partition 2 was not made (see the lines above)"; exit 1; }
echo "== disk image"
dd if=/dev/zero of="$OUT" bs=1M count=$SIZE status=none
printf 'label: dos\n2048,%s,c\n%s,,83\n' $((P1MB * 2048)) $((2048 + P1MB * 2048)) | sfdisk -q "$OUT"
dd if=$W/p1.img of="$OUT" bs=1M seek=1 conv=notrunc status=none
dd if=$W/p2.img of="$OUT" bs=1M seek=$((1 + P1MB)) conv=notrunc status=none
sfdisk -l "$OUT" | tail -n 3
echo "done: $OUT ($STAMP)"
