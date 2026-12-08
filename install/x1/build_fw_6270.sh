#!/bin/sh
# Build the firmware set of the 88PA6270 printers (1X, 2X, 7X, 5X) from
# the pinned fork commit (klipper/FORK): one build, three files.
#   sh build_fw_6270.sh OUT_DIR
#     klipper_x1_io.bin   IO core, every 6270 model   (config/x1_io.config)
#     klipper_x1_fm.bin   FM core, 1X and 2X          (config/x1_fm.config)
#     klipper_x7_fm.bin   FM core, 7X and 5X          (config/x7_fm.config:
#                         extruder and feed engines the other way round)
#     SOURCE              the fork commit and the three md5 sums
# On a PC (WSL) with arm-none-eabi-gcc in PATH. The builds repeat byte
# for byte (checked 2026-12-08 against the builds of 2026-11-30).
# Environment: FORK_DIR = where to keep the checkout (default
# $HOME/klipper_fork_pin; get_fork.sh moves it to the pinned commit).
set -e
OUT=${1:?usage: build_fw_6270.sh OUT_DIR}
HERE=$(cd "$(dirname "$0")" && pwd)
PORT=$(cd "$HERE/../.." && pwd)
FORK_DIR=${FORK_DIR:-$HOME/klipper_fork_pin}
command -v arm-none-eabi-gcc > /dev/null || { echo "build_fw_6270: no arm-none-eabi-gcc in PATH" >&2; exit 1; }
sh "$PORT/klipper/get_fork.sh" "$FORK_DIR"
mkdir -p "$OUT"
OUT=$(cd "$OUT" && pwd)
cd "$FORK_DIR" || exit 1
# get_fork.sh fetches the one commit; the firmware's version text is
# "git describe" (v0.14.0-sindoh-1-6-g5fcaf77e3), which needs the tag and
# the commits back to it. Without them the build is the same code under
# the bare name "5fcaf77", and no longer byte for byte the same file.
git fetch -q --deepen 50 origin "$(git rev-parse HEAD)"
git fetch -q --depth 1 origin 'refs/tags/*:refs/tags/*'
git config core.abbrev 9              # the commit's length in that text, whatever the clone's size
case "$(git describe --always --tags --long --dirty)" in
v*-g*-dirty|[0-9a-f]*-dirty) echo "build_fw_6270: $FORK_DIR has local changes" >&2; exit 1 ;;
v*-g*) ;;
*) echo "build_fw_6270: no tag reachable from the pin (version text would be the bare commit)" >&2; exit 1 ;;
esac
for c in x1_io x1_fm x7_fm; do
    make -s clean > /dev/null 2>&1 || true
    cp config/$c.config .config
    make -s olddefconfig > /dev/null
    make -s -j4 > "$OUT/build_$c.log" 2>&1 || { tail -20 "$OUT/build_$c.log"; exit 1; }
    cp out/klipper.bin "$OUT/klipper_$c.bin"
done
rm -f .config
{
    echo "fork $(git rev-parse HEAD)"
    (cd "$OUT" && md5sum klipper_x1_io.bin klipper_x1_fm.bin klipper_x7_fm.bin)
} > "$OUT/SOURCE"
cat "$OUT/SOURCE"
