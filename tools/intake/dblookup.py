# dblookup.py karas.db cols_used.txt defaults.txt : run the code-derived lookup against a database (read-only).
# Engine/config tables only: CONF_ENGINE_*, CONF_MACHINE_OFFSET, MCONF_FILAMENT_TYPE, MCONF_ENGINE_FILTERING.
import sqlite3, sys, re
c = sqlite3.connect('file:%s?mode=ro' % sys.argv[1].replace(chr(92), '/'), uri=True)
OK = lambda t: t.upper().startswith('CONF_ENGINE_') or t.upper() in ('CONF_MACHINE_OFFSET', 'MCONF_FILAMENT_TYPE', 'MCONF_ENGINE_FILTERING')
tables = {r[0].upper(): r[0] for r in c.execute("select name from sqlite_master where type='table'")}
print('engine/config tables in this database:', ', '.join(sorted(t for t in tables if OK(t))))
defaults = {}
for l in open(sys.argv[3]):
    m = re.search(r'db_set_var_(\w+)\s+"(\w+)" \. "(\w+)"\s+arg2=(\S+)', l)
    if m: defaults[(m.group(2).upper(), m.group(3).upper())] = m.group(4)
missing = []
for l in open(sys.argv[2]):
    # dbcalls.py lines: ADDRESS READER "TABLE" . "COLUMN"  arg2=...  -> target
    m = re.search(r'(db_\w+)\s+"(\w+)" \. "(\w+)"\s+(.*)', l)
    if not m or not m.group(1).startswith('db_get'):
        continue
    t, col, rw = m.group(2), m.group(3), m.group(1)
    if not OK(t): continue
    T = tables.get(t.upper())
    if not T:
        missing.append('%s (table)' % t); print('%-28s %-34s TABLE NOT IN DB' % (t, col)); continue
    cols = {r[1].upper(): r[1] for r in c.execute('pragma table_info("%s")' % T)}
    if col.upper() not in cols:
        missing.append('%s.%s' % (t, col)); print('%-28s %-34s COLUMN NOT IN DB' % (t, col)); continue
    if t.upper().startswith('CONF'):
        v = c.execute('select "%s" from "%s" where NO=4' % (cols[col.upper()], T)).fetchone()
        v = v[0] if v else 'NO ROW 4'
    else:
        v = [r[0] for r in c.execute('select "%s" from "%s" order by rowid' % (cols[col.upper()], T))]
    d = defaults.get((t.upper(), col.upper()))
    flag = '' if d is None else ('  (= code default)' if str(v) == str(d) else '  (code default %s)' % d)
    print('%-28s %-34s %s %s%s' % (t, col, rw, v, flag))
print('not found:', missing or 'none')
for t in sorted(tables):
    if OK(t):
        n = c.execute('select count(*) from "%s"' % tables[t]).fetchone()[0]
        nos = [r[0] for r in c.execute('select NO from "%s" order by rowid' % tables[t])] if t.startswith('CONF') else []
        print('rows %-28s %d %s' % (t, n, nos[:8]))
