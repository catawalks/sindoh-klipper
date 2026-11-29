# Build the default database the motion program would create: run its embedded SQL text (CREATE/INSERT/ALTER/UPDATE,
# in file order) in an in-memory sqlite on the PC and save the engine/config tables' rows. Text is read, no vendor code runs.
import sys, re, sqlite3
d = open(sys.argv[1], 'rb').read()
c = sqlite3.connect(':memory:')
ok = bad = 0; errs = []
for m in re.finditer(rb'[\x20-\x7e\t]{12,}', d):
    s = m.group().decode()
    if not re.match(r'\s*(CREATE TABLE|INSERT|ALTER TABLE|UPDATE|DELETE|DROP|REPLACE)\b', s, re.I): continue
    if '%' in s and re.search(r'%[sdlf0-9]', s): continue
    try: c.execute(s); ok += 1
    except Exception as e: bad += 1; errs.append('%06x %s :: %s' % (m.start(), s[:70], e))
print('statements run', ok, 'failed', bad)
out = open(sys.argv[2], 'w', encoding='utf-8')
OK = lambda t: t.upper().startswith(('CONF_ENGINE_', 'MCONF_')) or t.upper() in ('CONF_MACHINE_OFFSET', 'INST_ENGINE_GENERAL', 'CONF_OBJECT_DETECT')
for (t,) in c.execute("select name from sqlite_master where type='table' order by name").fetchall():
    if not OK(t): continue
    cols = [r[1] for r in c.execute('pragma table_info("%s")' % t)]
    rows = c.execute('select * from "%s"' % t).fetchall()
    out.write('## %s (%d rows)\n' % (t, len(rows)))
    for r in rows:
        if t.upper().startswith('CONF') and r[0] != 4: continue
        for k, v in zip(cols, r): out.write('%s . %s [NO=%s] = %s\n' % (t, k, r[0], v))
out.write('\n## failed statements\n' + '\n'.join(errs) + '\n')
print('tables:', ', '.join(t for (t,) in c.execute("select name from sqlite_master where type='table' order by name") if OK(t)))
