"""Social seat: contact sheet of pictures (to look at many in one go).
usage: python tools/social_sheet.py <out.png> <glob> [cols]"""
import glob
import io
import sys

from PIL import Image, ImageDraw

out, pat = sys.argv[1], sys.argv[2]
cols = int(sys.argv[3]) if len(sys.argv) > 3 else 3
files = sorted(glob.glob(pat))
if not files:
    print("no pictures for", pat)
    sys.exit(1)
w, h = 640, 360
rows = (len(files) + cols - 1) // cols
sheet = Image.new("RGB", (cols * w, rows * (h + 22)), (30, 30, 30))
d = ImageDraw.Draw(sheet)
for i, f in enumerate(files):
    im = Image.open(f).convert("RGB")
    im.thumbnail((w, h))
    x, y = (i % cols) * w, (i // cols) * (h + 22)
    sheet.paste(im, (x, y + 22))
    d.text((x + 6, y + 4), f.replace("\\", "/").split("/")[-1], fill=(240, 230, 200))
sheet.save(out)
print(out, len(files), "pictures")
