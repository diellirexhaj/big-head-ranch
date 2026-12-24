# -*- coding: utf-8 -*-
"""Top-down pictures of the master plan, drawn by code from data/map_plan.json (no art tools).
Run alone:  python tools/map_plan_draw.py     or through tools/map_plan_gen.py
Writes shots/full/map_plan_*.png and smaller copies in docs/full/img/ (those are in git).
"""
import io, json, math, os
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FONT = os.path.join(ROOT, "assets", "fonts", "patrickhand", "PatrickHand-Regular.ttf")
ROAD_COL = {"highway": (214, 120, 60), "main": (236, 196, 92), "road": (190, 160, 110), "street": (250, 250, 250), "lane": (176, 150, 120),
            "alley": (190, 190, 196), "drive": (150, 130, 110)}
DIST_COL = {"town": (232, 170, 150), "city": (176, 176, 214), "homes": (188, 222, 176), "industry": (200, 190, 170), "airport": (206, 212, 220),
            "ranch": (240, 214, 140), "park": (170, 214, 226), "landmark": (214, 190, 226), "wild": (120, 160, 120), "ruins": (170, 150, 140),
            "secret": (226, 200, 150), "fun": (236, 190, 200), "farms": (214, 222, 170)}
LOT_COL = {"house": (120, 150, 110), "shop": (190, 110, 90), "block": (110, 110, 160), "big": (140, 130, 110), "rural": (150, 140, 90),
           "ruin": (120, 110, 105), "pad": (60, 60, 60)}


def font(px):
    try:
        return ImageFont.truetype(FONT, px)
    except Exception:
        return ImageFont.load_default()


def base_h(plan, x, z):
    """the land of the plan (plan frame), as tools/map_plan_gen.py and MapPlan.base_height make it"""
    t = plan["terrain"]
    ox, oz = plan.get("origin", [0.0, 0.0])
    tx, tz = x - ox, z - oz
    h = 2.2 * math.sin(tx * 0.0061 + 1.3) * math.cos(tz * 0.0053 - 0.4) + 1.4 * math.sin(tx * 0.013 - tz * 0.011)
    for hx, hz, hr, hh in t["hills"]:
        h += hh * math.exp(-((x - hx) ** 2 + (z - hz) ** 2) / (2.0 * (hr * 0.5) ** 2))
    b = plan["bounds"]
    edge = min(x - b[0], b[2] - x, z - b[1], b[3] - z)
    if edge < plan["rim"]:
        k = 1.0 - max(0.0, edge) / plan["rim"]
        h += 48.0 * k * k * (3 - 2 * k)
    h += 6.0 - t.get("datum", 0.0)
    hm = t.get("home")
    if hm:
        r = hm["rect"]
        ddx = max(r[0] - x, x - r[0] - r[2], 0.0)
        ddz = max(r[1] - z, z - r[1] - r[3], 0.0)
        if ddx < hm["blend"] and ddz < hm["blend"]:
            k = max(0.0, min(1.0, math.hypot(ddx, ddz) / hm["blend"]))
            h *= k * k * (3.0 - 2.0 * k)
    return h


