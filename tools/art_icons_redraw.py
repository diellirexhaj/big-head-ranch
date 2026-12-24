# Art seat: today's item icons REDRAWN from the drawing code in scripts/ui_icons.gd with Pillow, for the audit
# when the game cannot be started. Same shapes, numbers and colours as ItemIcon._draw; it is not a screenshot.
#   python tools/art_icons_redraw.py   -> shots/full/art_icons_code_redraw.png
import math
import os

from PIL import Image, ImageDraw, ImageFont

INK = (0x3b, 0x2a, 0x20)
GOLD = (0xd9, 0x96, 0x2b)
PAPER = (0xff, 0xf7, 0xe8)
CARD = (0xf6, 0xec, 0xda)
SS = 4  # draw big, scale down: stands in for the game's smooth lines

USED = {
    "toy": "all 23 weapons and toys (every gun, bat, pan)",
    "tool": "all 11 build kits",
    "fish": "all 8 fish",
    "seed": "all 5 seeds",
    "food": "food and produce",
    "drink": "drinks, milk",
    "ranch": "feed, wool, eggs ...",
    "other": "wood, stone, ammo, the rest",
    "hands": "empty hands (backpack strip)",
}


def font(px):
    for f in ("C:/Windows/Fonts/segoeui.ttf", "C:/Windows/Fonts/arial.ttf"):
        if os.path.exists(f):
            return ImageFont.truetype(f, px)
    return ImageFont.load_default()


def icon(kind, px):
    S = px * SS
    im = Image.new("RGB", (S, S), CARD)
    d = ImageDraw.Draw(im)
    c = S / 2.0
    w = max(2.0, px * 0.075) * SS

    def P(x, y):
        return (c + x * S, c + y * S)

    def line(a, b, col, width):
        d.line([P(*a), P(*b)], fill=col, width=max(1, int(round(width))))

    def poly(pts, fill, width=w):
        q = [P(*p) for p in pts]
        if fill is not None:
            d.polygon(q, fill=fill)
        d.line(q + [q[0]], fill=INK, width=max(1, int(round(width))), joint="curve")

    def circle(x, y, r, fill=None, outline=None, width=w):
        x0, y0 = P(x, y)
        d.ellipse([x0 - r * S, y0 - r * S, x0 + r * S, y0 + r * S], fill=fill, outline=outline, width=max(1, int(round(width))))

    if kind == "tool":
        line((-0.34, 0.36), (0.1, -0.08), GOLD, w * 1.5)
        line((-0.1, -0.34), (0.34, 0.06), INK, w * 2.8)
    elif kind == "toy":
        circle(0.1, 0.02, 0.27, PAPER, INK)
        for i in range(3):
            y = -0.18 + i * 0.2
            line((-0.46, y), (-0.3 + abs(i - 1.0) * 0.06, y), GOLD if i == 1 else INK, w)
    elif kind == "food":
        poly([(-0.3, -0.06), (-0.04, -0.3), (0.38, 0.4)], GOLD)
        for tip in [(-0.44, -0.2), (-0.36, -0.42), (-0.14, -0.46)]:
            line((-0.19, -0.2), tip, INK, w)
    elif kind == "drink":
        poly([(-0.3, -0.08), (0.14, -0.08), (0.14, 0.36), (-0.3, 0.36)], PAPER)
        x0, y0 = P(0.14, 0.14)
        r = 0.15 * S
        d.arc([x0 - r, y0 - r, x0 + r, y0 + r], -90, 90, fill=INK, width=int(round(w)))
        for x in (-0.18, 0.02):
            d.line([P(x, -0.2), P(x + 0.07, -0.29), P(x, -0.38), P(x + 0.07, -0.46)], fill=GOLD, width=max(1, int(round(w * 0.8))), joint="curve")
    elif kind == "seed":
        line((-0.32, 0.38), (0.32, 0.38), INK, w)
        line((0.0, 0.38), (0.0, -0.06), INK, w)
        for side in (-1.0, 1.0):
            leaf = []
            ang = -side * 0.6
            for i in range(13):
                a = i / 12.0 * math.tau
                ex, ey = math.cos(a) * 0.19, math.sin(a) * 0.1
                rx = ex * math.cos(ang) - ey * math.sin(ang)
                ry = ex * math.sin(ang) + ey * math.cos(ang)
                leaf.append((side * 0.2 + rx, -0.2 + ry))
            poly(leaf, GOLD if side > 0 else PAPER, w * 0.8)
    elif kind == "ranch":
        poly([(-0.34, -0.3), (0.34, -0.3), (0.34, 0.34), (-0.34, 0.34)], PAPER)
        line((-0.34, -0.1), (0.34, -0.1), INK, w * 0.8)
        line((-0.34, 0.14), (0.34, 0.14), INK, w * 0.8)
        line((-0.16, -0.3), (-0.16, 0.34), GOLD, w * 0.8)
        line((0.16, -0.3), (0.16, 0.34), GOLD, w * 0.8)
    elif kind == "fish":
        body = [(-0.08 + math.cos(i / 16.0 * math.tau) * 0.3, math.sin(i / 16.0 * math.tau) * 0.17) for i in range(17)]
        poly(body, PAPER)
        poly([(0.2, 0.0), (0.44, -0.2), (0.44, 0.2)], GOLD)
        circle(-0.22, -0.04, w * 0.7 / S, INK)
    elif kind == "hands":
        x0, y0 = P(0.0, 0.14)
        r = 0.22 * S
        d.arc([x0 - r, y0 - r, x0 + r, y0 + r], 0, 180, fill=INK, width=int(round(w)))
        for i in range(4):
            x2 = -0.21 + i * 0.14
            line((x2, 0.14), (x2, -0.2 - (0.1 if i in (1, 2) else 0.0)), GOLD if i == 1 else INK, w)
    else:
        poly([(-0.34, 0.0), (-0.1, -0.26), (0.36, -0.26), (0.36, 0.26), (-0.1, 0.26)], PAPER)
        circle(-0.12, 0.0, w * 0.9 / S, GOLD)
    return im.resize((px, px), Image.LANCZOS)


def main():
    kinds = ["toy", "tool", "fish", "seed", "food", "drink", "ranch", "other", "hands"]
    colw = 196
    W = 24 + colw * len(kinds)
    H = 330
    im = Image.new("RGB", (W, H), CARD)
    d = ImageDraw.Draw(im)
    d.text((16, 8), "Today's item icons, redrawn from scripts/ui_icons.gd (not a screenshot). Top: enlarged. Below: the real sizes 34, 30, 28, 22 px.",
           fill=INK, font=font(17))
    for i, k in enumerate(kinds):
        x = 16 + i * colw
        im.paste(icon(k, 96), (x, 44))
        xx = x
        for px in (34, 30, 28, 22):
            im.paste(icon(k, px), (xx, 156 + (34 - px) // 2))
            xx += px + 10
        d.text((x, 204), '"%s"' % k, fill=INK, font=font(17))
        words = USED[k].split(" ")
        lines, cur = [], ""
        for wd in words:
            if len(cur) + len(wd) + 1 > 24:
                lines.append(cur)
                cur = wd
            else:
                cur = (cur + " " + wd).strip()
        lines.append(cur)
        for j, ln in enumerate(lines[:4]):
            d.text((x, 230 + j * 20), ln, fill=(0x8a, 0x73, 0x60), font=font(14))
    os.makedirs("shots/full", exist_ok=True)
    im.save("shots/full/art_icons_code_redraw.png")
    print("wrote shots/full/art_icons_code_redraw.png", im.size)


main()
