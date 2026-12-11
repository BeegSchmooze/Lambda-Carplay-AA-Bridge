"""Update 30: wireless Android Auto at car start (see LeafiaApRetry.java). In a GPM tree,
GalReceiverService.requestWLDeviceReadyStatusUpdate first calls LeafiaApRetry.onReady(this, info,
ready). LeafiaApRetry.smali must already be in the tree. Idempotent.
usage: hooks30_apretry.py <gpm tree>"""
import os, sys

tree = sys.argv[1]
d = os.path.join(tree, 'com/google/android/projection/service')
assert os.path.exists(os.path.join(d, 'LeafiaApRetry.smali')), 'LeafiaApRetry.smali missing'
p = os.path.join(d, 'GalReceiverService.smali')
s = open(p, newline='').read()
if 'LeafiaApRetry;->onReady' in s:
    print('gpm: already patched'); sys.exit(0)
head = '.method public final requestWLDeviceReadyStatusUpdate(Landroid/phoneprojection/WLDeviceInfo;I)V'
assert s.count(head) == 1, 'ready method not found once'
i = s.index(head)
nl = '\r\n' if '\r\n' in s[i:i + 400] else '\n'
reg = '    .registers 6' + nl
j = s.index(reg, i)
assert j - i < 200, 'unexpected method header'
j += len(reg)
call = ('    invoke-static {p0, p1, p2}, Lcom/google/android/projection/service/LeafiaApRetry;'
        '->onReady(Landroid/content/Context;Ljava/lang/Object;I)V' + nl + nl)
s = s[:j] + nl + call + s[j:]
open(p, 'w', newline='').write(s)
print('gpm: patched ' + p)
