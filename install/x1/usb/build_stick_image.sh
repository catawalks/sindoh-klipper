#!/bin/sh
# The all-models run-from-USB stick (docs/usb_stick_all_models.md): build
# the disk image that is written to a stick. Runs on a Linux PC or in WSL;
# no loop device and no mount needed.
#
#   sh build_stick_image.sh HF_ROOT.tar.gz EL_ROOT.tar.gz SHE_DIR OUT.img
#
#   HF_ROOT.tar.gz  the clean armhf root (1X, 2X, 7X, 5X) made by
#                   make_stick_root.sh on a 1X and passed by
#                   check_stick_root.py
#   EL_ROOT.tar.gz  the armel root (DP200 family, 3DWOX 1): the stick
#                   installer's payload, dp200_klipper_payload.tar.gz
#                   (install/usb/make_payload.sh), or "-" to leave
#                   partition 3 empty (a stick for the 6270 machines only)
#   SHE_DIR         the folder pack_usb.py --model all wrote
#   OUT.img         the image
# Environment:
#   FW_DIR   the folder build_fw_6270.sh wrote (required): the firmware
#            pair of one fork commit for every 6270 model,
#            klipper_x1_io.bin and klipper_x1_fm.bin, and SOURCE. It
#            replaces whatever firmware the root archive came with.
#   P2MB P3MB P4MB   partition sizes in MB (defaults 1700, 600, 1000)
#
# Layout: MBR, four primary partitions:
#   1  FAT32, 64 MB, label KLIPPER: the model folders with the start
#      files, README.txt
#   2  ext4, label klip-6270: the armhf root, marker file KLIPPER_USB
#   3  ext3, label klip-6170: the armel root, marker file KLIPPER_USB
#   4  ext3, label klip-data: printers/ (a folder per printer is made at
#      its first start); grown to the end of the stick at the first start
# The armhf root gets this checkout's start scripts, configs and screen
# app over whatever the archive holds: a file in stage/ or usr/local/bin
# that has a namesake in the checkout is replaced (make the archive from a
# printer that runs this checkout's state). The armel root keeps what its
# payload was built with; only its stock-side start scripts (dp200/) are
# replaced, and the 3DWOX 1's config files are added from this checkout.
#
# Needs: sfdisk, mkfs.vfat, mtools (mmd, mcopy), mke2fs with -d, tar, and
# either root or fakeroot (file owners and device nodes in the roots must
# survive). It never uses sudo: run it as root in WSL, or install fakeroot.
set -e
HF=${1:?usage: build_stick_image.sh HF_ROOT.tar.gz EL_ROOT.tar.gz|- SHE_DIR OUT.img}
EL=${2:?}; SHE=${3:?}; OUT=${4:?}
HERE=$(cd "$(dirname "$0")" && pwd)
PORT=$HERE/../../..
CFGS=$PORT/klipper/config
P1MB=64; P2MB=${P2MB:-1700}; P3MB=${P3MB:-600}; P4MB=${P4MB:-1000}
FOLDERS="_update_rodin_1x _update_rodin_prime _update_rodin_h"
[ "$EL" = - ] || FOLDERS="$FOLDERS _update_rodin _update_rodin_up"
for f in $FOLDERS; do
    [ -f "$SHE/$f/unmistakable_klipper_usb.she" ] || { echo "no $SHE/$f/unmistakable_klipper_usb.she (pack_usb.py --model all)"; exit 1; }
done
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
STAMP="built $(date -u +%Y-%m-%d), port $(git -C $PORT rev-parse --short HEAD 2>/dev/null), from $(basename "$HF") and $(basename "$EL")"

echo "== partition 1 (FAT32, $P1MB MB)"
dd if=/dev/zero of=$W/p1.img bs=1M count=$P1MB status=none
mkfs.vfat -F 32 -n KLIPPER $W/p1.img >/dev/null
for f in $FOLDERS; do
    mmd -i $W/p1.img ::$f
    mcopy -i $W/p1.img "$SHE/$f/unmistakable_klipper_usb.she" ::$f/unmistakable_klipper_usb.she
done
[ -f $HERE/README_stick_all.txt ] && mcopy -i $W/p1.img $HERE/README_stick_all.txt ::README.txt

