"""Contact sheet of map package B's tour pictures (test tool): python tools/mapb_sheet.py out.png a.png b.png ...
Each picture is scaled to 800 px wide, two to a row, with its file name under it."""
import sys
from PIL import Image, ImageDraw

out = sys.argv[1]
files = sys.argv[2:]
W = 800
tiles = []
for f in files:
    im = Image.open(f).convert("RGB")
    h = int(im.height * W / im.width)
    im = im.resize((W, h))
    canvas = Image.new("RGB", (W, h + 22), (30, 30, 30))
    canvas.paste(im, (0, 0))
    ImageDraw.Draw(canvas).text((6, h + 5), f.replace("\\", "/").split("/")[-1], fill=(240, 240, 240))
    tiles.append(canvas)
cols = 2
rows = (len(tiles) + cols - 1) // cols
rh = [max(t.height for t in tiles[r * cols:(r + 1) * cols]) for r in range(rows)]
sheet = Image.new("RGB", (W * cols, sum(rh)), (20, 20, 20))
y = 0
for r in range(rows):
    for c in range(cols):
        i = r * cols + c
        if i < len(tiles):
            sheet.paste(tiles[i], (c * W, y))
    y += rh[r]
sheet.save(out, quality=88)
print(out, sheet.size)
