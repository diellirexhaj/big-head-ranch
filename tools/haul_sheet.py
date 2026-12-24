"""Haul seat: contact sheet of shots/full/haul_*.png (or a given folder/prefix) -> shots/full/haul_sheet.png.
usage: python -I tools/haul_sheet.py [folder] [prefix] [out]"""
import glob
import os
import sys

from PIL import Image, ImageDraw

folder = sys.argv[1] if len(sys.argv) > 1 else "shots/full"
prefix = sys.argv[2] if len(sys.argv) > 2 else "haul_"
out = sys.argv[3] if len(sys.argv) > 3 else os.path.join(folder, "haul_sheet.png")
files = sorted(f for f in glob.glob(os.path.join(folder, prefix + "*.png")) if "sheet" not in f)
if not files:
    print("no pictures")
    sys.exit(0)
W, H = 640, 360
cols = 3
rows = (len(files) + cols - 1) // cols
sheet = Image.new("RGB", (W * cols, (H + 22) * rows), (30, 30, 30))
d = ImageDraw.Draw(sheet)
for i, f in enumerate(files):
    im = Image.open(f).convert("RGB").resize((W, H))
    x, y = (i % cols) * W, (i // cols) * (H + 22)
    sheet.paste(im, (x, y + 22))
    d.text((x + 6, y + 4), os.path.basename(f), fill=(240, 220, 160))
sheet.save(out)
print(out, len(files))
