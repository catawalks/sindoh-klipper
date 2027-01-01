#!/bin/sh
# The all-models run-from-USB stick (docs/usb_stick_all_models.md): build
# the disk image that is written to a stick. Runs on a Linux PC or in WSL;
# no loop device and no mount needed.
#
#   sh build_stick_image.sh STAGE_6270.tar.gz SYSTEM.tar.gz SHE_DIR OUT.img
#
#   STAGE_6270.tar.gz  an archive with the 1X/2X/7X/5X start folder as
#                   ./stage (the root archive make_stick_root.sh makes on
#                   a 1X will do: only its ./stage is taken, for the
#                   files this checkout does not hold, such as
#                   stage/bin/upctool)
#   SYSTEM.tar.gz   the system for every model: the armel root of the
#                   DP200 stick installer's payload,
#                   dp200_klipper_payload.tar.gz (install/usb/make_payload.sh)
#   SHE_DIR         the folder pack_usb.py --model all wrote
#   OUT.img         the image
# Environment:
#   FW_DIR   the folder build_fw_6270.sh wrote (required): the firmware
#            pair of one fork commit for every 6270 model,
#            klipper_x1_io.bin and klipper_x1_fm.bin, and SOURCE. It
#            replaces whatever firmware the stage archive came with.
#   P1MB P2MB P4MB   partition sizes in MB (defaults 256, 600, 500);
#            partition 3 is as large as partition 2
#   MAINSAIL         the folder of the Mainsail to put in (default: the
#                    payload's own, which can be an old one)
#   STICK_VERSION    the version people see (default: the date, 2027.01.31)
#
# Layout: MBR, four primary partitions:
#   1  FAT32, label KLIPPER: the model folders with the start files,
#      README.txt, and room for an update file (klipper_stick_update*.tar)
#   2  ext3, label klip-root: the system, marker file KLIPPER_USB. One
#      system for every model since 2026-12-11: the armel root ran a 1X
#      (Klipper ready, Moonraker, Mainsail, camera, screen app) and its
#      programs ran under the 2X's kernel, that day. It holds the DP200
#      family's start (dp200/, etc/dp200/rc.dp200) and the 6270
#      machines' (stage/).
#   3  empty: the second place for the system. An update is written to the
#      place that is not running (install/display/stick_update.py)
#   4  ext3, label klip-data: printers/ (a folder per printer is made at
#      its first start); grown to the end of the stick at the first start
# From this checkout come: the 6270 start scripts and configs in stage/,
# the screen app and its helpers, the DP200 family's stock-side start
# scripts (dp200/) and the 3DWOX 1's config files. Klipper, Moonraker, the
# DP200 configs and rc.dp200 stay as the payload was built.
#
# Needs: sfdisk, mkfs.vfat, mtools (mmd, mcopy), mke2fs with -d, tar, and
# either root or fakeroot (file owners and device nodes in the roots must
# survive). It never uses sudo: run it as root in WSL, or install fakeroot.
set -e
HF=${1:?usage: build_stick_image.sh STAGE_6270.tar.gz SYSTEM.tar.gz SHE_DIR OUT.img}
EL=${2:?}; SHE=${3:?}; OUT=${4:?}
HERE=$(cd "$(dirname "$0")" && pwd)
PORT=$HERE/../../..
CFGS=$PORT/klipper/config
P1MB=${P1MB:-256}; P2MB=${P2MB:-600}; P3MB=$P2MB; P4MB=${P4MB:-500}
STICK_VERSION=${STICK_VERSION:-$(date +%Y.%m.%d)}; BUILD=$(date -u +%Y%m%d%H%M)
case "$STICK_VERSION" in *[!0-9A-Za-z._-]*|'') echo "STICK_VERSION: letters, digits, . _ - only"; exit 1 ;; esac
FOLDERS="_update_rodin_1x _update_rodin_prime _update_rodin_h _update_rodin _update_rodin_up"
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
STAMP="version $STICK_VERSION, built $(date -u +%Y-%m-%d), port $(git -C $PORT rev-parse --short HEAD 2>/dev/null), from $(basename "$HF") and $(basename "$EL")"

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

