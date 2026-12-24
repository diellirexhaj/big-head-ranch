"""--- rh2 seat --- contact sheet of the rh2 tour pictures: python tools/rh2_sheet.py <out.png> <pattern...>"""
import glob
import sys
from PIL import Image, ImageDraw

out = sys.argv[1]
files = []
for pat in sys.argv[2:]:
    files += sorted(glob.glob(pat))
W, H = 640, 360
cols = 3
rows = (len(files) + cols - 1) // cols
sheet = Image.new("RGB", (W * cols, (H + 22) * rows), (30, 30, 30))
d = ImageDraw.Draw(sheet)
for i, f in enumerate(files):
    im = Image.open(f).convert("RGB").resize((W, H))
    x, y = (i % cols) * W, (i // cols) * (H + 22)
    sheet.paste(im, (x, y + 22))
    d.text((x + 6, y + 4), f.replace("\\", "/").split("/")[-1], fill=(255, 230, 150))
sheet.save(out)
print(out, len(files))
