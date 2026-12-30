#!/bin/bash
# PC test of adxl_link in install/printer/dp200-netd.sh: a made-up /sys with
# USB serial devices plugged in, moved and pulled. Linux or WSL:
#   bash tools/test_dp200_adxl_link.sh [SHELL]      (default dash)
cd "$(dirname "$0")/.." || exit 1
T=$(mktemp -d); trap 'rm -rf $T' EXIT
mkdir -p $T/sys/class/tty $T/root/dev $T/root/etc
echo "klipper:x:$(id -g):" > $T/root/etc/group
{ echo "ROOT=$T/root; SYS=$T/sys"; echo 'chown() { :; }; chmod() { echo "given $1 ${2##*/}"; }'
  sed -n '/^ADXL=/,/^ADXL_NOW=$/p' install/printer/dp200-netd.sh; } > $T/fn.sh
# usb PORT ID TTY DEPTH: a USB device with one serial port
usb() { d=$T/sys/devices/usb1/$1; mkdir -p $d/$1:1.0$4; echo ${2%:*} > $d/idVendor; echo ${2#*:} > $d/idProduct
        mkdir -p $T/sys/class/tty/$3; ln -sfn $d/$1:1.0$4 $T/sys/class/tty/$3/device; : > $T/root/dev/$3; }
pull() { rm -rf $T/sys/class/tty/$1; }
cat > $T/run.sh <<EOS
. $T/fn.sh
look() { adxl_link; echo "\$1: \$(readlink $T/root/dev/klipper_adxl 2>/dev/null || echo none)"; }
EOS
echo '. '$T'/run.sh; look "nothing plugged"; . '$T'/s1; look "other adapter only"; . '$T'/s2; look "sensor as ttyACM0"; look "again"; . '$T'/s3; look "pulled"; . '$T'/s4; look "back as ttyACM1"; . '$T'/s5; look "as ttyUSB2"' > $T/all.sh
declare -f usb pull > $T/h.sh
for i in 1 2 3 4 5; do echo "bash -c '. $T/h.sh; T=$T; $(case $i in
      1) echo "usb 1-1 1a86:7523 ttyUSB0 /ttyUSB0" ;;
      2) echo "usb 1-2 1d50:614e ttyACM0" ;;
      3) echo "pull ttyACM0" ;;
      4) echo "usb 1-2 1d50:614e ttyACM1" ;;
      5) echo "pull ttyACM1; usb 1-3 1d50:614e ttyUSB2 /ttyUSB2" ;; esac)'" > $T/s$i; done
${1:-dash} $T/all.sh > $T/out 2>&1
cat > $T/want <<'EOS'
nothing plugged: none
other adapter only: none
given 660 ttyACM0
dp200-netd: accelerometer on ttyACM0 (/dev/klipper_adxl)
sensor as ttyACM0: ttyACM0
given 660 ttyACM0
again: ttyACM0
dp200-netd: accelerometer unplugged
pulled: none
given 660 ttyACM1
dp200-netd: accelerometer on ttyACM1 (/dev/klipper_adxl)
back as ttyACM1: ttyACM1
given 660 ttyUSB2
dp200-netd: accelerometer on ttyUSB2 (/dev/klipper_adxl)
as ttyUSB2: ttyUSB2
EOS
if diff $T/want $T/out; then echo "ALL OK"; else echo FAILED; exit 1; fi
