"""Contact sheets of the planes tour pictures: python tools/planes_sheet.py [prefix]
Reads shots/full/<prefix>*.png (default: planes_) and writes shots/full/_sheet_<prefix><n>.png (12 pictures each)."""
import glob
import io
import os
import sys

from PIL import Image, ImageDraw

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
OUT = os.path.join(ROOT, "shots", "full")
prefix = sys.argv[1] if len(sys.argv) > 1 else "planes_"
files = sorted(f for f in glob.glob(os.path.join(OUT, prefix + "*.png")))
W, H, COLS, PER = 640, 360, 3, 12
for page in range(0, len(files), PER):
    part = files[page:page + PER]
    rows = (len(part) + COLS - 1) // COLS
    sheet = Image.new("RGB", (W * COLS, (H + 22) * rows), (250, 246, 236))
    d = ImageDraw.Draw(sheet)
    for i, f in enumerate(part):
        im = Image.open(f).convert("RGB")
        im.thumbnail((W, H))
        x, y = (i % COLS) * W, (i // COLS) * (H + 22)
        sheet.paste(im, (x, y + 22))
        d.text((x + 6, y + 5), os.path.basename(f)[:-4], fill=(59, 42, 32))
    name = os.path.join(OUT, "_sheet_%s%d.png" % (prefix, page // PER + 1))
    sheet.save(name)
    print(name)
