# extract a tar (optionally compressed) into a folder: regular files only; list everything
import sys, tarfile, os
src, dst, lst = sys.argv[1:4]
n = 0
with tarfile.open(src) as t, open(lst, 'w', encoding='utf-8', newline='\n') as L:
    for m in t:
        kind = 'f' if m.isreg() else 'd' if m.isdir() else 'l' if m.issym() else 'h' if m.islnk() else 'x'
        L.write('%s %06o %10d %s%s\n' % (kind, m.mode, m.size, m.name, (' -> ' + m.linkname) if m.linkname else ''))
        name = m.name.lstrip('./')
        if not name or '..' in name.split('/'):
            continue
        # Windows-unsafe characters
        safe = ''.join(c if c not in ':*?"<>|' else '_' for c in name)
        p = os.path.join(dst, *safe.split('/'))
        if m.isdir():
            os.makedirs(p, exist_ok=True)
        elif m.isreg():
            os.makedirs(os.path.dirname(p), exist_ok=True)
            with open(p, 'wb') as o:
                o.write(t.extractfile(m).read())
            n += 1
print(n, 'files')
