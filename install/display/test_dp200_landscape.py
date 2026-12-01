"""Offline test for the landscape layout of dp200_screen.py (3DWOX 7X / 5X):
the frame's size and halves, the framebuffer write, and a tap on the
status panel and on a scaled button. Nothing is sent to the printer; needs
a running Moonraker for the read-only status query.
    DP200_SCREEN_LANDSCAPE=1 /usr/bin/python3 test_dp200_landscape.py"""
import os, sys, tempfile
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
os.environ['DP200_SCREEN_LANDSCAPE'] = '1'
import dp200_screen as S

S.post = lambda path, body=None: None
S.UI.emergency_stop = lambda self: None
fails = 0

def check(what, ok):
    global fails
    print('%s  %s' % ('ok  ' if ok else 'FAIL', what))
    fails += not ok

check('landscape mode, 1024 x 600, pages at x %d' % S.PAGE_X,
      S.LANDSCAPE and (S.FB_W, S.FB_H) == (1024, 600) and S.PAGE_X + S.PAGE_W == S.FB_W)

ui = S.UI()
ui.settings = {}
ui.st = S.query()
im = ui.frame()
check('frame is %dx%d' % im.size, im.size == (S.FB_W, S.FB_H))
check('status panel drawn (not background only)',
      Image.new('RGB', (S.PAGE_X, S.FB_H), S.C_BG).tobytes() != im.crop((0, 0, S.PAGE_X, S.FB_H)).tobytes())

# the page half is the page, scaled
page = ui.render().resize((S.PAGE_W, S.FB_H), Image.Resampling.BOX)
check('page half = the scaled page', im.crop((S.PAGE_X, 0, S.FB_W, S.FB_H)).tobytes() == page.tobytes())

# the framebuffer write: a whole frame, then nothing for an unchanged one
with tempfile.NamedTemporaryFile(delete=False) as f:
    f.write(b'\0' * S.FB_W * S.FB_H * S.FB_BYTES)
p = S.Panel(f.name)
p.show(im)
with open(f.name, 'rb') as g:
    raw = g.read()
check('fb holds the frame', raw[:S.FB_W * S.FB_H * S.FB_BYTES] == S.rgb565(im))
os.truncate(f.name, 0)
p.show(im)
check('unchanged frame writes nothing', os.path.getsize(f.name) == 0)
p.f.close()
os.remove(f.name)

# taps: the status panel has no buttons; a scaled button is hit
check('tap on the status panel -> nowhere', S.land_to_page(100, 300) == (-1, -1))
ui.screen = 'home'
ui.render()
box, action = next(b for b in ui.buttons if b[1] == ('screen', 'move'))
x = S.PAGE_X + (box[0] + box[2]) / 2 * S.PAGE_S
y = (box[1] + box[3]) / 2 * S.PAGE_S
u, v = S.land_to_page(x, y)
check('tap at %d,%d -> MOVE' % (x, y), ui.hit(u, v) == ('screen', 'move'))

print('%d failed' % fails)
sys.exit(1 if fails else 0)
