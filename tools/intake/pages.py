# pages.py GUI_DIR [PAGE...] [--calls]
# The page list of a stock screen app that is a set of web pages (the 88PA6270 models: an
# html folder loaded into one document, buttons with onclick handlers). For every page:
#   the pages its buttons lead to (showPage('x') and its like, directly or through a
#   script function the button calls), and with --calls the other functions its buttons call
#   (the commands a page can send).
# At the end: the pages no button leads to (shown by the scripts: messages from the motion
# program), and page names that are shown but have no file.
# PAGE... limits the output to those pages. --deep follows a called function's own calls
# one level further (more pages, more noise). Reads files only.
import sys, os, re, collections

args = [a for a in sys.argv[1:] if not a.startswith('-')]
if not args:
    sys.exit(open(__file__, encoding='utf-8').read().split('import')[0])
root = args[0]
SHOW = re.compile(r"\b(show\w*|goto\w*|go\w*Page|changePage|loadPage)\(\s*['\"]([\w\-]+)['\"]")
CALL = re.compile(r'\b([A-Za-z_]\w*)\s*\(')
SHOWNAME = re.compile(r'(show\w*|goto\w*|go\w*Page|changePage|loadPage)$')
SKIP = {'if', 'for', 'while', 'switch', 'function', 'return', 'clearTimeout', 'setTimeout', 'parseInt', 'typeof', 'catch'}

html, js = {}, []
for d, _, files in os.walk(root):
    if 'bower_components' in d or 'node_modules' in d:
        continue
    for fn in files:
        p = os.path.join(d, fn)
        if fn.endswith('.html'):
            html[os.path.splitext(fn)[0]] = open(p, encoding='utf-8', errors='replace').read()
        elif fn.endswith('.js') and not fn.startswith('jquery') and '.min.' not in fn:
            js.append(open(p, encoding='utf-8', errors='replace').read())

# script functions: name -> body (brace matching from "function NAME(" or "NAME = function(")
funcs = {}
for src in js:
    for m in re.finditer(r'function\s+([A-Za-z_]\w*)\s*\([^)]*\)\s*\{|([A-Za-z_]\w*)\s*=\s*function\s*\([^)]*\)\s*\{', src):
        name = m.group(1) or m.group(2)
        i, depth = m.end(), 1
        while i < len(src) and depth:
            depth += {'{': 1, '}': -1}.get(src[i], 0)
            i += 1
        funcs.setdefault(name, '')
        funcs[name] += src[m.end():i]
loaded = set()
for src in js:
    loaded.update(re.findall(r"\.load\(\s*['\"](?:[\w./]*/)?([\w\-]+)\.html", src))


DEEP = 2 if '--deep' in sys.argv else 1


def targets(text, depth=None, seen=None):
    """Pages a piece of script shows, following the functions it calls (one level; --deep: two)."""
    depth = DEEP if depth is None else depth
    seen = seen or set()
    t = collections.OrderedDict((m.group(2), 1) for m in SHOW.finditer(text))
    if depth:
        for name in CALL.findall(text):
            if name in funcs and name not in seen and not SHOWNAME.match(name):
                seen.add(name)
                for x in targets(funcs[name], depth - 1, seen):
                    t.setdefault(x + ' (via %s)' % name if depth == DEEP else x, 1)
    return list(t)


reached, shown = set(), set()
for src in js:
    shown.update(m.group(2) for m in SHOW.finditer(src))
want = set(args[1:])
print('%d page files, %d loaded by the scripts, %d script functions' % (len(html), len(loaded), len(funcs)))
for page in sorted(html):
    handlers = re.findall(r'on(?:click|touchend|touchstart|mouseup)\s*=\s*"([^"]*)"', html[page])
    t = collections.OrderedDict()
    calls = collections.OrderedDict()
    for h in handlers:
        for x in targets(h):
            t.setdefault(x, 1)
        for name in CALL.findall(h):
            if name not in SKIP and not SHOWNAME.match(name):
                calls.setdefault(name, 1)
    reached.update(x.split(' ')[0] for x in t)
    if want and page not in want:
        continue
    print('== %s%s: %d buttons' % (page, '' if page in loaded else ' (not loaded by a script)', len(handlers)))
    if t:
        print('   to: ' + ', '.join(t))
    if '--calls' in sys.argv and calls:
        print('   calls: ' + ', '.join(calls))
if not want:
    names = set(html)
    print('pages no button leads to (shown by the scripts or never): '
          + ', '.join(sorted(n for n in names - reached)))
    print('of those, shown by a script: ' + ', '.join(sorted(n for n in (names - reached) & shown)))
    print('shown but without a page file: ' + ', '.join(sorted((reached | shown) - names)))
