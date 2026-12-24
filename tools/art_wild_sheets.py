# Lays a wild animal's picture frames (shots/full/<name>_frames/, from art_src/scripts/animals/<file>.py -- --pics)
# out as the standard proof sheets shots/full/art_<name>_*.png:   python tools/art_wild_sheets.py doe
# Same names as the farm animals' sheets (tools/art_animal_sheets.py) plus the clips only the wild ones have.
import os, sys
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
NAME = sys.argv[1] if len(sys.argv) > 1 else "doe"
SRC = sys.argv[2] if len(sys.argv) > 2 else NAME
FR = os.path.join(ROOT, "shots", "full", NAME + "_frames")
OUT = os.path.join(ROOT, "shots", "full")
INK = (43, 58, 140)


def font(size):
    for p in (os.path.join(ROOT, "assets", "fonts", "patrickhand", "PatrickHand-Regular.ttf"),
              os.path.join(ROOT, "assets", "fonts", "PatrickHand-Regular.ttf"), "C:/Windows/Fonts/arial.ttf"):
        if os.path.exists(p):
            return ImageFont.truetype(p, size)
    return ImageFont.load_default()


def have(*names):
    return all(os.path.exists(os.path.join(FR, n + ".png")) for n in names)


def sheet(name, rows, title, labels=None, scale=1.0):
    rows = [[f for f in row if have(f)] for row in rows]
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
            if labels and i < len(labels):
                d.text((x + 10, y + 6), labels[i], fill=INK, font=font(22))
            i += 1
            x += im.width
        y += max(im.height for im in row)
    p = os.path.join(OUT, name)
    out.save(p)
    print("wrote", p, out.size)


N = NAME
sheet("art_" + N + "_turnaround.png", [["turn_side_l", "turn_q_front", "turn_front"], ["turn_side_r", "turn_q_back", "turn_back"]],
      "New %s - built by script (art_src/scripts/animals/%s.py) - Blender preview" % (N, SRC),
      ["left", "front quarter", "front", "right", "back quarter", "back"], 0.8)
sheet("art_" + N + "_vs_pack.png", [["lineup_side"], ["lineup_q"]], "NEW " + N + " in the middle, between pack animals and a person at their sizes in the game", None, 1.0)
sheet("art_" + N + "_walk_strip.png", [["walk_%d" % i for i in range(8)]], "New " + N + " - Walk, 8 frames of the loop (four-beat walk)", None, 0.5)
sheet("art_" + N + "_gallop_strip.png", [["gallop_%d" % i for i in range(4)], ["gallop_%d" % i for i in range(4, 8)]],
      "New " + N + " - Gallop: hind feet push, flies stretched, forefeet land, legs gather in the air", None, 0.62)
sheet("art_" + N + "_eat_strip.png", [["eat_%d" % i for i in range(4)]], "New " + N + " - Eating: head goes down, bites, comes up", None, 0.75)
sheet("art_" + N + "_alert_strip.png", [["alert_%d" % i for i in range(6)]],
      "New " + N + " - Alert: head high, the ears turn one after the other, a look to the other side", None, 0.62)
sheet("art_" + N + "_details.png", [["head", "turn_top", "far", "far2"], ["rest", "rest_side", "carcass", "carcass_low"]],
      "New " + N + " - head, from above, far away; lying (Rest); carcass (end of Death, eyes closed)",
      ["head", "from above", "far away, through a scope", "far away, from the front", "lying down (Rest)", "Rest from the side", "carcass", "carcass from the side"], 0.8)
sheet("art_" + N + "_death_strip.png", [["death_%d" % i for i in range(5)]], "New " + N + " - Death: goes down on its side, no blood; the last picture is the carcass", None, 0.75)
sheet("art_" + N + "_stalk_strip.png", [["stalk_%d" % i for i in range(6)]], "New " + N + " - Stalk: the creeping walk, head low and level", None, 0.62)
sheet("art_" + N + "_lunge_strip.png", [["lunge_%d" % i for i in range(6)]], "New " + N + " - Attack: sinks back, springs, lands, gathers itself", None, 0.62)
sheet("art_" + N + "_voice_strip.png", [["howl_%d" % i for i in range(3)] + ["bark_%d" % i for i in range(3)]], "New " + N + " - Howl and Bark", None, 0.62)
