# Contact sheets of the story tour pictures, to look at many at once.
# usage: python tools/story_sheet.py <width tag: 1600|1280> [cols] [first] [count]
import glob, io, os, sys
from PIL import Image

tag = sys.argv[1] if len(sys.argv) > 1 else "1600"
cols = int(sys.argv[2]) if len(sys.argv) > 2 else 2
first = int(sys.argv[3]) if len(sys.argv) > 3 else 0
count = int(sys.argv[4]) if len(sys.argv) > 4 else 4
files = sorted(glob.glob("shots/full/story_%s_*.png" % tag))[first:first + count]
if not files:
    print("no pictures for", tag)
    sys.exit(0)
tw = 960
ims = []
for f in files:
    im = Image.open(f).convert("RGB")
    th = int(im.height * tw / im.width)
    ims.append(im.resize((tw, th), Image.LANCZOS))
rows = (len(ims) + cols - 1) // cols
th = ims[0].height
sheet = Image.new("RGB", (cols * tw, rows * th), (30, 30, 30))
for i, im in enumerate(ims):
    sheet.paste(im, ((i % cols) * tw, (i // cols) * th))
out = "shots/full/_sheet_%s_%02d.jpg" % (tag, first)
sheet.save(out, quality=88)
print(out, [os.path.basename(f) for f in files])
