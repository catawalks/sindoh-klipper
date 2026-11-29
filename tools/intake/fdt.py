# fdt.py file.dtb [-n]  : dump a flattened device tree as text (-n: one line per node: path, reg, status, compatible)
import sys, struct
d = open(sys.argv[1], 'rb').read()
brief = '-n' in sys.argv
magic, total, off_st, off_str, off_rsv, ver = struct.unpack_from('>6I', d, 0)
assert magic == 0xd00dfeed
def s(o):
    return d[off_str + o:d.index(b'\0', off_str + o)].decode()
def fmt(name, v):
    if v and v[-1] == 0 and all(32 <= c < 127 or c == 0 for c in v) and b'\0\0' not in v[:-1] and v[0] != 0:
        return ', '.join('"%s"' % x.decode() for x in v[:-1].split(b'\0'))
    if len(v) % 4 == 0 and v:
        return '<' + ' '.join('%#x' % x for x in struct.unpack('>%dI' % (len(v) // 4), v)) + '>'
    return v.hex() if v else ''
p = off_st; path = []; node = None; nodes = []
while True:
    t, = struct.unpack_from('>I', d, p); p += 4
    if t == 1:
        e = d.index(b'\0', p); n = d[p:e].decode(); p = (e + 4) & ~3
        path.append(n); node = {'path': '/'.join(path) or '/', 'props': {}}; nodes.append(node)
        if not brief: print('  ' * (len(path) - 1) + (n or '/') + ' {')
    elif t == 2:
        path.pop()
        if not brief: print('  ' * len(path) + '}')
    elif t == 3:
        ln, no = struct.unpack_from('>2I', d, p); p += 8
        v = d[p:p + ln]; p = (p + ln + 3) & ~3
        nodes[-1 if node is None else nodes.index(node)]['props'][s(no)] = v
        cur = [x for x in nodes if x['path'] == ('/'.join(path) or '/')][-1]
        cur['props'][s(no)] = v
        if not brief: print('  ' * len(path) + '%s = %s' % (s(no), fmt(s(no), v)[:300]))
    elif t == 9:
        break
if brief:
    for n in nodes:
        pr = n['props']
        print('%-70s reg=%s status=%s compat=%s' % (n['path'], fmt('reg', pr.get('reg', b''))[:60], fmt('', pr.get('status', b'')), fmt('', pr.get('compatible', b''))[:70]))
