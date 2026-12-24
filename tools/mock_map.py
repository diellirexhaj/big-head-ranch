# Picture of the map screen as specified in docs/full/ART_UI_PLAN.md section 6 (a layout target for the map
# helper, not game code): python tools/mock_map.py -> shots/full/art_mock_map.png (1600x900).
# The land, roads and places are made up for the picture; sizes, colours and states follow the spec.
import math, os, random
from PIL import Image, ImageDraw, ImageFont, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PAPER, PAPER2, CREAM, LINE = (246, 236, 218), (233, 218, 191), (255, 247, 232), (205, 187, 152)
INK, INK2, GOLD, WARN, GOOD = (59, 42, 32), (138, 115, 96), (217, 150, 43), (196, 81, 58), (47, 122, 79)
SS = 2
W, H = 1600 * SS, 900 * SS
def F(name, size):
    try:
        return ImageFont.truetype(os.path.join(ROOT, "assets/fonts", name), int(size * SS))
    except Exception:
        return ImageFont.load_default()
HEAD = lambda s: F("patrickhand/PatrickHand-Regular.ttf", s)
BODY = lambda s: F("nunito/Nunito-Medium-Static.ttf", s)
BOLD = lambda s: F("nunito/Nunito-ExtraBold-Static.ttf", s)
random.seed(3)
img = Image.new("RGBA", (W, H), (236, 232, 222, 255))
d = ImageDraw.Draw(img)
# painted land: snow with soft forest blobs and a lake
for _ in range(90):
    x, y, r = random.randint(0, W), random.randint(0, H), random.randint(40, 140) * SS
    d.ellipse([x - r, y - r, x + r, y + r], fill=(201, 211, 180, 255))
img = img.filter(ImageFilter.GaussianBlur(18 * SS))
d = ImageDraw.Draw(img)
d.ellipse([980 * SS, 560 * SS, 1180 * SS, 690 * SS], fill=(159, 184, 200), outline=(111, 142, 163), width=3)
def S(pts):
    return [(x * SS, y * SS) for x, y in pts]
hwy = S([(0, 420), (300, 400), (620, 440), (900, 430), (1250, 380), (1600, 360)])
main = S([(620, 440), (640, 620), (700, 900)])
main2 = S([(900, 430), (920, 250), (980, 0)])
streets = [S([(560, 300), (720, 300)]), S([(560, 340), (720, 340)]), S([(600, 260), (600, 380)]), S([(680, 260), (680, 380)])]
d.line(hwy, fill=(59, 42, 32, 216), width=5 * SS, joint="curve")
for m in (main, main2):
    d.line(m, fill=(59, 42, 32, 178), width=3 * SS, joint="curve")
for s in streets:
    d.line(s, fill=(59, 42, 32, 140), width=int(1.5 * SS))
# area outline: the ranch, dashed
rx0, ry0, rx1, ry1 = 180 * SS, 470 * SS, 470 * SS, 700 * SS
for i in range(rx0, rx1, 14 * SS):
    d.line([(i, ry0), (min(i + 8 * SS, rx1), ry0)], fill=INK2, width=2 * SS)
    d.line([(i, ry1), (min(i + 8 * SS, rx1), ry1)], fill=INK2, width=2 * SS)
for j in range(ry0, ry1, 14 * SS):
    d.line([(rx0, j), (rx0, min(j + 8 * SS, ry1))], fill=INK2, width=2 * SS)
    d.line([(rx1, j), (rx1, min(j + 8 * SS, ry1))], fill=INK2, width=2 * SS)
def halo_text(xy, t, font, fill, halo=PAPER, anchor="mm", w=4):
    d.text(xy, t, font=font, fill=fill, anchor=anchor, stroke_width=w * SS, stroke_fill=halo)
halo_text((325 * SS, 690 * SS), "Big Head Ranch", HEAD(20), INK2)
halo_text((640 * SS, 225 * SS), "H o l l o w b r o o k", HEAD(28), INK)
halo_text((1080 * SS, 545 * SS), "Frosty Pond", HEAD(20), INK2)
# route: you -> Holly's General (gold over ink), chevrons
route = S([(330, 600), (330, 520), (470, 470), (620, 440), (630, 360), (640, 340)])
d.line(route, fill=INK, width=7 * SS, joint="curve")
d.line(route, fill=GOLD, width=4 * SS, joint="curve")
for k in range(4):
    x, y = 640 * SS + k * 0, 340 * SS - k * 10 * SS
    d.ellipse([x - 2.5 * SS, y - 2.5 * SS, x + 2.5 * SS, y + 2.5 * SS], fill=GOLD, outline=INK)
def disc(x, y, r, fill, ring=INK, rw=2, txt=None, tf=None, tcol=INK, gold_ring=False):
    x, y, r = x * SS, y * SS, r * SS
    d.ellipse([x - r + 2 * SS, y - r + 4 * SS, x + r + 2 * SS, y + r + 4 * SS], fill=(59, 42, 32, 64))
    if gold_ring:
        R = r + 5 * SS
        d.ellipse([x - R, y - R, x + R, y + R], outline=GOLD, width=3 * SS)
    d.ellipse([x - r, y - r, x + r, y + r], fill=fill, outline=ring, width=rw * SS)
    if txt:
        d.text((x, y), txt, font=tf or BOLD(14), fill=tcol, anchor="mm")
