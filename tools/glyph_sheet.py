# Preview of every UI glyph (scripts/ui/ui_glyphs.gd) without starting the game: python tools/glyph_sheet.py
# Draws them like UiGlyph.draw (2-unit round strokes on a 24 grid) at 48 and 24 px on journal paper,
# into shots/full/art_glyphs.png. Uses Pillow.
import io, json, math, os, re
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
src = io.open(os.path.join(ROOT, "scripts/ui/ui_glyphs.gd"), encoding="utf-8").read()
body = src.split("# GLYPHS-BEGIN")[1].split("# GLYPHS-END")[0]
body = body[body.index("{"):body.rindex("}") + 1]
G = json.loads(body)
INK, PAPER, CREAM, LINE = (59, 42, 32), (246, 236, 218), (255, 247, 232), (205, 187, 152)


def glyph(name, px, col=INK, ss=6):
    S = px * ss
    im = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    s = S / 24.0
    w = max(2.0 * s, 1.5 * ss)
    def P(x, y): return (x * s, y * s)
    def cap(p):
        d.ellipse([p[0] - w / 2, p[1] - w / 2, p[0] + w / 2, p[1] + w / 2], fill=col)
    for cmd in G[name]:
        k = cmd[0]
        if k in ("l", "p", "f"):
            a = cmd[1]
            pts = [P(a[i], a[i + 1]) for i in range(0, len(a) - 1, 2)]
            if k == "f":
                d.polygon(pts, fill=col); continue
            if k == "p": pts.append(pts[0])
            d.line(pts, fill=col, width=int(w), joint="curve")
            for p in pts: cap(p)
        elif k == "a":
            cx, cy, r, a0, a1 = cmd[1:6]
            n = max(16, int(abs(a1 - a0) / 4))
            pts = [P(cx + r * math.cos(math.radians(a0 + (a1 - a0) * i / n)), cy + r * math.sin(math.radians(a0 + (a1 - a0) * i / n))) for i in range(n + 1)]
            d.line(pts, fill=col, width=int(w), joint="curve"); cap(pts[0]); cap(pts[-1])
        elif k == "c":
            cx, cy, r = cmd[1:4]
            n = 72
            pts = [P(cx + r * math.cos(2 * math.pi * i / n), cy + r * math.sin(2 * math.pi * i / n)) for i in range(n + 1)]
            d.line(pts, fill=col, width=int(w), joint="curve")
        elif k == "d":
            cx, cy, r = cmd[1:4]
            c = P(cx, cy); rr = r * s
            d.ellipse([c[0] - rr, c[1] - rr, c[0] + rr, c[1] + rr], fill=col)
    return im.resize((px, px), Image.LANCZOS)


if __name__ == "__main__":
    names = list(G.keys())
    cols = 8
    cw, ch = 150, 120
    rows = (len(names) + cols - 1) // cols
    sheet = Image.new("RGB", (cols * cw + 40, rows * ch + 40), PAPER)
    d = ImageDraw.Draw(sheet)
    try:
        font = ImageFont.truetype(os.path.join(ROOT, "assets/fonts/Nunito-Regular.ttf"), 15)
    except Exception:
        font = ImageFont.load_default()
    for i, n in enumerate(names):
        x = 20 + (i % cols) * cw
        y = 20 + (i // cols) * ch
        d.rounded_rectangle([x + 10, y + 6, x + 70, y + 66], 8, fill=CREAM, outline=LINE)
        g = glyph(n, 48)
        sheet.paste(g, (x + 16, y + 12), g)
        g2 = glyph(n, 24)
        sheet.paste(g2, (x + 90, y + 24), g2)
        g3 = glyph(n, 16)
        sheet.paste(g3, (x + 122, y + 28), g3)
        d.text((x + 10, y + 74), n, fill=INK, font=font)
    out = os.path.join(ROOT, "shots/full/art_glyphs.png")
    sheet.save(out)
    print("glyph sheet:", out, len(names), "glyphs")
