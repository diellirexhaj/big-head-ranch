# Lays the picture frames of the butchering pieces (shots/full/hunt_frames/, from
# art_src/scripts/hunt/game_props.py -- --pics) out as proof sheets shots/full/art_hunt_*.png:
#   python tools/art_hunt_sheets.py
import os
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
FR = os.path.join(ROOT, "shots", "full", "hunt_frames")
OUT = os.path.join(ROOT, "shots", "full")
INK = (43, 58, 140)
VIEWS = ["q_front", "side", "q_back", "top"]


def font(size):
    for p in (os.path.join(ROOT, "assets", "fonts", "patrickhand", "PatrickHand-Regular.ttf"), "C:/Windows/Fonts/arial.ttf"):
        if os.path.exists(p):
            return ImageFont.truetype(p, size)
    return ImageFont.load_default()


def sheet(name, rows, title, labels=None, scale=1.0):
    rows = [[f for f in row if os.path.exists(os.path.join(FR, f + ".png"))] for row in rows]
    rows = [r for r in rows if r]
    if not rows:
        return
    imgs = [[Image.open(os.path.join(FR, f + ".png")).convert("RGB") for f in row] for row in rows]
    if scale != 1.0:
        imgs = [[im.resize((int(im.width * scale), int(im.height * scale)), Image.LANCZOS) for im in row] for row in imgs]
    w = max(sum(im.width for im in row) for row in imgs)
    h = sum(max(im.height for im in row) for row in imgs) + 46
    out = Image.new("RGB", (w, h), (233, 226, 208))
    d = ImageDraw.Draw(out)
    d.text((14, 6), title, fill=INK, font=font(30))
    y = 46
    i = 0
    for row in imgs:
        x = 0
        for im in row:
            out.paste(im, (x, y))
            if labels and i < len(labels) and labels[i]:
                d.text((x + 10, y + 6), labels[i], fill=INK, font=font(22))
            i += 1
            x += im.width
        y += max(im.height for im in row)
    p = os.path.join(OUT, name)
    out.save(p)
    print("wrote", p, out.size)


def rows_of(names):
    return [["%s_%s" % (n, v) for v in VIEWS] for n in names]


def labels_of(names, words):
    out = []
    for n, w in zip(names, words):
        out += [w, "", "", "from above"]
    return out


W3 = ["wrap_small", "wrap_medium", "wrap_large"]
sheet("art_hunt_wraps.png", rows_of(W3), "Cloth-wrapped carcass in three sizes (art_src/scripts/hunt/game_props.py) - cloth, rope, a paper tag; nothing red",
      labels_of(W3, ["small 1.05 m (wolf, dog, sheep, goat)", "medium 1.5 m (deer, boar, pig)", "large 2.2 m (cow, steer)"]), 0.72)
sheet("art_hunt_quarter.png", rows_of(["quarter"]), "Quarter bundle: cloth, string net, a loop to carry it (0.6 m)", None, 0.9)
R3 = ["hide_roll", "pelt_roll", "pelt_dog_roll", "pelt_hare_roll"]
sheet("art_hunt_rolls.png", rows_of(R3), "Rolled hide, rolled wolf pelt, rolled wild-dog pelt", labels_of(R3, ["hide", "wolf pelt", "wild-dog pelt", "hare pelt"]), 0.72)
sheet("art_hunt_antlers.png", rows_of(["antlers"]), "The buck's antlers as an item", None, 0.9)
sheet("art_hunt_family.png", [["family_q"], ["family_side"]], "The butchering pieces beside a person and the doe, real sizes", None, 1.0)
