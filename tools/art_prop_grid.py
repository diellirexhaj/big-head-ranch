# Quick grid of one view of many props: python tools/art_prop_grid.py OUT VIEW name name ...
import os, sys
from PIL import Image, ImageDraw, ImageFont
out, view, names = sys.argv[1], sys.argv[2], sys.argv[3:]
tw, cols = 300, 5
f = ImageFont.truetype("C:/Windows/Fonts/segoeui.ttf", 14)
ims = []
for n in names:
    p = "shots/full/%s_frames/%s.png" % (n, view)
    if os.path.exists(p):
        im = Image.open(p).convert("RGB")
        ims.append((n, im.resize((tw, int(im.height * tw / im.width)))))
th = ims[0][1].height + 20
rows = (len(ims) + cols - 1) // cols
s = Image.new("RGB", (cols * tw, rows * th), (250, 245, 233))
d = ImageDraw.Draw(s)
for i, (n, im) in enumerate(ims):
    x, y = (i % cols) * tw, (i // cols) * th
    s.paste(im, (x, y))
    d.text((x + 4, y + im.height + 1), n, fill=(40, 30, 20), font=f)
s.save("shots/full/" + out + ".png")
print(out, s.size)
