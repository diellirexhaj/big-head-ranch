#!/usr/bin/env bash
# Composing help for Trailer 2 (not needed to make the film): one still per camera in logs/trailer2_scout.json
# -> shots/trailer/scout/<name>.png and a contact sheet shots/trailer/scout_sheet.png
set -e
cd "$(dirname "$0")/.."
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
"$G" --path . --resolution 1280x720 --log-file "$PWD/logs/scout.log" -- --host --port "${PORT:-24614}" --new --nosave --high --shot trailer2scout < /dev/null > logs/scout.out 2>&1 || true
grep -E "SCRIPT ERROR|ERROR" logs/scout.log | head -5 || true
python - <<'PY'
import json, os
from PIL import Image, ImageDraw, ImageFont
root = os.getcwd()
lst = json.load(open(os.path.join(root, "logs", "trailer2_scout.json"), encoding="utf-8"))
ims = []
for e in lst:
    p = os.path.join(root, "shots", "trailer", "scout", e["n"] + ".png")
    if os.path.exists(p):
        im = Image.open(p).convert("RGB")
        im.thumbnail((480, 270))
        ims.append((e["n"], im))
cols = 4
rows = (len(ims) + cols - 1) // cols
sheet = Image.new("RGB", (cols * 486 + 6, rows * 296 + 6), (24, 24, 28))
d = ImageDraw.Draw(sheet)
font = ImageFont.truetype("C:/Windows/Fonts/consolab.ttf", 18)
for i, (n, im) in enumerate(ims):
    x, y = 6 + (i % cols) * 486, 6 + (i // cols) * 296
    sheet.paste(im, (x, y + 22))
    d.text((x + 2, y + 2), n, fill=(255, 230, 150), font=font)
sheet.save(os.path.join(root, "shots", "trailer", "scout_sheet.png"))
print("sheet", len(ims))
PY
