#!/usr/bin/env python3
"""Make the update file for run-from-USB sticks from a stick image.

    python3 -I make_stick_update.py IMAGE.img OUTDIR [--url URL]

IMAGE.img is what build_stick_image.sh made (checked with
verify_stick_image.sh first). Writes OUTDIR/klipper_stick_update_VERSION.tar:
stick_update.json and system.img.xz (partition 2). A user copies that file
to the stick's first partition, or the printer downloads it: with --url (the
address it will have in a GitHub release) OUTDIR/stick_latest.json is
written too, the entry for install/x1/usb/stick_latest.json in this
repository. Publishing both is a step of its own.

What a printer does with it: install/display/stick_update.py.

SPDX-License-Identifier: GPL-3.0-or-later
"""
import argparse, hashlib, io, json, os, re, struct, subprocess, sys, tarfile, tempfile

MB = 1 << 20


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('image')
    ap.add_argument('outdir')
    ap.add_argument('--url')
    a = ap.parse_args()
    with open(a.image, 'rb') as f:
        mbr = f.read(512)
        start, count = struct.unpack_from('<II', mbr, 446 + 16 + 8)
        f.seek(start * 512 + 1024)
        sb = f.read(256)
        if mbr[510:] != b'\x55\xaa' or sb[56:58] != b'\x53\xef' or sb[120:136].split(b'\0')[0] != b'klip-root':
            sys.exit('%s: partition 2 is not our system' % a.image)
        size = count * 512
        if size % MB:
            sys.exit('partition 2 is not a whole number of MB')
        os.makedirs(a.outdir, exist_ok=True)
        with tempfile.TemporaryDirectory(dir=a.outdir) as t:
            img, sha, left = os.path.join(t, 'system.img'), hashlib.sha256(), size
            f.seek(start * 512)
            with open(img, 'wb') as o:
                while left:
                    b = f.read(min(4 * MB, left))
                    if not b:
                        sys.exit('the image is cut short')
                    sha.update(b)
                    o.write(b)
                    left -= len(b)
            v = subprocess.run(['debugfs', '-R', 'cat /stick/VERSION', img], stdout=subprocess.PIPE,
                               stderr=subprocess.DEVNULL, env=dict(os.environ, PATH='/usr/sbin:/sbin:' + os.environ['PATH'])).stdout.decode()
            m = re.match(r'version=([0-9A-Za-z._-]{1,32})\nbuild=(\d{12})\n$', v)
            if not m:
                sys.exit('no stick/VERSION in partition 2')
            # the Mainsail in it: the UPDATE page names it
            v = subprocess.run(['debugfs', '-R', 'cat /home/klipper/mainsail/release_info.json', img], stdout=subprocess.PIPE,
                               stderr=subprocess.DEVNULL, env=dict(os.environ, PATH='/usr/sbin:/sbin:' + os.environ['PATH'])).stdout.decode()
            mainsail = json.loads(v)['version']
            print('Mainsail in it: ' + mainsail)
            subprocess.run(['xz', '-T0', '-6', img], check=True)      # 8 MB of memory to unpack
            head = json.dumps({'format': 1, 'version': m[1], 'build': int(m[2]), 'size': size,
                               'sha256': sha.hexdigest(), 'mainsail': mainsail}, indent=2).encode() + b'\n'
            out = os.path.join(a.outdir, 'klipper_stick_update_%s.tar' % m[1])
            with tarfile.open(out + '.new', 'w', format=tarfile.USTAR_FORMAT) as tar:
                i = tarfile.TarInfo('stick_update.json')
                i.size = len(head)
                tar.addfile(i, io.BytesIO(head))
                i = tarfile.TarInfo('system.img.xz')
                i.size = os.path.getsize(img + '.xz')
                with open(img + '.xz', 'rb') as x:
                    tar.addfile(i, x)
            os.replace(out + '.new', out)
    with open(out, 'rb') as f:
        h = hashlib.file_digest(f, 'sha256').hexdigest()
    print('%s  %d bytes, sha256 %s' % (out, os.path.getsize(out), h))
    if a.url:
        with open(os.path.join(a.outdir, 'stick_latest.json'), 'w', newline='\n') as f:
            json.dump({'format': 1, 'version': m[1], 'build': int(m[2]), 'mainsail': mainsail, 'url': a.url,
                       'file_size': os.path.getsize(out), 'file_sha256': h}, f, indent=2)
            f.write('\n')


if __name__ == '__main__':
    main()
