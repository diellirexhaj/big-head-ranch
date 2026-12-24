# Picture of the radial wheel as specified in docs/full/ART_UI_PLAN.md section 7 (a build target for the wheel
# helper, not game code): python tools/mock_wheel.py -> shots/full/art_mock_wheel.png (1600x900).
# Background: a game picture if one exists, else plain. Icons: the real item pictures.
import math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import glyph_sheet
from PIL import Image, ImageDraw, ImageFont, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
IC = os.path.join(ROOT, "assets/ui/icons/items")
PAPER, PAPER2, CREAM, LINE = (246, 236, 218), (233, 218, 191), (255, 247, 232), (205, 187, 152)
INK, INK2, GOLD = (59, 42, 32), (138, 115, 96), (217, 150, 43)
SS = 2
W, H = 1600 * SS, 900 * SS
bgp = os.path.join(ROOT, "shots/full/art_goat_game_0_with_cow_and_player.png")
bg = Image.open(bgp).convert("RGB").resize((W, H)) if os.path.exists(bgp) else Image.new("RGB", (W, H), (120, 140, 160))
img = Image.blend(bg, Image.new("RGB", (W, H), INK), 0.20).convert("RGBA")
d = ImageDraw.Draw(img)
def F(name, size):
    try:
        return ImageFont.truetype(os.path.join(ROOT, "assets/fonts", name), size * SS)
    except Exception:
        return ImageFont.load_default()
head, body, bold = F("patrickhand/PatrickHand-Regular.ttf", 24), F("nunito/Nunito-Medium-Static.ttf", 14), F("nunito/Nunito-ExtraBold-Static.ttf", 14)
cx, cy = W // 2, H // 2
R0, R1 = 100 * SS, 228 * SS
slices = [("Hands", "#hands", ""), ("Tools", "tool_axe", ""), ("Weapons", "#weapons", ""), ("Food & drink", "cocoa", "x 3"),
          ("Last used", "carrot", "x 6"), ("Seeds", "seed_carrot", "x 20"), ("Carry & place", "crate", "x 2"), ("Actions", "#actions", "")]
picked = 3
def sector(a0, a1, r0, r1, fill, outline=None, width=0):
    pts = []
    n = 40
    for i in range(n + 1):
        a = math.radians(a0 + (a1 - a0) * i / n)
        pts.append((cx + r1 * math.cos(a), cy + r1 * math.sin(a)))
    for i in range(n, -1, -1):
        a = math.radians(a0 + (a1 - a0) * i / n)
        pts.append((cx + r0 * math.cos(a), cy + r0 * math.sin(a)))
    d.polygon(pts, fill=fill)
for i, (name, icon, cnt) in enumerate(slices):
    mid = -90 + i * 45
    a0, a1 = mid - 21.5, mid + 21.5
    col = tuple(int(PAPER[k] * 0.78 + GOLD[k] * 0.22) for k in range(3)) if i == picked else PAPER
    sector(a0, a1, R0, R1, col + (245,))
    for r in (R0, R1):
        d.arc([cx - r, cy - r, cx + r, cy + r], a0, a1, fill=INK, width=2 * SS)
    if i == picked:
        d.arc([cx - (R1 + 4 * SS), cy - (R1 + 4 * SS), cx + R1 + 4 * SS, cy + R1 + 4 * SS], a0, a1, fill=GOLD, width=5 * SS)
    rr = 164 * SS
    px, py = cx + rr * math.cos(math.radians(mid)), cy + rr * math.sin(math.radians(mid))
    sz = (72 if i == picked else 64) * SS
    if icon and icon.startswith("#"):
        g = glyph_sheet.glyph(icon[1:], 32 * SS, INK2)
        img.alpha_composite(g, (int(px - 16 * SS), int(py - 16 * SS)))
    elif icon and os.path.exists(os.path.join(IC, icon + ".png")):
        ic = Image.open(os.path.join(IC, icon + ".png")).convert("RGBA").resize((sz, sz), Image.LANCZOS)
        img.alpha_composite(ic, (int(px - sz / 2), int(py - sz / 2)))
    else:
        d.text((px, py), name[0], fill=INK2, font=head, anchor="mm")
    if cnt:
        tw = d.textlength(cnt, font=bold)
        bx, by = px + sz * 0.22, py + sz * 0.28
        d.rounded_rectangle([bx, by, bx + tw + 12 * SS, by + 20 * SS], 8 * SS, fill=CREAM, outline=LINE, width=SS)
        d.text((bx + 6 * SS, by + 10 * SS), cnt, fill=INK, font=bold, anchor="lm")
    if i == picked:
        lr = 240 * SS
        d.text((cx + lr * math.cos(math.radians(mid)), cy + lr * math.sin(math.radians(mid))), name, fill=INK, font=bold, anchor="lm")
rc = 90 * SS
d.ellipse([cx - rc, cy - rc, cx + rc, cy + rc], fill=CREAM, outline=INK, width=2 * SS)
d.text((cx, cy - 24 * SS), "Hot cocoa", fill=INK, font=head, anchor="mm")
d.text((cx, cy + 4 * SS), "x 3", fill=INK2, font=body, anchor="mm")
kw = d.textlength("LMB", font=bold) + 14 * SS
kx = cx - (kw + 6 * SS + d.textlength("drink", font=body)) / 2
d.rounded_rectangle([kx, cy + 22 * SS, kx + kw, cy + 44 * SS], 6 * SS, fill=CREAM, outline=INK, width=2 * SS)
d.text((kx + kw / 2, cy + 33 * SS), "LMB", fill=INK, font=bold, anchor="mm")
d.text((kx + kw + 6 * SS, cy + 33 * SS), "drink", fill=INK, font=body, anchor="lm")
# hand slot at the bottom middle
s = 64 * SS
sx, sy = cx - s // 2, H - 24 * SS - s
d.rounded_rectangle([sx, sy, sx + s, sy + s], 8 * SS, fill=CREAM, outline=LINE, width=SS)
ic = Image.open(os.path.join(IC, "cocoa.png")).convert("RGBA").resize((s - 8 * SS, s - 8 * SS), Image.LANCZOS)
img.alpha_composite(ic, (sx + 4 * SS, sy + 4 * SS))
d.text((cx, sy - 12 * SS), "Hot cocoa", fill=INK, font=bold, anchor="mm", stroke_width=3 * SS, stroke_fill=PAPER)
d.rounded_rectangle([sx - 40 * SS, sy + 20 * SS, sx - 12 * SS, sy + 44 * SS], 6 * SS, fill=CREAM, outline=INK, width=2 * SS)
d.text((sx - 26 * SS, sy + 32 * SS), "Q", fill=INK, font=bold, anchor="mm")
out = os.path.join(ROOT, "shots/full/art_mock_wheel.png")
img.convert("RGB").resize((1600, 900), Image.LANCZOS).save(out)
print("wheel mock:", out)
