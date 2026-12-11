"""Update 28: no approach bar while the turn is far. In a GPM tree, LeafiaAaTurns.sendTurn's bar
error for a valid distance (always 0 before) becomes LeafiaBar.farErr(distance, unit): -1 (no bar)
beyond LeafiaBar.WINDOW_M, 0 inside it. CarPlay needs no hook: DiPO's LeafiaBar.cpErr does the same.
LeafiaBar.smali (with farErr) must already be in the tree. Idempotent.
usage: hooks28_barerr.py <gpm tree>"""
import os, sys

tree = sys.argv[1]
p = os.path.join(tree, 'com/google/android/projection/leafia/LeafiaAaTurns.smali')
bar = os.path.join(tree, 'com/google/android/projection/leafia/LeafiaBar.smali')
assert 'farErr(FI)I' in open(bar).read(), 'LeafiaBar.smali has no farErr'
s = open(p, newline='').read()
if 'LeafiaBar;->farErr' in s:
    print('gpm: already patched'); sys.exit(0)
i = s.index('.method sendTurn()V')
j = s.index('.end method', i)
body = s[i:j]
nl = '\r\n' if '\r\n' in body else '\n'
old = ':cond_55' + nl + '    move v9, v5' + nl
assert body.count(old) == 1, 'gpm: valid-distance bar error not found once'
F = 'Lcom/google/android/projection/leafia/LeafiaAaTurns;'
new = nl.join([':cond_55',
               '    iget v0, p0, %s->distance:F' % F,
               '    iget v1, p0, %s->unit:I' % F,
               '    invoke-static {v0, v1}, Lcom/google/android/projection/leafia/LeafiaBar;->farErr(FI)I',
               '    move-result v9', ''])
s = s[:i] + body.replace(old, new) + s[j:]
open(p, 'w', newline='').write(s)
print('gpm: patched ' + p)
