#!/bin/sh
# 3DWOX 1X run-from-USB stick: build the disk image the tester writes to a
# stick. Runs on a Linux PC or in WSL; no loop device and no mount needed.
#
#   sh build_stick_image.sh ROOT.tar.gz HOOK.she OUT.img [SIZE_MB]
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
mkfs.vfat -F 32 -n KLIPPER1X $W/p1.img >/dev/null
mmd -i $W/p1.img ::_update_rodin_1x
mcopy -i $W/p1.img "$HOOK" ::_update_rodin_1x/unmistakable_klipper_usb.she
[ -f $HERE/README_stick.txt ] && mcopy -i $W/p1.img $HERE/README_stick.txt ::README.txt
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
    cp $HERE/../../../klipper/config/x1/printer.cfg $W/root/stage/printer.cfg
    # git checkouts on the stick: files keep their times but get new inode
    # numbers and change times, and git would then read every file again at
    # each git describe --dirty (Klipper does that at start: 4.5 minutes on
    # a slow stick, first test 2026-11-29). Compare time and size only.
    for g in $W/root/home/klipper/*/.git; do
        if [ -f \$g/config ]; then printf '[core]\n\tcheckStat = minimal\n\ttrustctime = false\n' >> \$g/config; fi
    done
    # the start scripts as they are in this checkout (the root in use can hold older ones)
    for f in x1_boot.sh x1_machine_cfg.sh x1_web.sh; do cp $HERE/../\$f $W/root/stage/\$f; chmod 755 $W/root/stage/\$f; done
    cp $HERE/../../display/dp200_screen.py $W/root/usr/local/bin/dp200_screen.py
    [ -f $W/root/stage/x1_boot.sh ] || { echo 'no stage/x1_boot.sh in the root archive'; exit 1; }
    mke2fs -q -t ext4 -L klipper1x -O ^metadata_csum,^64bit,^orphan_file -d $W/root $W/p2.img ${P2MB}M
"
[ -s $W/p2.img ] || { echo "partition 2 was not made (see the lines above)"; exit 1; }
echo "== disk image"
dd if=/dev/zero of="$OUT" bs=1M count=$SIZE status=none
printf 'label: dos\n2048,%s,c\n%s,,83\n' $((P1MB * 2048)) $((2048 + P1MB * 2048)) | sfdisk -q "$OUT"
dd if=$W/p1.img of="$OUT" bs=1M seek=1 conv=notrunc status=none
dd if=$W/p2.img of="$OUT" bs=1M seek=$((1 + P1MB)) conv=notrunc status=none
sfdisk -l "$OUT" | tail -n 3
echo "done: $OUT ($STAMP)"
