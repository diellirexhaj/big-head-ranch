# Icon pipeline, step 2 of 2: turns the raw model pictures (shots/full/icon_raw/, from
# art_src/scripts/icons/render_icons.py) into the game's item icons - ONE style for all:
# the item's own model, a soft dark-ink outline like a brush pen, a faint wash of ground under it,
# see-through so it sits on the cream paper of any panel. Writes assets/ui/icons/items/<id>.png
# (128 px; the UI scales it down) and the proof sheet shots/full/art_icons_new.png.
#   python tools/art_icons.py        (or tools/make_icons.sh for both steps)
import io, json, os, sys
from PIL import Image, ImageFilter, ImageDraw, ImageFont, ImageChops

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
RAW = os.path.join(ROOT, "shots", "full", "icon_raw")
OUT = os.path.join(ROOT, "assets", "ui", "icons", "items")
SHEET = os.path.join(ROOT, "shots", "full", "art_icons_new.png")
INK = (52, 36, 27)            # the journal's brown ink, a shade deeper (game_ui.gd INK #3b2a20)
PAPER = (246, 236, 218)       # card paper #f6ecda
CHIP = (255, 247, 232)        # the slot an icon sits in: cream #fff7e8
GOLD = (217, 150, 43)
BIG = 512
PX = 128


def font(size, name="patrickhand"):
    d = os.path.join(ROOT, "assets", "fonts", name)
    if os.path.isdir(d):
        for f in sorted(os.listdir(d)):
            if f.lower().endswith(".ttf"):
                return ImageFont.truetype(os.path.join(d, f), size)
    return ImageFont.truetype("C:/Windows/Fonts/arial.ttf", size)


def ink_icon(raw, tint=None):
    im = raw.convert("RGBA").resize((BIG, BIG), Image.LANCZOS)
    a = im.split()[3]
    # the model a touch warmer and flatter, like gouache on paper
    rgb = Image.merge("RGB", im.split()[:3])
    if tint:      # "tint": [r, g, b] in the table multiplies the model's colours
        r, g, b2 = rgb.split()
        rgb = Image.merge("RGB", (r.point(lambda v: int(v * tint[0])), g.point(lambda v: int(v * tint[1])), b2.point(lambda v: int(v * tint[2]))))
    rgb = Image.blend(rgb, Image.new("RGB", rgb.size, PAPER), 0.06)
    # brush-pen outline: the shape grown by 11 px, softened, in ink
    grown = a.filter(ImageFilter.MaxFilter(23)).filter(ImageFilter.GaussianBlur(1.6))
    grown = grown.point(lambda v: min(255, int(v * 1.25)))
    canvas = Image.new("RGBA", (BIG, BIG), (0, 0, 0, 0))
    # a faint wash of ground under the thing
    wash = Image.new("L", (BIG, BIG), 0)
    box = a.getbbox() or (0, 0, BIG, BIG)
    wd = ImageDraw.Draw(wash)
    wd.ellipse((box[0] - 6, box[3] - 46, box[2] + 6, box[3] + 22), fill=70)
    wash = wash.filter(ImageFilter.GaussianBlur(12))
    canvas.paste(Image.new("RGBA", (BIG, BIG), INK + (255,)), (0, 0), wash)
    canvas.paste(Image.new("RGBA", (BIG, BIG), INK + (255,)), (0, 0), grown)
    canvas.paste(rgb, (0, 0), a)
    return canvas.resize((PX, PX), Image.LANCZOS)


def chip(draw, x, y, s, r=10):
    draw.rounded_rectangle((x, y, x + s, y + s), radius=r, fill=CHIP, outline=(205, 187, 152), width=1)


def save_if_changed(im, path):
    """Write only when the pixels changed, so Godot does not re-import every icon each run."""
    import io as _io
    buf = _io.BytesIO()
    im.save(buf, "PNG")
    data = buf.getvalue()
    if os.path.exists(path):
        try:
            if Image.open(path).convert("RGBA").tobytes() == im.convert("RGBA").tobytes():
                return False
        except Exception:
            pass
    with open(path, "wb") as fh:
        fh.write(data)
    return True


def main():
    with io.open(os.path.join(ROOT, "art_src", "scripts", "icons", "icons.json"), encoding="utf-8") as f:
        rows = json.load(f)["icons"]
    os.makedirs(OUT, exist_ok=True)
    done = []
    for key in rows:
        p = os.path.join(RAW, key + ".png")
        if not os.path.exists(p):
            print("[icons] no raw picture for", key)
            continue
        ic = ink_icon(Image.open(p), rows[key].get("tint"))
        done.append((key, ic))
    by = dict(done)
    out = []
    for key, ic in done:
        badge = rows[key].get("badge", "")
        if badge in by:
            # the crop / the goods small in the corner, on a paper disc with an ink ring
            ic = ic.copy()
            b = by[badge].resize((62, 62), Image.LANCZOS)
            disc = Image.new("RGBA", (PX * 4, PX * 4), (0, 0, 0, 0))
            dd = ImageDraw.Draw(disc)
            dd.ellipse((252, 252, 508, 508), fill=PAPER + (255,), outline=INK + (255,), width=10)
            ic.alpha_composite(disc.resize((PX, PX), Image.LANCZOS))
            ic.alpha_composite(b, (64, 64))
        save_if_changed(ic, os.path.join(OUT, key + ".png"))
        save_if_changed(ic.resize((48, 48), Image.LANCZOS), os.path.join(OUT, key + "_48.png"))
        out.append((key, ic))
    done = out
    print("[icons] wrote %d icons into %s" % (len(done), OUT))
    # proof sheet: every icon at 128 on a paper slot, then the same at the sizes the UI uses
    cols = 12
    rows_n = (len(done) + cols - 1) // cols
    cell = 168
    W = cols * cell + 40
    H = 70 + rows_n * (cell + 30) + 250
    sh = Image.new("RGB", (W, H), PAPER)
    d = ImageDraw.Draw(sh)
    d.text((20, 12), "New item icons - each item's own model, inked (made by tools/make_icons.sh)", fill=INK, font=font(34))
    for i, (key, ic) in enumerate(done):
        x = 20 + (i % cols) * cell
        y = 70 + (i // cols) * (cell + 30)
        chip(d, x + 8, y, 150, 14)
        sh.paste(ic, (x + 19, y + 11), ic)
        d.text((x + 12, y + 152), key, fill=INK, font=font(20))
    y0 = 70 + rows_n * (cell + 30) + 10
    d.text((20, y0), "At the sizes the screens use: 64 (shop rows, wheel), 48 (backpack grid), 32 (play-screen strip)", fill=INK, font=font(26))
    x = 20
    for s in (64, 48, 32):
        for key, ic in done[:24]:
            chip(d, x, y0 + 46 + (64 - s) // 2, s + 8, 8)
            small = ic.resize((s, s), Image.LANCZOS)
            sh.paste(small, (x + 4, y0 + 50 + (64 - s) // 2), small)
            x += s + 16
        x = 20
        y0 += 62
    sh.save(SHEET)
    print("[icons] sheet", SHEET, sh.size)


main()
