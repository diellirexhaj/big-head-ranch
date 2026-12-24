# Sign fonts for the fronts kit: copies of the game's OFL / Apache fonts with every overlapping or
# self-crossing outline merged (fontTools + skia-pathops), so Godot's TextMesh can fill every letter
# ("Convex decomposing failed" came from such glyphs, e.g. a digit of Fredoka Bold).
#   python tools/sign_fonts.py      -> assets/fonts/signs/*.ttf (+ the licence next to them), prints the glyphs fixed
# The fonts get their own family name ("BHR Sign ...") as the OFL asks of changed fonts.
import os, shutil
from fontTools.ttLib import TTFont
from fontTools.ttLib.removeOverlaps import removeOverlaps
from fontTools.pens.recordingPen import DecomposingRecordingPen
import pathops

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "fonts", "signs")
FONTS = [
    ("fredoka/Fredoka-Bold-Static.ttf", "BHR Sign Bold", "fredoka/OFL.txt"),
    ("patrickhand/PatrickHand-Regular.ttf", "BHR Sign Hand", "patrickhand/OFL.txt"),
    ("mountainsofchristmas/MountainsofChristmas-Bold.ttf", "BHR Sign Festive", "mountainsofchristmas/LICENSE.txt"),
    ("nunito/Nunito-ExtraBold-Static.ttf", "BHR Sign Body", "nunito/OFL.txt"),
]
CHARS = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789&'.,-!?:/+()#$%@\"*"


def outline(font, gname):
    gs = font.getGlyphSet()
    pen = DecomposingRecordingPen(gs)
    gs[gname].draw(pen)
    path = pathops.Path()
    pp = path.getPen()
    for op, args in pen.value:
        getattr(pp, op)(*args)
    return path


os.makedirs(OUT, exist_ok=True)
for rel, family, lic in FONTS:
    src = os.path.join(ROOT, "assets", "fonts", rel)
    f = TTFont(src)
    cmap = f.getBestCmap()
    bad = []
    for ch in CHARS:
        g = cmap.get(ord(ch))
        if g is None:
            continue
        p = outline(f, g)
        q = pathops.Path(p)
        q.simplify()
        if p != q and abs(p.area - q.area) > 1e-3 or len(list(p.contours)) != len(list(q.contours)):
            bad.append(ch)
    removeOverlaps(f)
    style = "Regular"
    for rec in f["name"].names:
        if rec.nameID in (1, 16):
            rec.string = family
        elif rec.nameID == 4:
            rec.string = family
        elif rec.nameID == 6:
            rec.string = family.replace(" ", "") + "-" + style
    name = family.replace(" ", "") + ".ttf"
    f.save(os.path.join(OUT, name))
    shutil.copyfile(os.path.join(ROOT, "assets", "fonts", lic), os.path.join(OUT, family.replace(" ", "") + "_" + os.path.basename(lic)))
    print("%-20s from %-45s overlapping glyphs merged: %s" % (name, rel, "".join(bad) or "-"))
