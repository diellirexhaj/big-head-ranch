"""Items seat: contact sheet of tour pictures. usage: python tools/items_sheet.py OUT.png pattern1 [pattern2 ...]
Each picture is scaled to 480 wide, 3 per row, with its file name under it."""
import glob
import io
import os
import sys

from PIL import Image, ImageDraw

out = sys.argv[1]
files = []
for pat in sys.argv[2:]:
    files += sorted(glob.glob(pat))
W, cols = 480, 3
thumbs = []
for f in files:
    im = Image.open(f).convert("RGB")
    h = int(im.height * W / im.width)
    thumbs.append((os.path.basename(f), im.resize((W, h))))
if not thumbs:
    print("no pictures")
    sys.exit(1)
th = max(t[1].height for t in thumbs) + 18
rows = (len(thumbs) + cols - 1) // cols
sheet = Image.new("RGB", (W * cols, th * rows), (30, 30, 30))
d = ImageDraw.Draw(sheet)
for i, (n, im) in enumerate(thumbs):
    x, y = (i % cols) * W, (i // cols) * th
    sheet.paste(im, (x, y))
    d.text((x + 4, y + im.height + 3), n, fill=(240, 230, 210))
sheet.save(out)
print(out, len(thumbs))
