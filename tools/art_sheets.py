# Art seat: contact sheets for the art / UI audit. Run from the seat folder:
#   python tools/art_sheets.py [models] [ui] [fronts] [cars] [icons] [extra]
# Reads the single pictures the tours saved (shots/full/art_models, art_fronts, art_cars, shots/ui_*.png ...)
# and writes labelled sheets to shots/full/art_*.png. Needs Pillow. No picture is generated: only laid out.
import glob
import os
import sys

from PIL import Image, ImageDraw, ImageFont

OUT = "shots/full"
PAPER = (253, 248, 236)
INK = (43, 36, 30)


def font(px):
    for f in ("C:/Windows/Fonts/segoeui.ttf", "C:/Windows/Fonts/arial.ttf"):
        if os.path.exists(f):
            return ImageFont.truetype(f, px)
    return ImageFont.load_default()


def sheet(files, labels, out, cols, tw, th, title="", label_px=15):
    if not files:
        print("no pictures for", out)
        return
    rows = (len(files) + cols - 1) // cols
    pad = 6
    lab = label_px + 8
    head = 34 if title else 0
    W = cols * (tw + pad) + pad
    H = head + rows * (th + lab + pad) + pad
    im = Image.new("RGB", (W, H), PAPER)
    dr = ImageDraw.Draw(im)
    if title:
        dr.text((pad + 2, 4), title, fill=INK, font=font(22))
    f = font(label_px)
    for i, (path, text) in enumerate(zip(files, labels)):
        x = pad + (i % cols) * (tw + pad)
        y = head + pad + (i // cols) * (th + lab + pad)
        try:
            t = Image.open(path).convert("RGB")
        except Exception as e:  # a broken picture must not stop the sheet
            print("skip", path, e)
            continue
        t.thumbnail((tw, th), Image.LANCZOS)
        im.paste(t, (x + (tw - t.width) // 2, y + (th - t.height) // 2))
        dr.text((x + 2, y + th + 2), text[: int(tw / (label_px * 0.52))], fill=INK, font=f)
    os.makedirs(os.path.dirname(out), exist_ok=True)
    im.save(out)
    print("wrote", out, len(files), "pictures", im.size)


def chunks(lst, n):
    for i in range(0, len(lst), n):
        yield lst[i:i + n]


def models(src="art_models", pre="art_models", note=""):
    groups = {}
    for p in sorted(glob.glob(OUT + "/" + src + "/*.png")):
        g, name = os.path.basename(p)[:-4].split("__", 1)
        groups.setdefault(g, []).append((p, name))
    plan = [
        ("_our_animals", ["a_our_animals"], "OURS (Blender scripts): farm animals, babies, the bear"),
        ("_pack_animals", ["b_pack_animals"], "PACK (Quaternius, CC0): the animals ours must match"),
        ("_our_items", ["c_our_items", "c_our_products"], "OURS: hand items, tools, food, fish, shop products"),
        ("_our_props", ["d_our_props"], "OURS: ranch props"),
        ("_our_crops", ["e_our_crops"], "OURS: crops, crop items, soil"),
        ("_our_vehicles", ["f_our_vehicles", "f_our_carkits"], "OURS: trucks, special vehicles, car add-on kits"),
        ("_our_structures_guns", ["g_our_structures", "h_our_guns"], "OURS (made in code): build-menu buildings and guns"),
    ]
    used = set()
    for out, gs, title in plan:
        files, labels = [], []
        for g in gs:
            used.add(g)
            for p, name in groups.get(g, []):
                files.append(p)
                labels.append(name)
        sheet(files, labels, "%s/%s%s.png" % (OUT, pre, out), 7, 250, 250, title + note)
    files, labels = [], []
    for g in sorted(groups):
        if g in used:
            continue
        for p, name in groups[g]:
            files.append(p)
            labels.append(g.replace("p_pack_", "").replace("q_pack_", "")[:14] + ": " + name)
    for i, part in enumerate(chunks(list(zip(files, labels)), 56)):
        sheet([a for a, _ in part], [b for _, b in part], "%s/%s_pack_samples_%d.png" % (OUT, pre, i + 1), 8, 220, 220,
              "PACKS (CC0): Quaternius, KayKit, Tiny Treats, Kenney - a sample for comparison" + note, 13)


def grid_of(pattern, out_stem, title, cols=3, tw=640, th=360, per=12, skip=()):
    files = [p for p in sorted(glob.glob(pattern)) if not any(s in os.path.basename(p) for s in skip)]
    for i, part in enumerate(chunks(files, per)):
        sheet(part, [os.path.basename(p)[:-4] for p in part], "%s/%s_%d.png" % (OUT, out_stem, i + 1), cols, tw, th, title)


def ui():
    grid_of("shots/full/ui1600/ui_*.png", "art_ui_1600", "Menus and panels at 1600x900 (tour --shot ui)")
    grid_of("shots/full/ui1280/*.png", "art_ui_1280", "Menu, play screen and panels at 1280x720 (tours uimenu, uihud, uipanels)")
    grid_of("shots/uihud_1600_*.png", "art_ui_hud", "Play screen with the minimap, loading page, small panels at 1600x900 (tour uihud)")
    grid_of("shots/uimap_*.png", "art_ui_map", "Map screen at its zoom steps, 1600x900 (tour uimap)")


def fronts():
    grid_of(OUT + "/art_fronts/*.png", "art_fronts", "Signs and building fronts from the road")


def cars():
    grid_of(OUT + "/art_cars/*.png", "art_cars", "Cars: from the driver's seat, across the dashboard, from outside", cols=3, tw=560, th=315, per=15)


def extra():
    # pictures of other seats' tours that the audit uses (build menu, admin panel, gun shop, backpack, pens)
    for stem, pat, title in (("build", "shots/feat/build_*.png", "Build menu and built pieces (tour ext_build)"),
                             ("admin", "shots/feat/admin*.png", "Admin panel (tour ext_admin)"),
                             ("guns", "shots/feat/guns_*.png", "Gun shop and guns in the hand (tour ext_combat_guns)"),
                             ("backpack", "shots/uiinv_*.png", "Backpack card and backpack strip (tour uiinv)"),
                             ("pens", "shots/pen_*.png", "Animals in their pens (tour pen_<kind>)")):
        files = sorted(glob.glob(pat))
        for i, part in enumerate(chunks(files, 12)):
            sheet(part, [os.path.basename(p)[:-4] for p in part], "%s/art_extra_%s_%d.png" % (OUT, stem, i + 1), 3, 640, 360, title)


if __name__ == "__main__":
    want = sys.argv[1:] or ["models", "ui", "fronts", "cars", "extra"]
    for w in want:
        {"models": models, "blender": lambda: models("art_models_blender", "art_blender", "  [Blender studio light, not the game]"), "ui": ui, "fronts": fronts, "cars": cars, "extra": extra}[w]()
