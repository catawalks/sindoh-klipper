# dbread.py KARAS.DB [PAIRS.txt] : read a printer's settings database the
# way Sindoh's motion program does (read-only), for any model.
#
# PAIRS: lines "TABLE.COLUMN [flags]" (default db_pairs_1x.txt beside this
# file; dbcalls.py lists a program's own pairs). The row rule is the
# program's getter: CONF* tables row NO=4, RECD* the last row, every other
# table row NO=1; the per-material and per-channel tables
# (MCONF_FILAMENT_TYPE, MCONF_ENGINE_FILTERING) all rows.
#
# Only the engine and offset tables are ever opened (CONF_ENGINE_*,
# CONF_MACHINE_OFFSET, MCONF_FILAMENT_TYPE, MCONF_ENGINE_FILTERING): the
# others hold serial numbers, accounts, network settings and history. A
# pair outside them is skipped, whatever the list says.
#
# Output: one line per pair with its value, "COLUMN NOT IN DB" or "TABLE
# NOT IN DB"; then the columns this database has in those tables that the
# list does not name (another model's own settings); then the row count
# of each table. Exit 0.
import os, re, sqlite3, sys

def allowed(t):
    t = t.upper()
    return t.startswith('CONF_ENGINE_') or t in ('CONF_MACHINE_OFFSET', 'MCONF_FILAMENT_TYPE', 'MCONF_ENGINE_FILTERING')

def main():
    if len(sys.argv) < 2:
        sys.exit('usage: dbread.py KARAS.DB [PAIRS.txt]')
    pairs_file = sys.argv[2] if len(sys.argv) > 2 else os.path.join(os.path.dirname(os.path.abspath(__file__)), 'db_pairs_1x.txt')
    db = sqlite3.connect('file:%s?mode=ro' % os.path.abspath(sys.argv[1]).replace(chr(92), '/'), uri=True)
    tables = {r[0].upper(): r[0] for r in db.execute("select name from sqlite_master where type='table'") if allowed(r[0])}
    cols = {t: {r[1].upper(): r[1] for r in db.execute('pragma table_info("%s")' % tables[t])} for t in tables}
    seen, n_ok, n_nocol, n_notab, skipped = set(), 0, 0, 0, 0
    for line in open(pairs_file):
        m = re.match(r'\s*(\w+)\s*\.\s*(\w+)\s*(\S*)', line)
        if not m or line.lstrip().startswith('#'):
            continue
        t, c, flags = m.group(1), m.group(2), m.group(3)
        if not allowed(t):
            skipped += 1
            continue
        T, C = t.upper(), c.upper()
        if (T, C) in seen:
            continue
        seen.add((T, C))
        if T not in tables:
            n_notab += 1
            print('%-26s %-36s %-3s TABLE NOT IN DB' % (t, c, flags))
            continue
        if C not in cols[T]:
            n_nocol += 1
            print('%-26s %-36s %-3s COLUMN NOT IN DB' % (t, c, flags))
            continue
        q = 'select "%s" from "%s"' % (cols[T][C], tables[T])
        if T.startswith('MCONF'):
            v = [r[0] for r in db.execute(q + ' order by rowid')]
        elif T.startswith('CONF'):
            r = db.execute(q + ' where NO=4').fetchone()
            v = r[0] if r else 'NO ROW 4'
        elif T.startswith('RECD'):
            r = db.execute(q + ' order by rowid desc limit 1').fetchone()
            v = r[0] if r else 'NO ROW'
        else:
            r = db.execute(q + ' where NO=1').fetchone()
            v = r[0] if r else 'NO ROW 1'
        n_ok += 1
        print('%-26s %-36s %-3s %s' % (t, c, flags, v))
    print('\n%d pairs read, %d columns not in this database, %d tables not in it%s'
          % (n_ok, n_nocol, n_notab, ', %d pairs outside the engine tables skipped' % skipped if skipped else ''))
    extra = [(t, c) for t in sorted(cols) for c in sorted(cols[t]) if (t, c) not in seen and c != 'NO']
    print('%d columns of this database are not in the list:' % len(extra))
    for t, c in extra:
        print('  %s.%s' % (tables[t], cols[t][c]))
    print()
    for t in sorted(tables):
        n = db.execute('select count(*) from "%s"' % tables[t]).fetchone()[0]
        nos = [r[0] for r in db.execute('select NO from "%s" order by rowid' % tables[t])] if 'NO' in cols[t] else []
        print('rows %-26s %d %s' % (tables[t], n, nos[:8]))

main()
