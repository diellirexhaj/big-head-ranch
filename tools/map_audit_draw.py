# Draws the map audit (tools/map_audit.gd, `--shot mapaudit`) as top-down pictures.
#   python tools/map_audit_draw.py [shots/full/map_audit_today.json] [prefix, default "map_today"]
# Writes shots/full/<prefix>_roads.png, <prefix>_objects.png and <prefix>_zoom_N.png (the worst spots).
import io
import json
import math
import os
import sys

from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
SRC = sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, "shots", "full", "map_audit_today.json")
PREFIX = sys.argv[2] if len(sys.argv) > 2 else "map_today"
OUT = os.path.dirname(os.path.abspath(SRC))

SNOW = (236, 241, 246)
INK = (38, 46, 70)
KIND_COL = {"asphalt": (92, 100, 112), "dirt": (150, 128, 100), "track": (120, 170, 205), "drive": (150, 128, 100)}
RED = (214, 40, 40)
ORANGE = (240, 140, 20)
PURPLE = (140, 60, 190)
BLUE = (30, 110, 220)
TEAL = (0, 150, 140)
BROWN = (120, 80, 40)
MAGENTA = (210, 40, 160)


def font(size):
    for f in ("assets/fonts/fredoka/Fredoka-Regular.ttf", "assets/fonts/patrickhand/PatrickHand-Regular.ttf"):
        p = os.path.join(ROOT, f)
        if os.path.exists(p):
            try:
                return ImageFont.truetype(p, size)
            except Exception:
                pass
    for f in ("C:/Windows/Fonts/segoeui.ttf", "C:/Windows/Fonts/arial.ttf"):
        if os.path.exists(f):
            return ImageFont.truetype(f, size)
    return ImageFont.load_default()


class View:
    def __init__(self, cx, cz, half, px):
        self.cx, self.cz, self.half, self.px = cx, cz, half, px
        self.s = px / (2.0 * half)
        self.img = Image.new("RGB", (px, px), SNOW)
        self.d = ImageDraw.Draw(self.img)

    def pt(self, x, z):
        return ((x - self.cx + self.half) * self.s, (z - self.cz + self.half) * self.s)

    def inside(self, x, z, pad=0.0):
        return abs(x - self.cx) <= self.half + pad and abs(z - self.cz) <= self.half + pad

    def road(self, r, col=None, extra=0.0):
        pts = [self.pt(p[0], p[1]) for p in r["pts"]]
        if r.get("closed"):
            pts.append(pts[0])
        w = max(2, int(round((r["width"] + extra) * self.s)))
        c = col or KIND_COL.get(r.get("kind", "asphalt"), KIND_COL["asphalt"])
        self.d.line(pts, fill=c, width=w, joint="curve")
        if w >= 6:
            rr = w / 2.0 - 0.5
            for p in (pts[0], pts[-1]):
                self.d.ellipse([p[0] - rr, p[1] - rr, p[0] + rr, p[1] + rr], fill=c)

    def buildings(self, data, col=(196, 203, 214)):
        for b in data.get("buildings", []):
            x, z, w, dd = b[0], b[1], b[2], b[3]
            if not self.inside(x, z, 40):
                continue
            if len(b) > 4 and b[4] > 1.25 * max(w, dd) and max(w, dd) < 11:
                continue   # taller than wide: trees, poles, silos - not drawn as buildings
            a = self.pt(x - w / 2, z - dd / 2)
            c = self.pt(x + w / 2, z + dd / 2)
            self.d.rectangle([a[0], a[1], c[0], c[1]], fill=col, outline=(170, 178, 190))

    def mark(self, x, z, col, r=7, label=None, shape="dot", f=None):
        if not self.inside(x, z):
            return
        p = self.pt(x, z)
        if shape == "ring":
            self.d.ellipse([p[0] - r, p[1] - r, p[0] + r, p[1] + r], outline=col, width=3)
        elif shape == "tri":
            self.d.polygon([(p[0], p[1] - r), (p[0] - r, p[1] + r * 0.8), (p[0] + r, p[1] + r * 0.8)], fill=col, outline=(255, 255, 255))
        elif shape == "sq":
            self.d.rectangle([p[0] - r, p[1] - r, p[0] + r, p[1] + r], fill=col, outline=(255, 255, 255))
        else:
            self.d.ellipse([p[0] - r, p[1] - r, p[0] + r, p[1] + r], fill=col, outline=(255, 255, 255))
        if label is not None:
            self.d.text((p[0] + r + 2, p[1] - r - 4), str(label), fill=col, font=f or font(16), stroke_width=3, stroke_fill=(255, 255, 255))


