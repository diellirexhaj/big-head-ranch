"""Farm seat: contact sheets of the tour pictures (shots/full/farm_*.png -> shots/full/sheet_farm_N.jpg).
usage: python tools/farm_sheet.py [prefix]      (prefix default "farm_", e.g. "farm_friend_")
"""
import glob, io, os, sys
from PIL import Image, ImageDraw

root = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "shots", "full")
prefix = sys.argv[1] if len(sys.argv) > 1 else "farm_"
files = sorted(f for f in glob.glob(os.path.join(root, prefix + "*.png")))
if prefix == "farm_":
    files = [f for f in files if "farm_friend_" not in os.path.basename(f)]
cols, per = 2, 6
tw, th = 960, 540
for n in range(0, len(files), per):
    chunk = files[n:n + per]
    rows = (len(chunk) + cols - 1) // cols
    sheet = Image.new("RGB", (cols * tw, rows * (th + 26)), (30, 26, 22))
    d = ImageDraw.Draw(sheet)
    for i, f in enumerate(chunk):
        im = Image.open(f).convert("RGB").resize((tw, th), Image.LANCZOS)
        x, y = (i % cols) * tw, (i // cols) * (th + 26)
        sheet.paste(im, (x, y + 26))
        d.text((x + 8, y + 6), os.path.basename(f), fill=(246, 236, 218))
    out = os.path.join(root, "sheet_%s%d.jpg" % (prefix, n // per + 1))
    sheet.save(out, quality=88)
    print("wrote", out)
