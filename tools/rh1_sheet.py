"""rh1 seat: contact sheets of the town re-housing pictures (shots/full/rh1_*.png) -> shots/full/rh1_sheet_<n>.png.
Usage: python tools/rh1_sheet.py [filter] [per_sheet]"""
import glob, os, sys
from PIL import Image, ImageDraw

flt = sys.argv[1] if len(sys.argv) > 1 else ""
per = int(sys.argv[2]) if len(sys.argv) > 2 else 12
files = sorted(f for f in glob.glob("shots/full/rh1_*.png") if "sheet" not in f and flt in os.path.basename(f))
W, H, COLS = 480, 270, 3
for k in range(0, len(files), per):
    chunk = files[k:k + per]
    rows = (len(chunk) + COLS - 1) // COLS
    sheet = Image.new("RGB", (W * COLS, (H + 18) * rows), (20, 20, 20))
    d = ImageDraw.Draw(sheet)
    for i, f in enumerate(chunk):
        im = Image.open(f).convert("RGB").resize((W, H))
        x, y = (i % COLS) * W, (i // COLS) * (H + 18)
        sheet.paste(im, (x, y + 18))
        d.text((x + 4, y + 3), os.path.basename(f)[4:-4], fill=(255, 220, 120))
    out = "shots/full/rh1_sheet_%s%d.png" % (flt + "_" if flt else "", k // per)
    sheet.save(out)
    print(out, len(chunk))
