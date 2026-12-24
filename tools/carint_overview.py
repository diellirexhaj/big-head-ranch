"""carint seat: ONE overview sheet - a row per car type: open door | driver's eye by day | by night | from the street.
python tools/carint_overview.py  ->  shots/full/carint_overview.png (and _a / _b halves for easy viewing)"""
import os
from PIL import Image, ImageDraw

S = 'shots/full'
TYPES = ['bramble', 'bramble_worn', 'zephyr', 'hauler', 'comet', 'woolly', 'puddle', 'snowdrift', 'flatbed',
         'tumbleweed', 'gizmo', 'frosty', 'jamboree', 'rallycar', 'driftcar', 'dragcar']
VIEWS = ['door', 'eye_day', 'eye_night', 'out']
W, H = 400, 225


def sheet(types, path):
    im = Image.new('RGB', (W * len(VIEWS), H * len(types)), (24, 24, 28))
    d = ImageDraw.Draw(im)
    for r, t in enumerate(types):
        for c, v in enumerate(VIEWS):
            p = os.path.join(S, 'carint_%s_%s.png' % (t, v))
            if os.path.exists(p):
                im.paste(Image.open(p).convert('RGB').resize((W, H)), (c * W, r * H))
            d.rectangle((c * W, r * H, c * W + 170, r * H + 16), fill=(20, 20, 24))
            d.text((c * W + 4, r * H + 2), '%s %s' % (t, v), fill=(235, 225, 190))
    im.save(path)
    print('wrote', path, im.size)


sheet(TYPES, os.path.join(S, 'carint_overview.png'))
sheet(TYPES[:8], os.path.join(S, 'carint_overview_a.png'))
sheet(TYPES[8:], os.path.join(S, 'carint_overview_b.png'))
