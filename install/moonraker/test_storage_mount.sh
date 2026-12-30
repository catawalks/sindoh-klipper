#!/bin/sh
# PC test of install/printer/dp200-storage.sh: which card or stick is taken,
# what the touch screen is told, and that nothing stays mounted. mount,
# umount and df are stand-ins that edit a copy of /proc/mounts: no root, no
# card, no printer. Run with dash (or BusyBox ash):  dash test_storage_mount.sh
HERE=$(cd "$(dirname "$0")" && pwd)
W=$(mktemp -d) || exit 1
trap 'rm -rf "$W"' EXIT
bad=0
check() { # text, wanted, got
    [ "$2" = "$3" ] && { echo "ok    $1"; return; }
    echo "FAIL  $1: wanted '$2', got '$3'"; bad=$((bad + 1))
}
sleep() { :; }
chown() { :; }
df() { echo "x 1 1 2048000 1 x"; }
umount() {
    [ "$1" = -l ] && shift
    [ "$1" = "$BUSY" ] && return 1
    awk -v m="$1" '$2 != m' $PM > $PM.n; mv $PM.n $PM
}
mount() {
    for _last; do :; done
    case "$*" in
    --bind*) [ -z "$NOBIND" ] || return 1; echo "$BINDDEV $_last vfat rw 0 0" >> $PM ;;
    *uid=*) [ -z "$NOMOUNT" ] || return 1; echo "dev $_last vfat rw 0 0" >> $PM ;;
    *) echo "dev $_last vfat rw 0 0" >> $PM ;;
    esac
}
fresh() { # sets up ROOT and an empty mount table
    rm -rf $W/*; ROOT=$W/klipper; BUSY= NOBIND= NOMOUNT=
    mkdir -p $ROOT/etc $ROOT/run $ROOT/home/klipper/printer_data/gcodes $W/sd $W/sda1
    echo "klipper:x:1000:1000::/home/klipper:/bin/sh" > $ROOT/etc/passwd
    DP200_PROC_MOUNTS=$W/mounts DP200_STORAGE_DIRS="$W/sd $W/sda1"
    : > $DP200_PROC_MOUNTS
    . $HERE/../printer/dp200-storage.sh
    G=$ROOT/home/klipper/printer_data/gcodes
}
card() { echo "/dev/$1 $W/$2 $3 rw 0 0" >> $PM; BINDDEV=/dev/$1; }
note() { cat $ROOT/run/dp200/storage 2>/dev/null; }
bound() { grep -c " $G " $PM; }

fresh; dp200_storage_setup > $W/log
check "no card: internal flash" 0 "$(bound)"; check "  no note" "" "$(note)"

fresh; card mmcblk0p1 sd vfat; dp200_storage_setup > $W/log
check "card without the folder: internal flash" 0 "$(bound)"; check "  no note" "" "$(note)"

fresh; card mmcblk0p1 sd vfat; mkdir $W/sd/dp200_storage; dp200_storage_setup > $W/log
check "FAT card: used" 1 "$(bound)"; check "  note" "used SD card" "$(note)"
check "  log" 1 "$(grep -c 'G-code on .*/sd (/dev/mmcblk0p1, vfat), 2000 MB free' $W/log)"
dp200_storage_release; check "  release: unmounted" "0 0" "$? $(bound)"; check "  note gone" "" "$(note)"

fresh; card sda1 sda1 ext4; mkdir $W/sda1/dp200_storage; dp200_storage_setup > $W/log
check "ext4 stick: used" "1 used USB stick" "$(bound) $(note)"

fresh; card mmcblk0p1 sd vfat; mkdir $W/sd/dp200_storage; BUSY=$W/sd; dp200_storage_setup > $W/log
check "busy card: not used" "0 unused SD card: busy" "$(bound) $(note)"

fresh; card mmcblk0p1 sd vfat; mkdir $W/sd/dp200_storage; NOMOUNT=1; dp200_storage_setup > $W/log
check "mount fails: not used" "0 unused SD card: mount failed" "$(bound) $(note)"

# (a folder in the test file's place cannot be written to, not even by root)
fresh; card mmcblk0p1 sd ext4; mkdir -p $W/sd/dp200_storage/gcodes/.dp200_write_test
dp200_storage_setup > $W/log 2>&1
check "read-only card: not used" "0 unused SD card: read-only" "$(bound) $(note)"

fresh; card sda1 sda1 vfat; mkdir $W/sda1/dp200_storage; NOBIND=1; dp200_storage_setup > $W/log
check "bind fails: not used" "0 unused USB stick: mount failed" "$(bound) $(note)"

fresh; card mmcblk0p1 sd vfat; mkdir $W/sd/dp200_storage; dp200_storage_setup > $W/log
BUSY=$G; dp200_storage_release; check "still mounted: the caller is told" 1 "$?"
check "  and the note stays" "used SD card" "$(note)"

[ $bad = 0 ] && echo "ALL OK" || echo "FAILED: $bad"
exit $bad