def panel(view, title, lines, width=760):
    """A paper panel with the legend / list to the right of the map."""
    h = view.px
    out = Image.new("RGB", (view.px + width, h), (253, 248, 236))
    out.paste(view.img, (0, 0))
    d = ImageDraw.Draw(out)
    d.text((view.px + 24, 18), title, fill=INK, font=font(34))
    y = 70
    for ln in lines:
        col, text, size = INK, ln, 19
        if isinstance(ln, tuple):
            col, text = ln[0], ln[1]
            size = ln[2] if len(ln) > 2 else 19
        f = font(size)
        # wrap
        words = text.split(" ")
        cur = ""
        for w in words:
            if d.textlength(cur + " " + w, font=f) > width - 48 and cur:
                d.text((view.px + 24, y), cur, fill=col, font=f)
                y += size + 5
                cur = "    " + w
            else:
                cur = (cur + " " + w).strip() if cur else w
        d.text((view.px + 24, y), cur, fill=col, font=f)
        y += size + 7
        if y > h - 30:
            break
    return out


def short(s, n=70):
    return s if len(s) <= n else s[: n - 1] + "..."


def main():
    data = json.load(io.open(SRC, encoding="utf-8"))
    half = float(data.get("half", 450.0)) + 14.0
    roads = data["roads"]
    rf = data["road_findings"]
    sf = data["scene_findings"]
    # the same rules as tools/map_audit.gd (so an older audit file is drawn the way the tool judges today)
    def keep_float(f):
        sz = f.get("size", [9, 9, 9])
        t = f.get("type", "floats")
        if f.get("owner", "").startswith("Wildlife"):
            return False
        if t == "posts":
            return sz[1] <= 3.0 and 0.45 < f.get("gap", 1.0) <= 2.0
        if t == "hangs":
            return max(sz[0], sz[2]) >= 3.0 and sz[1] >= 1.5
        return max(sz) >= 0.5 and sz[1] >= 0.15
    sf["floating"] = [f for f in sf["floating"] if keep_float(f)]
    sf["on_road"] = [f for f in sf["on_road"] if not f.get("owner", "").startswith("RoadSnowBanks")]

    # ---------------------------------------------------------------- roads
    v = View(0, 0, half, 2000)
    v.buildings(data)
    island_names = set()
    for isl in rf["islands"]:
        for nm in isl["road"].split(", "):
            island_names.add(nm)
    for r in roads:
        v.road(r, ORANGE if r["name"] in island_names else None)
    lines = [
        (INK, "%d roads, %d junctions. Grey = paved, brown = dirt, blue = race circuit." % (len(roads), rf.get("junctions", 0))),
        (RED, "%d dead ends (road stops, no junction, no turning place)" % len(rf["dead_ends"]), 22),
        (RED, "   of these %d end at nothing (ring): no building or place within 25 m" % len(rf["ends_at_nothing"])),
        (ORANGE, "%d road pieces not joined to the network (orange)" % len(rf["islands"]), 22),
        (PURPLE, "%d badly shaped junctions (triangle)" % len(rf["bad_junctions"]), 22),
        "",
    ]
    nothing = {(round(f["pos"][0]), round(f["pos"][1])) for f in rf["ends_at_nothing"]}
    n = 1
    f16 = font(17)
    for f in rf["dead_ends"]:
        x, z = f["pos"]
        v.mark(x, z, RED, 8, n, f=f16)
        if (round(x), round(z)) in nothing:
            v.mark(x, z, RED, 15, shape="ring")
        lines.append((RED, "%d  %s%s" % (n, short(f["road"], 44), "  - ends at nothing" if (round(x), round(z)) in nothing else ""), 16))
        n += 1
    for f in rf["islands"]:
        x, z = f["pos"]
        v.mark(x, z, ORANGE, 8, n, shape="sq", f=f16)
        lines.append((ORANGE, "%d  %s: %s" % (n, short(f["road"], 50), f["what"]), 16))
        n += 1
    for f in rf["bad_junctions"]:
        x, z = f["pos"]
        v.mark(x, z, PURPLE, 8, n, shape="tri", f=f16)
        lines.append((PURPLE, "%d  %s: %s" % (n, short(f["road"], 36), short(f["what"], 80)), 16))
        n += 1
    panel(v, "Today's map: the roads", lines).save(os.path.join(OUT, PREFIX + "_roads.png"))

    # ---------------------------------------------------------------- objects
    def draw_objects(view, numbered=False):
        view.buildings(data)
        for r in roads:
            view.road(r)
        k = 0
        listed = []
        big = view.s > 4
        for f in sf["sunk"]:
            view.mark(f["pos"][0], f["pos"][2], BROWN, 6 if big else 3, shape="sq")
        for f in sf["floating"]:
            col = BLUE if f.get("type") == "floats" else TEAL
            if view.inside(f["pos"][0], f["pos"][2]):
                k += 1
                listed.append((col, "%d  [%s] %s" % (k, f["owner"], f["what"]), 15))
            view.mark(f["pos"][0], f["pos"][2], col, 7 if big else 4, k if numbered else None)
        for f in sf["on_road"]:
            if f.get("kind") == "col":
                col = MAGENTA
            elif f.get("blocks"):
                col = RED
            else:
                col = ORANGE
            if view.inside(f["pos"][0], f["pos"][2]):
                k += 1
                listed.append((col, "%d  [%s] %s" % (k, f["owner"], f["what"]), 15))
            view.mark(f["pos"][0], f["pos"][2], col, 7 if big else 4, k if numbered else None)
        return listed

    v = View(0, 0, half, 2000)
    draw_objects(v)
    blocks = [f for f in sf["on_road"] if f.get("kind") != "col" and f.get("blocks")]
    hangs = [f for f in sf["on_road"] if f.get("kind") != "col" and not f.get("blocks")]
    cols = [f for f in sf["on_road"] if f.get("kind") == "col"]
    fl = {"floats": 0, "hangs": 0, "posts": 0}
    for f in sf["floating"]:
        fl[f.get("type", "floats")] = fl.get(f.get("type", "floats"), 0) + 1

    def owners(lst, top=10):
        c = {}
        for f in lst:
            o = f["owner"].split("/")[0]
            c[o] = c.get(o, 0) + 1
        return sorted(c.items(), key=lambda kv: -kv[1])[:top]

    lines = [
        (RED, "%d things stand on a road (red)" % len(blocks), 22),
        (ORANGE, "%d things hang low over a road, 2 - 4.5 m (orange)" % len(hangs), 22),
        (MAGENTA, "%d invisible solid blocks on a road (pink)" % len(cols), 22),
        (BLUE, "%d things float above the ground (blue)" % fl["floats"], 22),
        (TEAL, "%d stand with one side in the air over a slope, %d fences / frames with posts in the air (teal)" % (fl["hangs"], fl["posts"]), 22),
        (BROWN, "%d things are more than half buried (brown squares)" % len(sf["sunk"]), 22),
        "",
        (INK, "Who put things on roads (builder: count)", 22),
    ]
    for o, c in owners(blocks + cols, 14):
        lines.append((RED, "   %s: %d" % (o, c), 18))
    lines.append((INK, "Who made the floating things", 22))
    for o, c in owners(sf["floating"], 12):
        lines.append((BLUE, "   %s: %d" % (o, c), 18))
    lines.append((INK, "Who buried things", 22))
    for o, c in owners(sf["sunk"], 8):
        lines.append((BROWN, "   %s: %d" % (o, c), 18))
    panel(v, "Today's map: things on roads, floating, sunk", lines).save(os.path.join(OUT, PREFIX + "_objects.png"))

    # ---------------------------------------------------------------- zooms of the worst spots
    cell = 90.0
    score = {}
    for f in blocks + cols:
        k = (math.floor(f["pos"][0] / cell), math.floor(f["pos"][2] / cell))
        score[k] = score.get(k, 0) + 2
    for f in sf["floating"]:
        k = (math.floor(f["pos"][0] / cell), math.floor(f["pos"][2] / cell))
        score[k] = score.get(k, 0) + 1
    for f in rf["dead_ends"] + rf["bad_junctions"]:
        k = (math.floor(f["pos"][0] / cell), math.floor(f["pos"][1] / cell))
        score[k] = score.get(k, 0) + 2
    best = sorted(score.items(), key=lambda kv: -kv[1])[:6]
    for i, (k, sc) in enumerate(best):
        cx, cz = (k[0] + 0.5) * cell, (k[1] + 0.5) * cell
        zv = View(cx, cz, cell * 0.62, 1400)
        listed = draw_objects(zv, True)
        for f in rf["dead_ends"]:
            zv.mark(f["pos"][0], f["pos"][1], RED, 16, "dead end", shape="ring")
        for f in rf["bad_junctions"]:
            zv.mark(f["pos"][0], f["pos"][1], PURPLE, 10, short(f["what"], 40), shape="tri")
        panel(zv, "Zoom %d: around (%d, %d)" % (i + 1, cx, cz), listed, 900).save(os.path.join(OUT, "%s_zoom_%d.png" % (PREFIX, i + 1)))
    print("wrote", PREFIX + "_roads.png", PREFIX + "_objects.png", "and", len(best), "zooms into", OUT)


if __name__ == "__main__":
    main()
