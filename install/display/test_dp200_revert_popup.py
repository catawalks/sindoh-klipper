"""Offline test of the screen app's back-to-stock popup (stick_tick ->
two confirmations -> marker + reboot). Nothing is mounted, written or
rebooted: the stick probe, the marker path and the power request are
stubbed. The recovery set and the kernel it needs exist on the DP200 only.
Runs anywhere with Pillow:  python3 test_dp200_revert_popup.py [--board NAME]"""
import os, time
import testkit as K
from testkit import S, check

if S.IS_1X:                               # the way back to stock is theirs, not this app's
    ui = K.new_ui()
    ui.screen = 'power'
    ui.render()
    check('no TO STOCK button', 'TO STOCK' not in K.labels)
    S.usb_disks = lambda: ['sdb']
    ui.stick_tick()
    check('a stick asks nothing', ui.confirm is None and not ui.stk['busy'])
    K.skip('back-to-stock popup', 'no recovery set in NAND, no nandwdt kernel')
    K.finish()

T = K.TMP
S.OUR_KERNEL = T                          # "our kernel": the path exists
disks, sindoh, powered = [], set(), []
S.usb_disks = lambda: list(disks)
S.sindoh_stick = lambda d: d in sindoh

def tick(ui):
    ui.stk['checked'] = 0
    ui.stick_tick()
    for _ in range(100):                  # the probe runs in a thread
        if not ui.stk['busy']:
            break
        time.sleep(0.01)
    ui.stk['checked'] = 0
    ui.stick_tick()

def new_ui(state='standby'):
    ui = S.UI()
    ui.st = {'print_stats': {'state': state}}
    ui.power_request = lambda what: powered.append(what)
    return ui

def tap(ui, which):                       # YES / NO of the shown confirm
    q = ui.confirm
    ui.confirm = None                     # as on_touch does
    ui.run(q[1] if which == 'yes' else (q[2] if len(q) > 2 else ('cancel',)))

ui = new_ui()
tick(ui)
check('no stick: no popup', ui.confirm is None)
disks[:] = ['sda']
tick(ui)
check('plain stick: no popup', ui.confirm is None)

disks[:], sindoh = [], {'sdb'}
tick(ui)
disks[:] = ['sdb']
tick(ui)
check('Sindoh stick: first question', ui.confirm is not None and 'Sindoh' in ui.confirm[0])
tap(ui, 'yes')
check('first YES: second question', ui.confirm is not None and 'returns the printer' in ui.confirm[0])
check('  nothing written yet', not os.path.exists(S.REVERT_MARK) and not powered)
tap(ui, 'no')
check('second NO: nothing written, no reboot', not os.path.exists(S.REVERT_MARK) and not powered)
tick(ui)
check('same stick still in: not asked again', ui.confirm is None)
disks[:] = []
tick(ui)
disks[:] = ['sdb']
tick(ui)
check('plugged in again: asked again', ui.confirm is not None)
tap(ui, 'no')
check('first NO: nothing written', not os.path.exists(S.REVERT_MARK) and not powered)

disks[:] = []
tick(ui)
disks[:] = ['sdb']
tick(ui)
tap(ui, 'yes')
tap(ui, 'yes')
check('YES, YES: marker written, reboot requested',
      os.path.exists(S.REVERT_MARK) and powered == ['reboot'])
os.remove(S.REVERT_MARK)
powered.clear()

ui = new_ui('printing')
disks[:] = []
tick(ui)
disks[:] = ['sdb']
tick(ui)
check('while printing: no popup', ui.confirm is None)
ui.st = {'print_stats': {'state': 'complete'}}
tick(ui)
check('after the print: asked', ui.confirm is not None)

ui = new_ui()                             # POWER -> TO STOCK
ui.run(S.back_to_stock_confirm())
check('TO STOCK: first question', ui.confirm is not None and 'stock Sindoh' in ui.confirm[0])
tap(ui, 'yes')
check('TO STOCK YES: second question', ui.confirm is not None and 'returns the printer' in ui.confirm[0])
tap(ui, 'no')
check('TO STOCK, second NO: nothing written', not os.path.exists(S.REVERT_MARK) and not powered)
ui.run(S.back_to_stock_confirm())
tap(ui, 'yes')
tap(ui, 'yes')
check('TO STOCK YES, YES: marker + reboot', os.path.exists(S.REVERT_MARK) and powered == ['reboot'])
os.remove(S.REVERT_MARK)
powered.clear()

ui = new_ui()
S.OUR_KERNEL = os.path.join(T, 'absent')  # the stock kernel (interim install)
disks[:] = []
tick(ui)
disks[:] = ['sdb']
tick(ui)
check('stock kernel: never asks', ui.confirm is None)

K.finish()