echo "== partition 2 (ext3, $P2MB MB): the system"
$FR sh -c "
    set -e
    mkdir $W/sys
    tar -xzf '$EL' -C $W/sys
    for d in proc sys dev run tmp var/log var/tmp root mnt; do mkdir -p $W/sys/\$d; done
    chmod 1777 $W/sys/tmp $W/sys/var/tmp
    echo '$STAMP' > $W/sys/KLIPPER_USB
    # the version, the state of this place (docs/usb_stick_all_models.md)
    # and the start scripts of this version
    mkdir $W/sys/stick
    printf 'version=%s\nbuild=%s\n' '$STICK_VERSION' '$BUILD' > $W/sys/stick/VERSION
    printf 'seq=0\nstate=good\n' > $W/sys/STICK_SLOT
    cp $HERE/unmistakable_klipper_usb.sh $W/sys/stick/start_6270.sh
    cp $PORT/install/usb/unmistakable_klipper_portable.sh $W/sys/stick/start_6170.sh
    chmod 755 $W/sys/stick/*.sh
    # (the name server of the network it was built in; made anew at a start)
    : > $W/sys/etc/resolv.conf; rm -f $W/sys/etc/resolv.conf.stock
    [ -f $W/sys/dp200/dp200-start.sh ] && [ -f $W/sys/etc/dp200/rc.dp200 ] || { echo 'the system archive is not a payload root (dp200/dp200-start.sh, etc/dp200/rc.dp200)'; exit 1; }
    [ ! -e $W/sys/stage ] || { echo 'the system archive has a /stage already'; exit 1; }
    rm -f $W/sys/etc/dp200/on_nand $W/sys/etc/dp200/model
    echo \"  payload build: \$(tr '\n' ' ' < $W/sys/etc/dp200/build 2>/dev/null)\"

    # ---- the 1X, 2X, 7X and 5X side: /stage of the 6270 archive, nothing else of it
    tar -xzf '$HF' -C $W/sys ./stage
    [ -f $W/sys/stage/x1_boot.sh ] && [ -x $W/sys/stage/bin/upctool ] || { echo 'no stage/x1_boot.sh or stage/bin/upctool in the 6270 archive'; exit 1; }
    # owner-specific leftovers a stage folder in use can still hold
    rm -f $W/sys/stage/*.log $W/sys/stage/rootfs.tar.gz $W/sys/stage/movewatch* $W/sys/stage/regwatch* $W/sys/stage/*.before_*
    # every model's configs as they are in this checkout; the user config a
    # first start gets is the checkout's template, never a copy in use
    cp $CFGS/x1/printer.cfg $CFGS/x1/x1_printer.cfg $CFGS/x1/x1_macros.cfg $W/sys/stage/
    cp $CFGS/x2/x2_printer.cfg $CFGS/x2/x2_thermistors.cfg $CFGS/x2/x2_board_r2.cfg $W/sys/stage/
    cp $CFGS/x2/printer.cfg $W/sys/stage/x2_user_printer.cfg
    for f in x7_printer.cfg x7_macros.cfg x7_thermistors.cfg x7_model_7x.cfg x7_model_5x.cfg; do cp $CFGS/x7/\$f $W/sys/stage/; done
    cp $CFGS/x7/printer.cfg $W/sys/stage/x7_user_printer.cfg
    cp $CFGS/x7/bringup/x7_stage4.cfg $W/sys/stage/
    # the start scripts and helpers as they are in this checkout
    for f in x1_boot.sh x1_machine_cfg.sh x1_web.sh x1_stage4.sh x1_stop.sh x7_machine_cfg.sh x2_machine_cfg.sh; do cp $HERE/../\$f $W/sys/stage/\$f; chmod 755 $W/sys/stage/\$f; done
    ROOTDIR=$W/sys sh $W/refresh.sh $W/sys/stage $HERE/.. $CFGS/x1 $CFGS $PORT/tools $PORT/install/rootfs/usr/local/bin $PORT/install/printer
    rm -rf $W/sys/stage/fw; mkdir -p $W/sys/stage/fw
    for f in klipper_x1_io.bin klipper_x1_fm.bin SOURCE; do
        [ -s '$FW_DIR'/\$f ] || { echo \"no \$f in FW_DIR (build_fw_6270.sh makes the set)\"; exit 1; }
        cp '$FW_DIR'/\$f $W/sys/stage/fw/
    done
    (cd $W/sys/stage/fw && sed 1d SOURCE | md5sum -c --quiet -) || { echo 'firmware does not match its SOURCE'; exit 1; }
    chown -R 0:0 $W/sys/stage

    # ---- both sides: the screen app and its helpers of this checkout (one
    # app for every model), and the DP200 family's stock-side start scripts
    for f in printer_name.py check_text_fit.py testkit.py stick_update.py; do cp $PORT/install/display/\$f $W/sys/usr/local/bin/\$f; chmod 755 $W/sys/usr/local/bin/\$f; done
    ROOTDIR=$W/sys sh $W/refresh.sh $W/sys/usr/local/bin $PORT/install/display
    ROOTDIR=$W/sys sh $W/refresh.sh $W/sys/dp200 $PORT/install/printer
    # the 6270 start puts its own build of upctool in usr/local/bin; the
    # DP200 family's start puts this copy back
    cp -p $W/sys/usr/local/bin/upctool $W/sys/usr/local/bin/upctool.dp200

    # ---- Mainsail: the payload's can be old (MAINSAIL: the folder of a newer one)
    ms=$W/sys/home/klipper/mainsail
    if [ -n '$MAINSAIL' ]; then
        [ -f '$MAINSAIL/release_info.json' ] && [ -f '$MAINSAIL/index.html' ] || { echo 'MAINSAIL is not a Mainsail folder'; exit 1; }
        cp -p \$ms/config.json $W/config.json
        mkdir \$ms.new; cp -r '$MAINSAIL/.' \$ms.new/; cp $W/config.json \$ms.new/config.json
        chown -R --reference=\$ms \$ms.new; find \$ms.new -type d -exec chmod 755 {} +; find \$ms.new -type f -exec chmod 644 {} +
        rm -rf \$ms; mv \$ms.new \$ms
    fi
    echo \"  Mainsail: \$(cat \$ms/release_info.json)\"

    # ---- the 3DWOX 1's config files, which no payload has, from this
    # checkout. They sit on dp200_printer.cfg, so the payload's must be
    # this checkout's
    c=$W/sys/home/klipper/printer_data/config
    cmp -s \$c/dp200_printer.cfg $CFGS/dp200_printer.cfg || { echo 'the payload has another dp200_printer.cfg than this checkout: the 3DWOX 1 files may not fit it'; exit 1; }
    for f in 3dwox1_printer.cfg 3dwox1_board_trinamic.cfg 3dwox1_board_allegro.cfg; do cp $CFGS/3dwox1/\$f \$c/\$f; done
    sh $PORT/install/usb/printer_3dwox1.sh $CFGS/3dwox1/printer.cfg > \$c/printer_3dwox1.cfg
    for f in 3dwox1_printer.cfg 3dwox1_board_trinamic.cfg 3dwox1_board_allegro.cfg printer_3dwox1.cfg; do
        chown --reference=\$c/printer.cfg \$c/\$f; chmod 644 \$c/\$f; echo \"  added \${c#$W/sys/}/\$f\"
    done
    for g in $W/sys/home/klipper/*/.git; do
        if [ -f \$g/config ]; then printf '[core]\n\tcheckStat = minimal\n\ttrustctime = false\n' >> \$g/config; fi
    done
    mke2fs -q -t ext3 -L klip-root -d $W/sys $W/p2.img ${P2MB}M
    rm -rf $W/sys
