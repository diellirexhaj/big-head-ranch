"""Dev helper: draws logs/traffic_graph.json (from traffic_probe.gd) to logs/traffic_graph.png."""
import json, sys
from PIL import Image, ImageDraw

d = json.load(open("logs/traffic_graph.json"))
S = 3.0
W = int(900 * S)
img = Image.new("RGB", (W, W), (245, 245, 240))
dr = ImageDraw.Draw(img)


def P(x, z):
    return ((x + 450) * S, (z + 450) * S)


for s in d["segs"]:
    pts = [P(*p) for p in s["pts"]]
    if s["kind"] == 0:
        col = (40, 40, 40) if s["prio"] == 2 else ((70, 90, 160) if s["prio"] == 1 else (150, 110, 60))
        if s["minor"]:
            col = (200, 60, 60)
        dr.line(pts, fill=col, width=2)
        # arrow head at the end
        a, b = pts[-2], pts[-1]
        dr.ellipse([b[0] - 3, b[1] - 3, b[0] + 3, b[1] + 3], fill=col)
    else:
        col = {0: (60, 170, 60), 1: (230, 150, 30), -1: (150, 60, 200), 2: (220, 30, 30)}[s["turn"]]
        dr.line(pts, fill=col, width=1)
for n in d["nodes"]:
    x, y = P(n["x"], n["z"])
    dr.text((x + 6, y - 14), "%d:%d" % (n["id"], n["ins"]), fill=(0, 0, 0))
img.save("logs/traffic_graph.png")
# zoomed crop round the town
x0, y0 = P(60, -150)
x1, y1 = P(350, 150)
img.crop((int(x0), int(y0), int(x1), int(y1))).resize((1740, 1800), Image.LANCZOS).save("logs/traffic_graph_town.png")
print("nodes", len(d["nodes"]), "segs", len(d["segs"]))
for n in d["nodes"]:
    print(n)
short = [(s["id"], round(s["len"], 1), s["from"], s["node"]) for s in d["segs"] if s["kind"] == 0 and s["len"] < 14]
print("short lanes", short)