def draw(plan, path, view, scale, labels="all", lots=True, title=""):
    x0, z0, x1, z1 = view
    W, H = int((x1 - x0) * scale), int((z1 - z0) * scale)
    P = lambda x, z: ((x - x0) * scale, (z - z0) * scale)
    # ground: snow tinted by height with a light from the north-west
    step = max(4, int(8 / scale) * 2)
    gw, gh = W // step + 2, H // step + 2
    small = Image.new("RGB", (gw, gh))
    px = small.load()
    for j in range(gh):
        for i in range(gw):
            x, z = x0 + i * step / scale, z0 + j * step / scale
            h = base_h(plan, x, z)
            sh = (base_h(plan, x - 6, z - 6) - base_h(plan, x + 6, z + 6)) * 2.2
            v = max(150, min(250, int(228 + sh * 6 - max(0.0, h - 14) * 0.5)))
            px[i, j] = (v - 8, v - 2, v + 4 if v < 250 else 254)
    img = small.resize((gw * step, gh * step), Image.BILINEAR).crop((0, 0, W, H)).convert("RGBA")
    ov = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(ov)
    for w in plan["wild"]:
        d.polygon([P(x, z) for x, z in w["poly"]], fill=(70, 120, 80, 70), outline=(60, 100, 60, 200))
    for ds in plan["districts"]:
        c = DIST_COL.get(ds["kind"], (200, 200, 200))
        d.polygon([P(x, z) for x, z in ds["poly"]], fill=c + (95,), outline=c + (255,))
    for rs in plan["reserved"]:
        if rs[0].startswith("The ranch"):
            d.rectangle([P(rs[1], rs[2]), P(rs[1] + rs[3], rs[2] + rs[4])], fill=(90, 140, 90, 60))
        elif "park" in rs[0].lower() or "garden" in rs[0].lower() or "plaza" in rs[0].lower() or "square" in rs[0].lower():
            d.rectangle([P(rs[1], rs[2]), P(rs[1] + rs[3], rs[2] + rs[4])], fill=(150, 200, 150, 150))
    img = Image.alpha_composite(img, ov)
    d = ImageDraw.Draw(img)
    # water
    lk = plan["water"]["lake"]
    d.ellipse([P(lk["c"][0] - lk["rx"], lk["c"][1] - lk["rz"]), P(lk["c"][0] + lk["rx"], lk["c"][1] + lk["rz"])], fill=(178, 214, 236), outline=(120, 160, 200), width=2)
    for rv in plan["water"]["rivers"]:
        d.line([P(q[0], q[1]) for q in rv["pts"]], fill=(150, 196, 228), width=max(2, int(rv["w"] * scale)), joint="curve")
    # rail
    for key in ("old_branch", "main_line"):
        pts = [P(x, z) for x, z in plan["rail"][key]]
        d.line(pts, fill=(90, 80, 80), width=max(1, int(2 * scale)))
        for i in range(len(pts) - 1):
            n = int(math.hypot(pts[i + 1][0] - pts[i][0], pts[i + 1][1] - pts[i][1]) / max(6, 10 * scale))
            for k in range(n):
                t = k / max(n, 1)
                cx, cy = pts[i][0] + (pts[i + 1][0] - pts[i][0]) * t, pts[i][1] + (pts[i + 1][1] - pts[i][1]) * t
                d.line([(cx - 3, cy), (cx + 3, cy)], fill=(90, 80, 80), width=1)
    # ground features: runway, circuit, drag strip, plaza, fences
    for f in plan.get("features", []):
        k = f["kind"]
        if f.get("rect"):
            r = f["rect"]
            if k == "pond":
                d.ellipse([P(r[0], r[1]), P(r[0] + r[2], r[1] + r[3])], fill=(178, 214, 236), outline=(120, 160, 200))
            else:
                d.rectangle([P(r[0], r[1]), P(r[0] + r[2], r[1] + r[3])], fill=(150, 200, 150) if k == "square" else (120, 124, 132), outline=(70, 70, 80))
        elif k in ("runway", "taxiway", "strip", "track"):
            pts = [P(x, z) for x, z in f["pts"]]
            if f.get("closed"):
                pts.append(pts[0])
            d.line(pts, fill=(84, 88, 98) if k != "taxiway" else (120, 124, 132), width=max(2, int(f["w"] * scale)), joint="curve")
            if k in ("runway", "strip"):
                d.line(pts, fill=(240, 240, 240), width=1)
        elif k == "fence":
            pts = [P(x, z) for x, z in f["pts"]] + [P(*f["pts"][0])]
            d.line(pts, fill=(110, 60, 40), width=max(2, int(1.5 * scale)))
        elif k == "gate":
            x, y = P(*f["pts"][0])
            d.rectangle([x - 5, y - 5, x + 5, y + 5], fill=(110, 60, 40), outline=(20, 20, 20))
    # ranch plot
    rp = plan["ranch"]["plot"]
    wr = plan["ranch"]["wild_ring"]
    d.rectangle([P(rp[0] - wr, rp[1] - wr), P(rp[0] + rp[2], rp[1] + rp[3] + wr)], outline=(70, 110, 70), width=2)
    d.rectangle([P(rp[0], rp[1]), P(rp[0] + rp[2], rp[1] + rp[3])], outline=(150, 100, 30), width=max(2, int(3 * scale)))
    for zn in plan["ranch"]["zones"]:
        r = zn["rect"]
        d.rectangle([P(r[0], r[1]), P(r[0] + r[2], r[1] + r[3])], outline=(190, 150, 80), width=1)
        if scale >= 0.9:
            d.text(P(r[0] + 4, r[1] + 2), zn["id"], fill=(120, 80, 30), font=font(max(11, int(12 * scale))))
    # lots
    if lots:
        for l in plan["lots"]:
            c = LOT_COL.get(l["kind"], (90, 90, 90))
            if l["kind"] == "pocket":
                d.polygon([P(x, z) for x, z in l["corners"]], outline=(110, 140, 110), fill=(168, 208, 160) if l["use"] == "pocket_park" else (186, 188, 196))
                continue
            d.polygon([P(x, z) for x, z in l["corners"]], outline=c, fill=None)
            if (scale >= 1.2 or l["kind"] == "pad") and l.get("level", True):
                b = l["bld"]
                fx, fz = l["face"]
                ax = (-fz, fx)
                cs = []
                for sx, sz in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                    cs.append(P(b["x"] + ax[0] * sx * b["w"] / 2 - fx * sz * b["d"] / 2, b["z"] + ax[1] * sx * b["w"] / 2 - fz * sz * b["d"] / 2))
                d.polygon(cs, fill=c)
                dx, dz = P(l["door"][0], l["door"][1])
                d.ellipse([dx - 2, dz - 2, dx + 2, dz + 2], fill=(250, 220, 60))
                if "drive_end" in l and scale >= 2.0:
                    d.line([P(l["curb"][0], l["curb"][1]), P(l["drive_end"][0], l["drive_end"][1])], fill=(150, 150, 158), width=max(2, int(l["drive_w"] * scale)))
    if scale >= 3.0:
        for b in plan.get("parking", []):
            x, y = P(b["x"], b["z"])
            a = math.radians(b["yaw"])
            ux, uz = math.sin(a) * 2.6 * scale, math.cos(a) * 2.6 * scale
            vx, vz = math.cos(a) * 0.9 * scale, -math.sin(a) * 0.9 * scale
            d.polygon([(x - ux - vx, y - uz - vz), (x + ux - vx, y + uz - vz), (x + ux + vx, y + uz + vz), (x - ux + vx, y - uz + vz)], outline=(120, 120, 140))
    # roads: casing then fill, minor classes first
    order = ["drive", "alley", "lane", "street", "road", "main", "highway"]
    for casing in (True, False):
        for cls in order:
            wm = plan["classes"][cls]["w"]
            for e in plan["edges"]:
                if e["cls"] != cls:
                    continue
                pts = [P(p[0], p[1]) for p in e["pts"]]
                w = max(2, int(round(wm * scale)))
                d.line(pts, fill=(70, 70, 80) if casing else ROAD_COL[cls], width=w + 2 if casing else w, joint="curve")
    if scale >= 3.0:
        for b in plan.get("parking", []):
            if b["kind"] != "kerb":
                continue
            x, y = P(b["x"], b["z"])
            a = math.radians(b["yaw"])
            ux, uz = math.sin(a) * 2.6 * scale, math.cos(a) * 2.6 * scale
            vx, vz = math.cos(a) * 0.9 * scale, -math.sin(a) * 0.9 * scale
            d.polygon([(x - ux - vx, y - uz - vz), (x + ux - vx, y + uz - vz), (x + ux + vx, y + uz + vz), (x - ux + vx, y - uz + vz)], outline=(150, 150, 170))
        for zb in plan.get("crossings", []):
            x, y = P(zb["x"], zb["z"])
            a = math.radians(zb["yaw"])
            tx, tz = math.sin(a), math.cos(a)          # along the road
            nx, nz = tz, -tx                           # across it
            for k in range(-3, 4):
                cx, cy = x + nx * k * zb["len"] / 7.0 * scale, y + nz * k * zb["len"] / 7.0 * scale
                d.line([(cx - tx * 1.5 * scale, cy - tz * 1.5 * scale), (cx + tx * 1.5 * scale, cy + tz * 1.5 * scale)], fill=(255, 255, 255), width=max(1, int(0.5 * scale)))
    if scale >= 1.5:
        for l in plan["lots"]:
            if "buy" in l:
                x, y = P(l["buy"][0], l["buy"][1])
                d.ellipse([x - 4, y - 4, x + 4, y + 4], fill=(240, 130, 30), outline=(60, 30, 0))
                bx, by = P(l["buy_bay"][0], l["buy_bay"][1])
                d.rectangle([bx - 3, by - 3, bx + 3, by + 3], outline=(240, 130, 30), width=2)
    for c in plan["circles"]:
        x, y = P(c["x"], c["z"])
        r = c["r"] * scale
        d.ellipse([x - r, y - r, x + r, y + r], fill=ROAD_COL["street"], outline=(70, 70, 80))
    for b in plan["bridges"]:
        x, y = P(b["x"], b["z"])
        r = max(5, 9 * scale)
        d.rectangle([x - r, y - r, x + r, y + r], outline=(40, 60, 140), width=2)
    for n in plan["nodes"]:
        x, y = P(n["x"], n["z"])
        if n["type"] == "roundabout":
            r = max(5, 15 * scale)
            d.ellipse([x - r, y - r, x + r, y + r], fill=ROAD_COL["highway"], outline=(70, 70, 80), width=2)
            d.ellipse([x - r * 0.45, y - r * 0.45, x + r * 0.45, y + r * 0.45], fill=(150, 200, 150))
        elif n["type"] == "signal":
            r = max(3, 4 * scale)
            d.ellipse([x - r, y - r, x + r, y + r], fill=(220, 60, 60), outline=(40, 40, 40))
        elif n["type"] == "DEAD_END":
            d.line([(x - 8, y - 8), (x + 8, y + 8)], fill=(255, 0, 0), width=3)
            d.line([(x - 8, y + 8), (x + 8, y - 8)], fill=(255, 0, 0), width=3)
    # labels
    def label(x, z, text, px, fill=(30, 40, 90), anchor="mm", halo=(255, 255, 255)):
        f = font(px)
        X, Y = P(x, z)
        d.text((X, Y), text, fill=fill, font=f, anchor=anchor, stroke_width=3, stroke_fill=halo)

    if labels in ("all", "streets"):
        seen = {}
        for e in plan["edges"]:
            if e["len"] < 90 / max(scale, 0.5) or e["name"].startswith("("):
                continue
            k = e["name"]
            if seen.get(k, 0) >= (2 if scale < 1.5 else 4):
                continue
            seen[k] = seen.get(k, 0) + 1
            m = e["pts"][len(e["pts"]) // 2]
            label(m[0], m[1], e["name"], max(11, int(9 * scale + 5)), fill=(70, 60, 50))
    for pl in plan["places"]:
        if pl["kind"] == "gift" and scale < 1.5:
            continue
        small_shop = pl["kind"] == "shop" and "address" in pl and scale < 1.5 and pl["district"] == "oldtown"
        if small_shop:
            continue
        tight = pl["district"] == "oldtown" and pl.get("address", "").endswith("Main Street")
        up = (-9.0 if pl["z"] < 0 else 9.0) * (1 + (len(pl["id"]) % 2)) if tight else 0.0
        label(pl["x"], pl["z"] + up, pl["name"] + ("" if (scale < 1.5 or tight) else "\n" + pl.get("address", "")), max(12, int((5 if tight else 8) * scale + 7)), fill=(20, 20, 20))
    for f in plan.get("features", []):
        if f["kind"] in ("runway", "track", "strip"):
            xs = [q[0] for q in f["pts"]]
            zs = [q[1] for q in f["pts"]]
            label(sum(xs) / len(xs), sum(zs) / len(zs) + (14 if f["kind"] != "track" else 0), f["name"], max(12, int(8 * scale + 7)), fill=(20, 20, 20))
    for ds in plan["districts"]:
        xs = [p[0] for p in ds["poly"]]
        zs = [p[1] for p in ds["poly"]]
        ly_ = min(zs) + 16 / scale if ds["kind"] not in ("homes", "town", "city", "industry") else sum(zs) / len(zs) - 40
        label(sum(xs) / len(xs), ly_, ds["name"].upper(), max(14, int(10 * scale + 9)), fill=(120, 40, 40))
    for w in plan["wild"]:
        xs = [p[0] for p in w["poly"]]
        zs = [p[1] for p in w["poly"]]
        txt = ("predators: " if w.get("predators", True) else "hunting ground, no predators: ") + ", ".join(w["animals"])
        label(sum(xs) / len(xs), max(zs) - 22 / scale, txt, max(12, int(8 * scale + 6)), fill=(30, 90, 40))
        for sg in w.get("signs", []):
            x, y = P(sg[0], sg[1])
            d.polygon([(x, y - 7), (x + 6, y + 5), (x - 6, y + 5)], fill=(150, 100, 50), outline=(40, 20, 0))
    if scale >= 2.5:
        for sid, q in plan.get("spots", {}).items():
            x, y = P(q[0], q[1])
            if 0 <= x < W and 0 <= y < H:
                d.ellipse([x - 3, y - 3, x + 3, y + 3], fill=(200, 40, 40))
                d.text((x + 5, y - 7), sid, fill=(120, 20, 20), font=font(max(11, int(3.4 * scale + 2))), stroke_width=2, stroke_fill=(255, 255, 255))
    label(lk["c"][0], lk["c"][1], lk["name"], max(13, int(9 * scale + 8)), fill=(40, 80, 140))
    label(rp[0] + rp[2] / 2, rp[1] + rp[3] / 2, "YOUR RANCH  %d x %d m" % (rp[2], rp[3]), max(14, int(10 * scale + 10)), fill=(130, 80, 10))
    # scale bar + legend + title
    bx, by = 20, H - 30
    d.line([(bx, by), (bx + 200 * scale, by)], fill=(20, 20, 20), width=4)
    d.text((bx, by - 22), "200 m", fill=(20, 20, 20), font=font(18))
    lx, ly = 20, 20
    if title:
        d.text((lx, ly), title, fill=(20, 20, 60), font=font(30), stroke_width=3, stroke_fill=(255, 255, 255))
        ly += 44
    for cls in ["highway", "main", "road", "street", "lane", "alley", "drive"]:
        d.line([(lx, ly + 8), (lx + 40, ly + 8)], fill=(70, 70, 80), width=9)
        d.line([(lx, ly + 8), (lx + 40, ly + 8)], fill=ROAD_COL[cls], width=7)
        nm = {"highway": "ring highway", "main": "main road", "road": "country road", "street": "street", "lane": "country lane", "alley": "alley", "drive": "private drive"}[cls]
        d.text((lx + 50, ly - 3), nm, fill=(20, 20, 20), font=font(18), stroke_width=2, stroke_fill=(255, 255, 255))
        ly += 22
    d.text((lx, ly), "O roundabout   red dot = traffic light   blue box = bridge", fill=(20, 20, 20), font=font(18), stroke_width=2, stroke_fill=(255, 255, 255))
    os.makedirs(os.path.dirname(path), exist_ok=True)
    img.convert("RGB").save(path)
    return img


def draw_all(plan):
    ox, oz = plan.get("origin", [0.0, 0.0])
    _draw = globals()["draw"]

    def draw(pl, path, view, scale, **kw):   # the views below are written in the town frame
        if view is not b:
            view = (view[0] + ox, view[1] + oz, view[2] + ox, view[3] + oz)
        return _draw(pl, path, view, scale, **kw)

    b = plan["bounds"]
    out = os.path.join(ROOT, "shots", "full")
    doc = os.path.join(ROOT, "docs", "full", "img")
    os.makedirs(doc, exist_ok=True)
    a = draw(plan, os.path.join(out, "map_plan_region.png"), b, 1.0, labels="none", lots=True, title="Evergreen Valley - the whole region (2.9 x 2.05 km)")
    a.convert("RGB").resize((a.width * 6 // 10, a.height * 6 // 10), Image.LANCZOS).save(os.path.join(doc, "map_plan_region.jpg"), quality=86)
    c = draw(plan, os.path.join(out, "map_plan_city.png"), (-480, -640, 1050, 620), 2.0, labels="all", title="The city inside the ring: streets, lots, places")
    c.convert("RGB").resize((c.width // 2, c.height // 2), Image.LANCZOS).save(os.path.join(doc, "map_plan_city.jpg"), quality=86)
    m = draw(plan, os.path.join(out, "map_plan_maple.png"), (-420, -310, 30, 30), 4.0, labels="all", title="Maple Hill close up: every lot has a street front and a door")
    m.convert("RGB").resize((m.width // 2, m.height // 2), Image.LANCZOS).save(os.path.join(doc, "map_plan_maple.jpg"), quality=86)
    w = draw(plan, os.path.join(out, "map_plan_west.png"), (-1420, -380, -400, 760), 1.8, labels="all", title="The west valley: your ranch, the market at your drive, Whitetail Meadows, the road to town")
    w.convert("RGB").resize((w.width * 6 // 10, w.height * 6 // 10), Image.LANCZOS).save(os.path.join(doc, "map_plan_west.jpg"), quality=86)
    rn = draw(plan, os.path.join(out, "map_plan_ranch.png"), (-1350, 30, -690, 470), 3.2, labels="all", title="The ranch plot (400 x 340 m): zones and the story's spots")
    rn.convert("RGB").resize((rn.width * 6 // 10, rn.height * 6 // 10), Image.LANCZOS).save(os.path.join(doc, "map_plan_ranch.jpg"), quality=86)
    ea = draw(plan, os.path.join(out, "map_plan_east.png"), (830, -990, 1400, 150), 2.2, labels="all", title="East: Hollowbrook, Wolf Ridge, the hidden lane to Starfall House")
    ea.convert("RGB").resize((ea.width * 6 // 10, ea.height * 6 // 10), Image.LANCZOS).save(os.path.join(doc, "map_plan_east.jpg"), quality=86)
    ot = draw(plan, os.path.join(out, "map_plan_oldtown.png"), (-30, -250, 330, 150), 5.0, labels="all", title="Old Town: shop rows, buying doors (orange), parking bays, crossings")
    ot.convert("RGB").resize((ot.width // 2, ot.height // 2), Image.LANCZOS).save(os.path.join(doc, "map_plan_oldtown.jpg"), quality=86)
    print("[mapplan] pictures written to shots/full/map_plan_*.png and docs/full/img/")


if __name__ == "__main__":
    with io.open(os.path.join(ROOT, "data", "map_plan.json"), encoding="utf-8") as f:
        draw_all(json.load(f))
