"""Contact sheet of the plane renders (plain Python + Pillow, not Blender).
  python art_src/scripts/planes/make_sheet.py bush
"""
import os, sys
from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
R = os.path.normpath(os.path.join(HERE, '..', '..', 'renders', 'planes'))
stem = sys.argv[1] if len(sys.argv) > 1 else 'bush'
names = ['front34', 'rear34', 'left', 'right', 'front', 'back', 'top', 'nose', 'cabin', 'pilot', 'posed', 'low', 'panel']
cols = 3
tw, th = 800, 534
tiles = []
for n in names:
    p = os.path.join(R, '%s_%s.png' % (stem, n))
    if not os.path.exists(p):
        continue
    im = Image.open(p).convert('RGB')
    k = min(tw / im.width, th / im.height)
    im = im.resize((int(im.width * k), int(im.height * k)), Image.LANCZOS)
    tile = Image.new('RGB', (tw, th), (210, 228, 245))
    tile.paste(im, ((tw - im.width) // 2, (th - im.height) // 2))
    ImageDraw.Draw(tile).text((10, 8), n, fill=(30, 40, 90))
    tiles.append(tile)
rows = (len(tiles) + cols - 1) // cols
sheet = Image.new('RGB', (cols * tw, rows * th), (255, 255, 255))
for k, t in enumerate(tiles):
    sheet.paste(t, ((k % cols) * tw, (k // cols) * th))
out = os.path.join(R, '%s_sheet.png' % stem)
sheet.save(out)
print('wrote', out, sheet.size)
