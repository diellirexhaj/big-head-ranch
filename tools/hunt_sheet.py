# Contact sheet of the hunt pictures: python tools/hunt_sheet.py <prefix> <out.png> [cols]
import glob
import sys

from PIL import Image, ImageDraw

prefix, out = sys.argv[1], sys.argv[2]
cols = int(sys.argv[3]) if len(sys.argv) > 3 else 3
files = sorted(glob.glob("shots/full/%s*.png" % prefix))
files = [f for f in files if "sheet" not in f]
if not files:
    sys.exit("no pictures for " + prefix)
w, h = 640, 360
rows = (len(files) + cols - 1) // cols
sheet = Image.new("RGB", (cols * w, rows * (h + 22)), (30, 30, 30))
d = ImageDraw.Draw(sheet)
for i, f in enumerate(files):
    im = Image.open(f).convert("RGB").resize((w, h))
    x, y = (i % cols) * w, (i // cols) * (h + 22)
    sheet.paste(im, (x, y + 22))
    d.text((x + 6, y + 5), f.replace("\\", "/").split("/")[-1], fill=(240, 220, 160))
sheet.save(out)
print(out, len(files))
