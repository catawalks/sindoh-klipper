"""Offline test for the landscape layout of dp200_screen.py (3DWOX 7X / 5X):
the frame's size and halves, the framebuffer write, and a tap on the
status panel and on a scaled button. Nothing is sent to a printer
(testkit.py). Without --board it takes the 7X's board.
    python3 test_dp200_landscape.py [--board NAME]"""
import os, sys, tempfile
from PIL import Image

if '--board' not in sys.argv:
    os.environ.setdefault('DP200_SCREEN_BOARD', 'H_r1')
import testkit as K
from testkit import S, check

if not S.LANDSCAPE:
    K.check('portrait: the frame is the page', K.new_ui().frame().size == (S.PW, S.PH))
    K.skip('landscape layout and touch', 'a portrait panel')
    K.finish()

check('landscape mode, 1024 x 600, pages at x %d' % S.PAGE_X,
      S.LANDSCAPE and (S.FB_W, S.FB_H) == (1024, 600) and S.PAGE_X + S.PAGE_W == S.FB_W)

ui = K.new_ui()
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

# touch events as the 7X's Goodix driver may send them, through the stock
# calibration (CAL_LAND, tslib form)
A, KEY, SYN = S.EV_ABS, S.EV_KEY, S.EV_SYN
rx, ry = K.raw_panel(x, y)
if os.path.exists('/etc/dp200/pointercal'):
    K.skip('stock calibration', 'this printer has its own')
else:
    check('stock calibration: raw (0, 0) -> panel (1028, 606)',
          (round(S.CAL_LAND[2] / S.CAL_LAND[6]), round(S.CAL_LAND[5] / S.CAL_LAND[6])) == (1028, 606))

t = K.FakeTouch()          # protocol B: slots, only what changed
t.send((A, S.ABS_MT_TRACKING_ID, 1), (A, S.ABS_MT_X, rx), (A, S.ABS_MT_Y, ry), (SYN, S.SYN_REPORT, 0))
t.send((A, S.ABS_MT_X, rx + 1), (SYN, S.SYN_REPORT, 0))
t.send((A, 0x30, 9), (SYN, S.SYN_REPORT, 0))          # a size change only
evs = t.poll()
t.send((A, S.ABS_MT_TRACKING_ID, -1), (SYN, S.SYN_REPORT, 0))
evs += t.poll()
kinds = [e[0] for e in evs]
check('protocol B: down, up %s' % kinds, kinds == ['down', 'up'])
check('protocol B: the tap lands on MOVE', ui.hit(*evs[0][1:]) == ('screen', 'move'))

t = K.FakeTouch()          # protocol A with BTN_TOUCH (Goodix's default)
for i in range(3):
    t.send((KEY, S.BTN_TOUCH, 1), (A, S.ABS_MT_X, rx), (A, S.ABS_MT_Y, ry), (SYN, 2, 0), (SYN, S.SYN_REPORT, 0))
t.send((KEY, S.BTN_TOUCH, 0), (SYN, 2, 0), (SYN, S.SYN_REPORT, 0))
evs = t.poll()
kinds = [e[0] for e in evs]
check('protocol A: down, move, up %s' % kinds, kinds == ['down', 'move', 'up'])
check('protocol A: the tap lands on MOVE', ui.hit(*evs[-1][1:]) == ('screen', 'move'))

# side names: on the 7X nozzle 1 is the left head (on the 2X the right one)
drawn = []
_text = S.ImageDraw.ImageDraw.text
S.ImageDraw.ImageDraw.text = lambda self, xy, text, *a, **k: drawn.append(str(text)) or _text(self, xy, text, *a, **k)
ui.screen = 'filament'
ui.frame()
S.ImageDraw.ImageDraw.text = _text
side = [t for t in drawn if t.startswith('Nozzle') and '-' in t]
page = [t for t in drawn if t.endswith(' head')]
check('status panel and page name the same sides', side == ['Nozzle 1 - left', 'Nozzle 2 - right']
      and page == ['left head', 'right head'], (side, page))
K.finish()
