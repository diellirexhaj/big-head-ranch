# Before / after sheet of the fronts kit from the game tour: python tools/fronts_sheet.py
# Reads shots/full/art_fronts_game_<house|shop>_<before|after>.png, writes shots/full/art_fronts_game_sheet.png.
import os
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
D = os.path.join(ROOT, "shots", "full")
PAPER, INK = (246, 236, 218), (59, 42, 32)
try:
    font = ImageFont.truetype(os.path.join(ROOT, "assets/fonts/patrickhand/PatrickHand-Regular.ttf"), 34)
except Exception:
    font = ImageFont.load_default()
W, H = 800, 450
rows = [r for r in ("house", "shop") if os.path.exists(os.path.join(D, "art_fronts_game_%s_before.png" % r))]
sheet = Image.new("RGB", (2 * W + 60, len(rows) * (H + 60) + 20), PAPER)
d = ImageDraw.Draw(sheet)
for i, r in enumerate(rows):
    for j, side in enumerate(("before", "after")):
        p = os.path.join(D, "art_fronts_game_%s_%s.png" % (r, side))
        if not os.path.exists(p):
            continue
        im = Image.open(p).convert("RGB").resize((W, H), Image.LANCZOS)
        x, y = 20 + j * (W + 20), 60 + i * (H + 60)
        sheet.paste(im, (x, y))
        d.text((x, y - 44), "%s - %s" % (r, side), fill=INK, font=font)
out = os.path.join(D, "art_fronts_game_sheet.png")
sheet.save(out)
print("sheet:", out)
