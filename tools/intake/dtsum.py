# one line per node of a DTB, and pinmux groups turned into pads with pinconf.sh's rule
import sys, struct
d = open(sys.argv[1], 'rb').read()
magic, total, off_dt, off_str, off_rsv, ver, lastc, boot, sz_str, sz_dt = struct.unpack('>10I', d[:40])
def s(o):
    e = d.index(b'\0', off_str + o); return d[off_str + o:e].decode()
p = off_dt; path = []; nodes = []; cur = None
while True:
    tok, = struct.unpack('>I', d[p:p+4]); p += 4
    if tok == 1:
        e = d.index(b'\0', p); name = d[p:e].decode(); p = (e + 4) & ~3
        path.append(name); cur = {'path': '/'.join(path) or '/', 'props': {}}; nodes.append(cur)
        stack = getattr(sys.modules[__name__], 'stack', []); stack.append(cur); sys.modules[__name__].stack = stack
    elif tok == 2:
        path.pop(); stack.pop(); cur = stack[-1] if stack else None
    elif tok == 3:
        ln, no = struct.unpack('>II', d[p:p+8]); p += 8
        cur['props'][s(no)] = d[p:p+ln]; p = (p + ln + 3) & ~3
    elif tok == 4: continue
    elif tok == 9: break
def cells(b): return list(struct.unpack('>%dI' % (len(b)//4), b[:len(b)//4*4]))
def pad(off):
    i = off // 4
    if i <= 109: n = i
    elif i - 8 <= 192: n = i - 8
    else: n = i - 14
    return '%s%d(gpio%d)' % ('ABCDEFGHIJ'[n // 32], n % 32, n)
ph = {}
for n in nodes:
    if 'phandle' in n['props']: ph[cells(n['props']['phandle'])[0]] = n['path']
mode = sys.argv[2] if len(sys.argv) > 2 else 'nodes'
for n in nodes:
    pr = n['props']
    if mode == 'nodes':
        reg = ''
        if 'reg' in pr:
            c = cells(pr['reg'])
            reg = ' '.join('%x' % x for x in c)
        st = pr.get('status', b'-').rstrip(b'\0').decode()
        comp = pr.get('compatible', b'').replace(b'\0', b',').decode().rstrip(',')
        pc = ''
        if 'pinctrl-0' in pr: pc = ' pinctrl=' + ','.join(ph.get(x, hex(x)).split('/')[-1] for x in cells(pr['pinctrl-0']))
        print('%s | reg %s | %s | %s%s' % (n['path'], reg, st, comp, pc))
    elif mode == 'pins' and 'pinctrl-single,pins' in pr:
        c = cells(pr['pinctrl-single,pins'])
        print(n['path'].split('/')[-1], ' '.join('%s=f%d' % (pad(c[i]), c[i+1]) for i in range(0, len(c), 2)))