# place pins (glyph letters stand in for UiGlyph shapes)
pins = [(640, 320, "S", True), (700, 290, "F"), (580, 280, "$"), (720, 360, "G"), (300, 560, "R"), (380, 600, "R"),
        (1080, 610, "W"), (900, 470, "F")]
for p in pins:
    disc(p[0], p[1], 16 if len(p) > 3 else 14, CREAM, txt=p[2], gold_ring=len(p) > 3)
disc(560, 320, 16, INK, txt="4", tcol=PAPER)                       # cluster
disc(1090, 250, 16, GOLD, txt="*", tf=BOLD(20))                     # story target
# your pin (teardrop, your colour) and friends
def drop(x, y, col):
    x, y = x * SS, y * SS
    r = 11 * SS
    d.polygon([(x, y), (x - r * 0.85, y - 18 * SS), (x + r * 0.85, y - 18 * SS)], fill=col, outline=INK)
    d.ellipse([x - r, y - 30 * SS, x + r, y - 8 * SS], fill=col, outline=INK, width=2 * SS)
    d.ellipse([x - 4 * SS, y - 23 * SS, x + 4 * SS, y - 15 * SS], fill=PAPER)
drop(1350, 520, (64, 132, 196))
for fx, fy, col, nm in [(800, 500, (196, 72, 72), "Mabel"), (520, 610, (120, 160, 70), "Jo")]:
    disc(fx, fy, 7, col, ring=PAPER, rw=2)
    halo_text((fx * SS, (fy + 18) * SS), nm, BOLD(14), INK, w=3)
# you: arrow
ax, ay = 330 * SS, 600 * SS
d.polygon([(ax, ay - 12 * SS), (ax - 8 * SS, ay + 8 * SS), (ax, ay + 3 * SS), (ax + 8 * SS, ay + 8 * SS)], fill=(64, 132, 196), outline=PAPER, width=2 * SS)
# hover tag on the selected pin
tx, ty = 640 * SS, 290 * SS
t = "Holly's General & Seed"
tw = d.textlength(t, font=BODY(14))
d.rounded_rectangle([tx - tw / 2 - 8 * SS, ty - 22 * SS, tx + tw / 2 + 8 * SS, ty - 2 * SS], 6 * SS, fill=PAPER, outline=LINE, width=SS)
d.text((tx, ty - 12 * SS), t, font=BODY(14), fill=INK, anchor="mm")
# vignette
vig = Image.new("L", (W, H), 0)
vd = ImageDraw.Draw(vig)
vd.rectangle([120 * SS, 120 * SS, W - 120 * SS, H - 120 * SS], fill=255)
vig = vig.filter(ImageFilter.GaussianBlur(60 * SS))
dark = Image.new("RGBA", (W, H), (59, 42, 32, 46))
img = Image.composite(img, Image.alpha_composite(img, dark), vig)
d = ImageDraw.Draw(img)
# top bar: title, chips, search
halo_text((24 * SS, 38 * SS), "Map", HEAD(32), INK, anchor="lm", w=3)
halo_text((92 * SS, 42 * SS), "Hollowbrook Valley", BODY(16), INK2, anchor="lm", w=3)
x = 270 * SS
chips = [("All", "", False), ("Ranch", "6", False), ("Shops", "12", True), ("Food", "5", True), ("Work", "9", False), ("Fun", "4", False),
         ("Wild", "3", False), ("Story", "1", True), ("More", "", False)]
for name, cnt, on in chips:
    tw = d.textlength(name, font=BODY(16)) + (d.textlength(cnt, font=BODY(14)) + 6 * SS if cnt else 0)
    w = tw + 28 * SS + 28 * SS
    fill = INK if on else PAPER2
    d.rounded_rectangle([x, 20 * SS, x + w, 56 * SS], 18 * SS, fill=fill, outline=INK if on else LINE, width=int(1.5 * SS))
    gc = PAPER if on else INK2
    d.ellipse([x + 14 * SS, 30 * SS, x + 30 * SS, 46 * SS], outline=gc, width=2 * SS)
    d.text((x + 38 * SS, 38 * SS), name, font=BODY(16), fill=PAPER if on else INK2, anchor="lm")
    if cnt:
        d.text((x + 38 * SS + d.textlength(name, font=BODY(16)) + 6 * SS, 39 * SS), cnt, font=BODY(14), fill=(PAPER if on else INK2), anchor="lm")
    x += w + 8 * SS
