# One picture of several models side by side at their game heights (ours and the pack's), to judge them together.
#   blender -b --factory-startup -P tools/art_pack_lineup.py -- out.png name:height name:height ...
#   (a name ending in .glb is a path under the project, else a pack animal in assets/models/toon/animals/)
import bpy, os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "art_src", "scripts", "animals"))
import quadlib as Q
import birdlib as B

args = sys.argv[sys.argv.index("--") + 1:]
out = os.path.abspath(args[0])
items = [(a.rsplit(":", 1)[0], float(a.rsplit(":", 1)[1])) for a in args[1:]]
bpy.ops.wm.read_factory_settings(use_empty=True)
cam = Q.studio()
gap = 0.25
lengths = [max(0.5, h * 1.25) for (_, h) in items]
total = sum(lengths) + gap * (len(items) - 1)
y = -total * 0.5
for (nm, h), L in zip(items, lengths):
    B._import_lineup(nm, h, y + L * 0.5)
    y += L + gap
bpy.context.view_layer.update()
hmax = max(h for (_, h) in items)
d = max(total * 2.6, hmax * 5.0)
Q.shoot(cam, out.replace(".png", "_side.png"), (0.0, 0.0, hmax * 0.5), (1, 0, 0.06), d, (1800, 640))
Q.shoot(cam, out.replace(".png", "_q.png"), (0.0, 0.0, hmax * 0.45), (1, -0.5, 0.28), d * 1.03, (1800, 700))
print("[lineup] wrote", out)