"
[ -s $W/p2.img ] || { echo "partition 2 was not made (see the lines above)"; exit 1; }

# (-i 262144: one file entry per 256 KB. The first start stretches this
# partition over the whole stick and must write every entry: with -i 16384
# that was 200 MB, 6.5 minutes on the first stick in a 2X (16 GB,
# 2027-01-01). Now about 14 MB there, and still 50,000 files.)
echo "== partition 4 (ext3, $P4MB MB): the printers' folders"
$FR sh -c "
    set -e
    mkdir -p $W/data/printers
    echo 'One folder per printer, named by its wired MAC address: its settings, print files and logs.' > $W/data/README.txt
    mke2fs -q -t ext3 -b 4096 -i 262144 -L klip-data -d $W/data $W/p4.img ${P4MB}M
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
dd if=$W/p4.img of="$OUT" bs=1M seek=$((1 + P1MB + P2MB + P3MB)) conv=notrunc status=none
sfdisk -l "$OUT" | tail -n 5
# a few bytes at the start of partition 3: an image writer that skips empty
# blocks would leave what a used stick had there, which could be an older
# system of ours with a higher number
printf 'empty: the second place for the system' | dd of="$OUT" bs=1M seek=$((1 + P1MB + P2MB)) conv=notrunc status=none
echo "done: $OUT ($STAMP)"