sx0 = W - 24 * SS - 280 * SS
d.rounded_rectangle([sx0, 20 * SS, W - 24 * SS, 56 * SS], 18 * SS, fill=CREAM, outline=LINE, width=int(1.5 * SS))
d.ellipse([sx0 + 14 * SS, 30 * SS, sx0 + 28 * SS, 44 * SS], outline=INK, width=2 * SS)
d.line([(sx0 + 26 * SS, 42 * SS), (sx0 + 32 * SS, 48 * SS)], fill=INK, width=2 * SS)
d.text((sx0 + 40 * SS, 38 * SS), "Search places", font=BODY(16), fill=INK2, anchor="lm")
d.rounded_rectangle([W - 24 * SS - 40 * SS, 27 * SS, W - 24 * SS - 14 * SS, 49 * SS], 6 * SS, fill=CREAM, outline=INK, width=2 * SS)
d.text((W - 24 * SS - 27 * SS, 38 * SS), "/", font=BOLD(14), fill=INK, anchor="mm")
# card
cx0, cy0, cw = W - 24 * SS - 360 * SS, 76 * SS, 360 * SS
ch = 330 * SS
d.rounded_rectangle([cx0 + 0, cy0 + 6 * SS, cx0 + cw, cy0 + ch + 6 * SS], 10 * SS, fill=(59, 42, 32, 60))
d.rounded_rectangle([cx0, cy0, cx0 + cw, cy0 + ch], 10 * SS, fill=PAPER, outline=INK, width=2 * SS)
px, py = cx0 + 20 * SS, cy0 + 20 * SS
d.ellipse([px, py, px + 48 * SS, py + 48 * SS], fill=CREAM, outline=INK, width=2 * SS)
d.text((px + 24 * SS, py + 24 * SS), "S", font=BOLD(20), fill=INK, anchor="mm")
d.text((px + 62 * SS, py + 18 * SS), "Holly's General & Seed", font=HEAD(26), fill=INK, anchor="lm")
d.text((px + 62 * SS, py + 42 * SS), "Shop - Hollowbrook", font=BODY(14), fill=INK2, anchor="lm")
d.text((px, py + 78 * SS), "Seeds, feed, food and Christmas things.", font=BODY(16), fill=INK, anchor="lm")
d.text((px, py + 100 * SS), "We buy wheat, wool and odd finds.", font=BODY(16), fill=INK, anchor="lm")
for i, (a, b, c) in enumerate([("Open", "7:00 - 19:00", GOOD), ("Distance", "1.4 km - 3 min by car", INK)]):
    yy = py + 134 * SS + i * 28 * SS
    d.text((px, yy), a, font=BODY(16), fill=INK2, anchor="lm")
    d.text((cx0 + cw - 20 * SS, yy), b, font=BOLD(16), fill=c, anchor="rm")
by = py + 196 * SS
d.rounded_rectangle([px, by, cx0 + cw - 20 * SS, by + 44 * SS], 8 * SS, fill=GOLD, outline=INK, width=2 * SS)
d.text(((px + cx0 + cw - 20 * SS) / 2, by + 22 * SS), "Stop route", font=BOLD(19), fill=INK, anchor="mm")
by2 = by + 54 * SS
d.rounded_rectangle([px, by2, px + 150 * SS, by2 + 44 * SS], 8 * SS, fill=PAPER2, outline=(59, 42, 32, 140), width=2 * SS)
d.text((px + 75 * SS, by2 + 22 * SS), "Track", font=BODY(19), fill=INK, anchor="mm")
d.text((px + 200 * SS, by2 + 22 * SS), "Close", font=BODY(16), fill=INK2, anchor="mm")
# bottom: compass + scale, key hints
d.ellipse([24 * SS, H - 62 * SS, 52 * SS, H - 34 * SS], fill=CREAM, outline=INK, width=2 * SS)
d.text((38 * SS, H - 48 * SS), "N", font=HEAD(18), fill=INK, anchor="mm")
d.line([(68 * SS, H - 44 * SS), (208 * SS, H - 44 * SS)], fill=INK, width=2 * SS)
for xx in (68, 208):
    d.line([(xx * SS, H - 50 * SS), (xx * SS, H - 38 * SS)], fill=INK, width=2 * SS)
halo_text((138 * SS, H - 58 * SS), "500 m", BOLD(14), INK, w=3)
hx = W - 24 * SS
for key, word in reversed([("Drag", "move"), ("Wheel", "zoom"), ("RMB", "pin"), ("Home", "you"), ("Esc", "close")]):
    ww = d.textlength(word, font=BODY(14))
    hx -= ww
    halo_text((hx, H - 34 * SS), word, BODY(14), INK, anchor="lm", w=3)
    kw = d.textlength(key, font=BOLD(14)) + 14 * SS
    hx -= kw + 6 * SS
    d.rounded_rectangle([hx, H - 46 * SS, hx + kw, H - 22 * SS], 6 * SS, fill=CREAM, outline=INK, width=2 * SS)
    d.text((hx + kw / 2, H - 34 * SS), key, font=BOLD(14), fill=INK, anchor="mm")
    hx -= 16 * SS
out = os.path.join(ROOT, "shots/full/art_mock_map.png")
img.convert("RGB").resize((1600, 900), Image.LANCZOS).save(out)
print("map mock:", out)