# replace every file under $1 (a folder in a root) that has a namesake in
# one of the checkout folders that follow
cat > $W/refresh.sh <<'EOF'
dst=$1; shift
for f in "$dst"/*; do
    [ -f "$f" ] || continue
    b=$(basename "$f")
    for src in "$@"; do
        if [ -f "$src/$b" ]; then cp "$src/$b" "$f"; echo "  refreshed ${f#$ROOTDIR/}"; break; fi
    done
done
EOF

echo "== partition 2 (ext4, $P2MB MB): the armhf root"
$FR sh -c "
    set -e
    mkdir $W/hf
    tar -xzf '$HF' -C $W/hf
    for d in proc sys dev run tmp var/log var/tmp root; do mkdir -p $W/hf/\$d; done
    chmod 1777 $W/hf/tmp $W/hf/var/tmp
    echo '$STAMP' > $W/hf/KLIPPER_USB
    # owner-specific leftovers a root in use can still hold: recordings, build
    # files, staged configs, saved variables, Moonraker's identity, DNS setting
    rm -f $W/hf/stage/*.log $W/hf/stage/rootfs.tar.gz $W/hf/stage/movewatch* $W/hf/stage/regwatch* $W/hf/stage/*.before_*
    rm -f $W/hf/home/klipper/printer_data/config/printer.cfg.* $W/hf/home/klipper/printer_data/config/*variables.cfg
    rm -f $W/hf/home/klipper/printer_data/config/x1_machine.cfg $W/hf/home/klipper/printer_data/config/x2_machine*.cfg $W/hf/home/klipper/printer_data/config/x7_machine*.cfg
    rm -rf $W/hf/home/klipper/printer_data/.moonraker.uuid $W/hf/home/klipper/printer_data/certs $W/hf/home/klipper/printer_data/misc
    : > $W/hf/etc/resolv.conf
    # every model's configs as they are in this checkout; the user config a
    # first start gets is the checkout's template, never a copy in use
    cp $CFGS/x1/printer.cfg $CFGS/x1/x1_printer.cfg $CFGS/x1/x1_macros.cfg $W/hf/stage/
    cp $CFGS/x2/x2_printer.cfg $CFGS/x2/x2_thermistors.cfg $CFGS/x2/x2_board_r2.cfg $W/hf/stage/
    cp $CFGS/x2/printer.cfg $W/hf/stage/x2_user_printer.cfg
    for f in x7_printer.cfg x7_macros.cfg x7_thermistors.cfg x7_model_7x.cfg x7_model_5x.cfg; do cp $CFGS/x7/\$f $W/hf/stage/; done
    cp $CFGS/x7/printer.cfg $W/hf/stage/x7_user_printer.cfg
    cp $CFGS/x7/bringup/x7_stage4.cfg $W/hf/stage/
    # the start scripts and helpers as they are in this checkout
    for f in x1_boot.sh x1_machine_cfg.sh x1_web.sh x1_stage4.sh x1_stop.sh x7_machine_cfg.sh x2_machine_cfg.sh; do cp $HERE/../\$f $W/hf/stage/\$f; chmod 755 $W/hf/stage/\$f; done
    ROOTDIR=$W/hf sh $W/refresh.sh $W/hf/stage $HERE/.. $CFGS/x1 $CFGS $PORT/tools $PORT/install/rootfs/usr/local/bin $PORT/install/printer
    ROOTDIR=$W/hf sh $W/refresh.sh $W/hf/usr/local/bin $PORT/install/display $HERE/..
    ROOTDIR=$W/hf sh $W/refresh.sh $W/hf/dp200 $PORT/install/printer
    rm -rf $W/hf/stage/fw; mkdir -p $W/hf/stage/fw
    for f in klipper_x1_io.bin klipper_x1_fm.bin SOURCE; do
        [ -s '$FW_DIR'/\$f ] || { echo \"no \$f in FW_DIR (build_fw_6270.sh makes the set)\"; exit 1; }
        cp '$FW_DIR'/\$f $W/hf/stage/fw/
    done
    (cd $W/hf/stage/fw && sed 1d SOURCE | md5sum -c --quiet -) || { echo 'firmware does not match its SOURCE'; exit 1; }
    # git checkouts on the stick: files keep their times but get new inode
    # numbers and change times, and git would then read every file again at
    # each git describe --dirty (Klipper does that at start: 4.5 minutes on
    # a slow stick, first test 2026-11-29). Compare time and size only.
    for g in $W/hf/home/klipper/*/.git; do
        if [ -f \$g/config ]; then printf '[core]\n\tcheckStat = minimal\n\ttrustctime = false\n' >> \$g/config; fi
    done
    [ -f $W/hf/stage/x1_boot.sh ] || { echo 'no stage/x1_boot.sh in the root archive'; exit 1; }
    mke2fs -q -t ext4 -L klip-6270 -O ^metadata_csum,^64bit,^orphan_file -d $W/hf $W/p2.img ${P2MB}M
    rm -rf $W/hf
"
[ -s $W/p2.img ] || { echo "partition 2 was not made (see the lines above)"; exit 1; }

