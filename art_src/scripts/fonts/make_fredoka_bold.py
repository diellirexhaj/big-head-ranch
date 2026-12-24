"""Makes a static Fredoka SemiBold/Bold from the OFL variable font, with overlapping
contours merged, so Godot can draw clean thick outlines around button text."""
import sys
from fontTools.ttLib import TTFont
from fontTools.varLib.instancer import instantiateVariableFont, OverlapMode

src, dst, wght = sys.argv[1], sys.argv[2], float(sys.argv[3])
f = TTFont(src)
inst = instantiateVariableFont(f, {"wght": wght, "wdth": 100}, overlap=OverlapMode.REMOVE)
inst.save(dst)
print("saved", dst)
