#!/usr/bin/env python3
# Time file writes on the NAND root of our kernel, with the program wait of
# sindoh-kernel patch 0029 switched on and off in turn (2026-12-30). Runs on
# the printer as root, Klipper idle; about a minute. Each file (random, so
# UBIFS can't compress it) is written, fsynced, read back past the cache and
# compared, then deleted.
# On a kernel without the patch it only times the writes.
# usage: python3 nand_prog_speed.py [MB per file, 1 to 4; default 2]
import hashlib
import os
import sys
import time

P = "/sys/module/marvell_nand/parameters/"
F = "/root/.nand_prog_speed"
MB = int(sys.argv[1]) if len(sys.argv) > 1 else 2


def rd(name):
    with open(P + name) as f:
        return f.read().strip()


def wr(path, text):
    with open(path, "w") as f:
        f.write(text)


def irqs():
    with open("/proc/interrupts") as f:
        return sum(int(n) for line in f if "nand" in line
                   for n in line.split()[1:3] if n.isdigit())


def run(label):
    data = os.urandom(MB << 20)
    if has:
        wr(P + "prog_stats", "0,0,0,0")
    i0, t0 = irqs(), time.monotonic()
    with open(F, "wb") as f:
        f.write(data)
        f.flush()
        os.fsync(f.fileno())
    t = time.monotonic() - t0
    line = "%-9s %d MB in %6.2f s = %5.2f MB/s, %d NAND interrupts" % (
        label, MB, t, MB / t, irqs() - i0)
    if has:
        n, us, worst, missed = (int(x) for x in rd("prog_stats").split(","))
        line += "; %d pages, %d us mean, %d us worst, %d missed" % (
            n, us // max(n, 1), worst, missed)
    wr("/proc/sys/vm/drop_caches", "3")
    with open(F, "rb") as f:
        same = hashlib.md5(f.read()).digest() == hashlib.md5(data).digest()
    t0 = time.monotonic()
    os.unlink(F)
    os.sync()
    print("%s; delete %.2f s; readback %s" % (
        line, time.monotonic() - t0, "OK" if same else "BAD"), flush=True)
    return same


if not 1 <= MB <= 4:
    sys.exit("1 to 4 MB per file")
with open("/proc/mounts") as f:
    if not any(m.split()[1:3] == ["/", "ubifs"] for m in f):
        sys.exit("/ is not the NAND root")
has = os.path.exists(P + "prog_irq")
ok = True
try:
    if has:
        first = rd("prog_irq")
        for mode in "1010":
            wr(P + "prog_irq", mode)
            ok &= run("interrupt" if mode == "1" else "old wait")
        wr(P + "prog_irq", first)
    else:
        for _ in range(2):
            ok &= run("as built")
finally:
    if has:
        wr(P + "prog_irq", first)
    if os.path.exists(F):
        os.unlink(F)
print("read stats", rd("stats"))
print("SPEED TEST", "PASS" if ok else "FAIL")
sys.exit(not ok)
