#!/bin/sh
# 3DWOX 1X run-from-USB stick: make the CLEAN root archive for the stick's
# second partition from a root of ours that is in use (the owner's
# /userdata/klipper/root or the SD card's). Runs on the printer's stock
# Linux (BusyBox), reads only, writes the archive to stdout:
#
#   ssh ... "sh /tmp/make_stick_root.sh /userdata/klipper/root" > x1_usb_root.tar.gz
#
# The printer must be idle (no print: this reads about 1 GB).
#
# Left OUT, so that nothing of the owner or of this printer leaves it:
#   - the user's printer.cfg, saved variables and every *.cfg that is not
#     ours (x1_machine.cfg: this printer's motor currents);
#   - Moonraker's database, history, job queue, uploaded print files,
#     timelapses, logs;
#   - network settings (etc/dp200: the WiFi file), host names, leases;
#   - every SSH key and authorized_keys, shell histories, /root and
#     /home/*/.ssh;
#   - caches and temporary files.
# The fresh printer.cfg is put in by x1_stage4.sh at the first start
# (it copies the stock one from stage/ when there is none).
# After this, on the PC: check_stick_root.py looks through the archive
# for anything that should not be in it.
ROOT=${1:?usage: make_stick_root.sh ROOT > archive.tar.gz}
[ -x $ROOT/usr/bin/python3 ] && [ -f $ROOT/stage/x1_boot.sh ] || { echo "not our root: $ROOT" >&2; exit 1; }
cd $ROOT || exit 1
X=/tmp/x1_stick_exclude
cat > $X <<'EOF'
./proc/*
./sys/*
./dev/*
./run/*
./tmp/*
./var/tmp/*
./var/log/*
./var/cache/apt/archives/*.deb
./var/lib/apt/lists/*
./var/lib/dhcp/*
./var/lib/misc/*
./root
./etc/dp200
./etc/ssh/ssh_host_*
./etc/dropbear
./etc/hostname
./etc/machine-id
./home/klipper/.ssh
./home/klipper/.bash_history
./home/klipper/.cache
./home/klipper/.moonraker_database
./home/klipper/printer_data/database
./home/klipper/printer_data/logs/*
./home/klipper/printer_data/gcodes/*
./home/klipper/printer_data/timelapse
./home/klipper/printer_data/comms/*
./home/klipper/printer_data/config/printer.cfg
./home/klipper/printer_data/config/printer.cfg.kept
./home/klipper/printer_data/config/printer-*.cfg
./home/klipper/printer_data/config/x1_machine.cfg
./home/klipper/printer_data/config/variables.cfg
./home/klipper/printer_data/config/.moonraker.conf.bkp
./home/klipper/printer_data/config/*.bak
./home/klipper/printer_data/config/*.before_*
./stage/*.before_*
./stage/*.log
./stage/rootfs.tar.gz
./stage/movewatch*
./stage/regwatch*
./home/klipper/printer_data/config/printer.cfg.*
./home/klipper/printer_data/config/*variables.cfg
./home/klipper/printer_data/.moonraker.uuid
./home/klipper/printer_data/certs
./home/klipper/printer_data/misc
./etc/resolv.conf
./usr/local/bin/*.before_*
EOF
tar -czf - -X $X . 2>/tmp/x1_stick_tar.err
rc=$?
rm -f $X
[ $rc -le 1 ] || { cat /tmp/x1_stick_tar.err >&2; exit $rc; }
