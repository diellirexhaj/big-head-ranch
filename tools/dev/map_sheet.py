"""Contact sheet of pictures, for looking at many at once.
   python tools/dev/map_sheet.py OUT.jpg pic1.png pic2.png ...   (3 columns, 640 px wide each, file names under)"""
import os
import sys

from PIL import Image, ImageDraw

out = sys.argv[1]
files = [f for f in sys.argv[2:] if os.path.exists(f)]
W, COLS = 640, 3
tiles = []
for f in files:
    im = Image.open(f).convert("RGB")
    h = int(im.height * W / im.width)
    im = im.resize((W, h))
    t = Image.new("RGB", (W, h + 22), (250, 246, 236))
    t.paste(im, (0, 0))
    ImageDraw.Draw(t).text((6, h + 4), os.path.basename(f), fill=(30, 30, 30))
    tiles.append(t)
if not tiles:
    sys.exit("no pictures")
rows = (len(tiles) + COLS - 1) // COLS
th = max(t.height for t in tiles)
sheet = Image.new("RGB", (W * min(COLS, len(tiles)), th * rows), (250, 246, 236))
for i, t in enumerate(tiles):
    sheet.paste(t, ((i % COLS) * W, (i // COLS) * th))
sheet.save(out, quality=85)
print(out, len(tiles))
