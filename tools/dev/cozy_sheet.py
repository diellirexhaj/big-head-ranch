# Cozy seat: contact sheet of tour pictures.  python tools/dev/cozy_sheet.py "shots/full/cozy_room_*.png" out.png [cols] [width]
import glob, sys
from PIL import Image, ImageDraw

pat = sys.argv[1]
out = sys.argv[2]
cols = int(sys.argv[3]) if len(sys.argv) > 3 else 3
tw = int(sys.argv[4]) if len(sys.argv) > 4 else 560
files = sorted(glob.glob(pat))
if not files:
    print("no files for", pat)
    sys.exit(0)
th = tw * 9 // 16
rows = (len(files) + cols - 1) // cols
sheet = Image.new("RGB", (cols * tw, rows * (th + 18)), (30, 30, 30))
d = ImageDraw.Draw(sheet)
for i, f in enumerate(files):
    im = Image.open(f).convert("RGB").resize((tw, th))
    x = (i % cols) * tw
    y = (i // cols) * (th + 18)
    sheet.paste(im, (x, y + 18))
    d.text((x + 4, y + 3), f.replace("\\", "/").split("/")[-1], fill=(255, 230, 160))
sheet.save(out)
print(out, len(files))
