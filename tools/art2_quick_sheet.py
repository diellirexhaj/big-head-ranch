# A quick look sheet of some picture files:  python tools/art2_quick_sheet.py out.png cols scale file [file ...]
import sys, os, glob
from PIL import Image, ImageDraw
out, cols, scale = sys.argv[1], int(sys.argv[2]), float(sys.argv[3])
files = []
for a in sys.argv[4:]:
    g = sorted(glob.glob(a))
    files += g if g else []
ims = []
for f in files:
    im = Image.open(f).convert("RGB")
    im = im.resize((int(im.width * scale), int(im.height * scale)), Image.LANCZOS)
    ImageDraw.Draw(im).text((6, 4), os.path.splitext(os.path.basename(f))[0], fill=(30, 40, 120))
    ims.append(im)
if not ims:
    print("no pictures")
    sys.exit(0)
rows = [ims[i:i + cols] for i in range(0, len(ims), cols)]
w = max(sum(im.width for im in r) for r in rows)
h = sum(max(im.height for im in r) for r in rows)
sh = Image.new("RGB", (w, h), (233, 226, 208))
y = 0
for r in rows:
    x = 0
    for im in r:
        sh.paste(im, (x, y))
        x += im.width
    y += max(im.height for im in r)
sh.save(out)
print("wrote", out, sh.size)
