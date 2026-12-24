# Lays a prop's picture frames (shots/full/<name>_frames/, from art_src/scripts/props/*.py) out as proof sheets.
#   python tools/art_prop_sheets.py cabin_broken well ...      -> shots/full/art_<name>_turnaround.png
#   python tools/art_prop_sheets.py --lineup barn_stages        -> shots/full/art_barn_stages.png (same camera, side by side)
#   python tools/art_prop_sheets.py --icons id id ...           -> shots/full/art_icons_<first>.png (128 / 64 / 32 px)
# Only lays out rendered pictures; nothing is generated.
import os, sys
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
SH = os.path.join(ROOT, "shots", "full")
PAPER = (250, 245, 233)
INK = (43, 36, 30)
ORDER = ["front34", "front", "side", "back34", "top", "vs"]


def font(px):
    for f in ("C:/Windows/Fonts/segoeui.ttf", "C:/Windows/Fonts/arial.ttf"):
        if os.path.exists(f):
            return ImageFont.truetype(f, px)
    return ImageFont.load_default()


def lay(files, labels, out, title, cols=3, tw=None):
    ims = [Image.open(f).convert("RGB") for f in files]
    if not ims:
        print("nothing for", out)
        return
    w = tw or ims[0].width
    ims = [im.resize((w, int(im.height * w / im.width))) for im in ims]
    h = max(im.height for im in ims)
    pad, lab, head = 6, 22, 34
    rows = (len(ims) + cols - 1) // cols
    W = cols * (w + pad) + pad
    H = head + rows * (h + lab + pad) + pad
    sheet = Image.new("RGB", (W, H), PAPER)
    dr = ImageDraw.Draw(sheet)
    dr.text((pad + 2, 4), title, fill=INK, font=font(22))
    f = font(15)
    for i, (im, t) in enumerate(zip(ims, labels)):
        x = pad + (i % cols) * (w + pad)
        y = head + pad + (i // cols) * (h + lab + pad)
        sheet.paste(im, (x, y))
        dr.text((x + 3, y + h + 2), t, fill=INK, font=f)
    sheet.save(out)
    print("sheet", os.path.relpath(out, ROOT), sheet.size)


def turnaround(name):
    fr = os.path.join(SH, name + "_frames")
    have = sorted(p[:-4] for p in os.listdir(fr) if p.endswith(".png"))
    keys = [k for k in ORDER if k in have] + [k for k in have if k not in ORDER]
    labels = [("next to a 1.80 m person" if k == "vs" else k) for k in keys]
    lay([os.path.join(fr, k + ".png") for k in keys], labels, os.path.join(SH, "art_%s_turnaround.png" % name),
        name, cols=3, tw=480)


def lineup(tag, cols=None):
    fr = os.path.join(SH, tag + "_frames")
    fs = sorted(p for p in os.listdir(fr) if p.endswith(".png"))
    order = os.path.join(fr, "order.txt")
    if os.path.exists(order):
        want = [l.strip() for l in open(order, encoding="utf-8") if l.strip()]
        fs = [f for w in want for f in fs if f.split("__", 1)[-1][:-4] == w and f in fs] + \
             [f for f in fs if f.split("__", 1)[-1][:-4] not in want]
    labels = [f[:-4].replace("__", "  ") for f in fs]
    lay([os.path.join(fr, f) for f in fs], labels, os.path.join(SH, "art_%s.png" % tag), tag,
        cols=cols or min(4, len(fs)), tw=440)


def icons(ids):
    d = os.path.join(ROOT, "assets", "ui", "icons", "items")
    cell = 150
    W = len(ids) * cell + 10
    sheet = Image.new("RGB", (W, 250), (255, 247, 232))
    dr = ImageDraw.Draw(sheet)
    f = font(13)
    for i, k in enumerate(ids):
        p = os.path.join(d, k + ".png")
        if not os.path.exists(p):
            dr.text((10 + i * cell, 10), k + " MISSING", fill=INK, font=f)
            continue
        im = Image.open(p).convert("RGBA")
        x = 10 + i * cell
        sheet.paste(im, (x, 8), im)
        for (px, ox, oy) in ((64, x, 145), (32, x + 76, 160)):
            s = im.resize((px, px), Image.LANCZOS)
            sheet.paste(s, (ox, oy), s)
        dr.text((x, 225), k, fill=INK, font=f)
    out = os.path.join(SH, "art_icons_%s.png" % ids[0])
    sheet.save(out)
    print("sheet", os.path.relpath(out, ROOT), sheet.size)


if __name__ == "__main__":
    a = sys.argv[1:]
    if a and a[0] == "--lineup":
        for t in a[1:]:
            lineup(t)
    elif a and a[0] == "--icons":
        icons(a[1:])
    else:
        for n in a:
            turnaround(n)
