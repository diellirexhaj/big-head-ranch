# Lays an animal's picture frames (shots/full/<name>_frames/, from art_src/scripts/animals/<name>.py -- --pics)
# out as the standard proof sheets shots/full/art_<name>_*.png:   python tools/art_animal_sheets.py goat
import os, sys
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
NAME = sys.argv[1] if len(sys.argv) > 1 else "goat"
FR = os.path.join(ROOT, "shots", "full", NAME + "_frames")
OUT = os.path.join(ROOT, "shots", "full")
INK = (43, 58, 140)


def font(size):
    for p in (os.path.join(ROOT, "assets", "fonts", "PatrickHand-Regular.ttf"), "C:/Windows/Fonts/arial.ttf"):
        if os.path.exists(p):
            return ImageFont.truetype(p, size)
    return ImageFont.load_default()


def sheet(name, rows, title, labels=None, scale=1.0):
    missing = [f for row in rows for f in row if not os.path.exists(os.path.join(FR, f + ".png"))]
    if missing:                                   # an animal without these frames (a bird has no trot): no sheet
        print("skipped", name, "(no frame %s)" % missing[0])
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


sheet("art_" + NAME + "_turnaround.png", [["turn_side_l", "turn_q_front", "turn_front"], ["turn_side_r", "turn_q_back", "turn_back"]],
      "New %s - built by script (art_src/scripts/animals/%s.py) - Blender preview" % (NAME, NAME),
      ["left", "front quarter", "front", "right", "back quarter", "back"], 0.8)
sheet("art_" + NAME + "_walk_strip.png", [["walk_%d" % i for i in range(8)]], "New " + NAME + " - walk, 8 frames of the 24-frame loop (four-beat walk)", None, 0.5)
GAIT = os.path.join(FR, "gait.txt")            # birds run instead of trotting (birdlib writes gait.txt)
GN = open(GAIT).read().strip() if os.path.exists(GAIT) else "trot"
sheet("art_" + NAME + "_trot_strip.png", [["trot_%d" % i for i in range(6)]], "New " + NAME + " - " + GN + " (the Gallop clip), 6 frames of the loop", None, 0.6)
sheet("art_" + NAME + "_eat_strip.png", [["eat_%d" % i for i in range(4)]], "New " + NAME + " - eating: head goes down, grazes, comes up", None, 0.75)
sheet("art_" + NAME + "_details.png", [["head", "turn_top"], ["rest", "carcass"]], "New " + NAME + " - head, top view, lying down, carcass", ["head", "from above", "lying down (Rest)", "carcass (after Death)"], 0.8)
# who stands in the comparison row: lineup.txt (written with the frames) or the goat's default
LINE = os.path.join(FR, "lineup.txt")
TITLE = open(LINE).read().strip() if os.path.exists(LINE) else "Pack animal (Quaternius)  -  NEW " + NAME + "  -  pack animal (Quaternius), at their sizes in the game"
sheet("art_" + NAME + "_vs_pack.png", [["lineup_side"], ["lineup_q"]], TITLE, None, 1.0)
# colour sets on the same model: coat_<i>.png + coats.txt (names, base first)
COATS = os.path.join(FR, "coats.txt")
if os.path.exists(COATS):
    names = [l.strip() for l in open(COATS).read().splitlines() if l.strip()]
    sheet("art_" + NAME + "_coats.png", [["coat_%d" % i for i in range(len(names))]],
          "New " + NAME + " - coats: the same model, recoloured by material name", names, 0.9)
# a fleece animal: full and shorn
if os.path.exists(os.path.join(FR, "shorn.png")):
    sheet("art_" + NAME + "_shorn.png", [["turn_q_front", "shorn", "shorn_side"]], "New " + NAME + " - in full fleece, and shorn (the Fleece mesh hidden)",
          ["fleece", "shorn", "shorn, side"], 0.8)