echo "== partition 3 (ext3, $P3MB MB): the armel root"
if [ "$EL" = - ]; then
    $FR sh -c "mkdir $W/el && mke2fs -q -t ext3 -L klip-6170 -d $W/el $W/p3.img ${P3MB}M"
else
    $FR sh -c "
    set -e
    mkdir $W/el
    tar -xzf '$EL' -C $W/el
    for d in proc sys dev run tmp var/log var/tmp root mnt; do mkdir -p $W/el/\$d; done
    chmod 1777 $W/el/tmp $W/el/var/tmp
    echo '$STAMP' > $W/el/KLIPPER_USB
    [ -f $W/el/dp200/dp200-start.sh ] && [ -f $W/el/etc/dp200/rc.dp200 ] || { echo 'the armel archive is not a payload root (dp200/dp200-start.sh, etc/dp200/rc.dp200)'; exit 1; }
    rm -f $W/el/etc/dp200/on_nand $W/el/etc/dp200/model
    # only the stock-side start scripts are taken from this checkout (they
    # must know DP200_RUN); Klipper, its configs, the screen app and
    # rc.dp200 stay as the payload was built, so that they fit each other
    ROOTDIR=$W/el sh $W/refresh.sh $W/el/dp200 $PORT/install/printer
    # the 3DWOX 1's files, which no payload has, from this checkout. They
    # sit on dp200_printer.cfg, so the payload's must be this checkout's
    c=$W/el/home/klipper/printer_data/config
    cmp -s \$c/dp200_printer.cfg $CFGS/dp200_printer.cfg || { echo 'the payload has another dp200_printer.cfg than this checkout: the 3DWOX 1 files may not fit it'; exit 1; }
    for f in 3dwox1_printer.cfg 3dwox1_board_trinamic.cfg 3dwox1_board_allegro.cfg; do cp $CFGS/3dwox1/\$f \$c/\$f; done
    sh $PORT/install/usb/printer_3dwox1.sh $CFGS/3dwox1/printer.cfg > \$c/printer_3dwox1.cfg
    for f in 3dwox1_printer.cfg 3dwox1_board_trinamic.cfg 3dwox1_board_allegro.cfg printer_3dwox1.cfg; do
        chown --reference=\$c/printer.cfg \$c/\$f; chmod 644 \$c/\$f; echo \"  added \${c#$W/el/}/\$f\"
    done
    echo \"  payload build: \$(tr '\n' ' ' < $W/el/etc/dp200/build 2>/dev/null)\"
    for g in $W/el/home/klipper/*/.git; do
        if [ -f \$g/config ]; then printf '[core]\n\tcheckStat = minimal\n\ttrustctime = false\n' >> \$g/config; fi
    done
    mke2fs -q -t ext3 -L klip-6170 -d $W/el $W/p3.img ${P3MB}M
    rm -rf $W/el
    "
fi
[ -s $W/p3.img ] || { echo "partition 3 was not made (see the lines above)"; exit 1; }

echo "== partition 4 (ext3, $P4MB MB): the printers' folders"
$FR sh -c "
    set -e
    mkdir -p $W/data/printers
    echo 'One folder per printer, named by its wired MAC address: its settings, print files and logs.' > $W/data/README.txt
    mke2fs -q -t ext3 -L klip-data -d $W/data $W/p4.img ${P4MB}M
"
[ -s $W/p4.img ] || { echo "partition 4 was not made (see the lines above)"; exit 1; }

echo "== disk image"
SIZE=$((1 + P1MB + P2MB + P3MB + P4MB))
S1=2048; S2=$((S1 + P1MB * 2048)); S3=$((S2 + P2MB * 2048)); S4=$((S3 + P3MB * 2048))
dd if=/dev/zero of="$OUT" bs=1M count=$SIZE status=none
printf 'label: dos\n%s,%s,c\n%s,%s,83\n%s,%s,83\n%s,%s,83\n' \
    $S1 $((P1MB * 2048)) $S2 $((P2MB * 2048)) $S3 $((P3MB * 2048)) $S4 $((P4MB * 2048)) | sfdisk -q "$OUT"
dd if=$W/p1.img of="$OUT" bs=1M seek=1 conv=notrunc status=none
dd if=$W/p2.img of="$OUT" bs=1M seek=$((1 + P1MB)) conv=notrunc status=none
dd if=$W/p3.img of="$OUT" bs=1M seek=$((1 + P1MB + P2MB)) conv=notrunc status=none
dd if=$W/p4.img of="$OUT" bs=1M seek=$((1 + P1MB + P2MB + P3MB)) conv=notrunc status=none
sfdisk -l "$OUT" | tail -n 5
echo "done: $OUT ($STAMP)"
