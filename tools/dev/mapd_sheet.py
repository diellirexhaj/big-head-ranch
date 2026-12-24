"""mapd seat: contact sheets of the tour pictures (to look at many at once).
usage: python tools/dev/mapd_sheet.py <out.jpg> <cols> <cell width> <picture> [<picture> ...]
"""
import sys
from PIL import Image, ImageDraw

out, cols, cw = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])
files = sys.argv[4:]
ims = []
for f in files:
    try:
        im = Image.open(f).convert("RGB")
    except Exception as e:  # a picture that was not made: leave its place empty
        print("missing", f, e)
        continue
    ch = int(im.height * cw / im.width)
    im = im.resize((cw, ch), Image.LANCZOS)
    d = ImageDraw.Draw(im)
    name = f.replace("\\", "/").split("/")[-1].replace("mapd_", "").replace(".png", "")
    d.rectangle([0, 0, 8 + 7 * len(name), 16], fill=(0, 0, 0))
    d.text((4, 2), name, fill=(255, 255, 255))
    ims.append(im)
if not ims:
    sys.exit("no pictures")
ch = max(i.height for i in ims)
rows = (len(ims) + cols - 1) // cols
sheet = Image.new("RGB", (cols * cw, rows * ch), (30, 30, 30))
for k, im in enumerate(ims):
    sheet.paste(im, ((k % cols) * cw, (k // cols) * ch))
sheet.save(out, quality=88)
print("wrote", out, sheet.size)
