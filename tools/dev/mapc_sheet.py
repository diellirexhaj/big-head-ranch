# Roads seat: contact sheet of the tour's pictures (to look at many pictures at once).
#   python tools/dev/mapc_sheet.py out.jpg shots/full/mapc_a.png shots/full/mapc_b.png ...
import sys
from PIL import Image, ImageDraw
out = sys.argv[1]
files = sys.argv[2:]
W, H = 640, 360
cols = 2
rows = (len(files) + cols - 1) // cols
sheet = Image.new("RGB", (W * cols, (H + 18) * rows), (30, 30, 30))
d = ImageDraw.Draw(sheet)
for i, f in enumerate(files):
    try:
        im = Image.open(f).convert("RGB").resize((W, H))
    except Exception as e:
        continue
    x = (i % cols) * W
    y = (i // cols) * (H + 18)
    sheet.paste(im, (x, y + 18))
    d.text((x + 4, y + 3), f.split("/")[-1], fill=(255, 220, 120))
sheet.save(out, quality=88)
