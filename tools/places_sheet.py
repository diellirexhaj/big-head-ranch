"""Contact sheet of the places tour: python -I tools/places_sheet.py [prefix] -> shots/full/places_sheet_<n>.jpg"""
import glob, io, os, sys
from PIL import Image, ImageDraw

pre = sys.argv[1] if len(sys.argv) > 1 else "places_"
files = sorted(f for f in glob.glob("shots/full/%s*.png" % pre) if "sheet" not in f)
W, H, COLS, PER = 640, 360, 2, 8
for page in range(0, len(files), PER):
    chunk = files[page:page + PER]
    rows = (len(chunk) + COLS - 1) // COLS
    sheet = Image.new("RGB", (W * COLS, (H + 22) * rows), (20, 20, 20))
    d = ImageDraw.Draw(sheet)
    for i, f in enumerate(chunk):
        im = Image.open(f).convert("RGB").resize((W, H))
        x, y = (i % COLS) * W, (i // COLS) * (H + 22)
        sheet.paste(im, (x, y + 22))
        d.text((x + 6, y + 4), os.path.basename(f), fill=(255, 230, 150))
    out = "shots/full/places_sheet_%d.jpg" % (page // PER + 1)
    sheet.save(out, quality=82)
    print(out)
