# callers.py engine.dis syms.txt target [target...] : functions that call each target, with counts
import sys, re, bisect, collections
dis, symf = sys.argv[1], sys.argv[2]
funcs = []
names = {}
for l in open(symf):
    p = l.split()
    if len(p) == 4 and p[2] == 'FUNC':
        funcs.append((int(p[0], 16), p[3])); names[p[3]] = int(p[0], 16)
funcs.sort()
tg = {names[t] & ~1: t for t in sys.argv[3:]}
res = {t: collections.Counter() for t in tg.values()}
rx = re.compile(r'^\s*([0-9a-f]+):\s+[0-9a-f]+\s+bl[a-z]*\s+([0-9a-f]+)')
for l in open(dis, errors='replace'):
    m = rx.match(l)
    if m:
        t = int(m.group(2), 16)
        if t in tg:
            a = int(m.group(1), 16)
            i = bisect.bisect_right(funcs, (a, '~')) - 1
            res[tg[t]][funcs[i][1]] += 1
for t, c in res.items():
    print('== %s: %d calls in %d functions' % (t, sum(c.values()), len(c)))
    print('   ' + ', '.join('%s(%d)' % kv for kv in sorted(c.items())))
