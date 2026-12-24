"""Draws the new map's audit findings (shots/full/map_audit_new.json, written by `--newmap --shot mapaudit`)
over the plan's region picture: shots/full/map_audit_new.png. One coloured ring per finding, a legend with the
counts per check and the districts' totals.
Run:  python tools/map_audit_new_draw.py        (from the project folder)
"""
import io
import json
import os
import sys

from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "tools"))
import map_plan_draw  # noqa: E402

COLS = {"plan_roads": (120, 0, 160), "road_missing": (220, 30, 30), "road_grade": (240, 140, 0), "road_covered": (200, 0, 120),
        "ground_over_road": (150, 90, 20), "on_road": (255, 0, 0), "floating": (0, 120, 255), "sunk": (0, 170, 90),
        "door_away": (90, 60, 200), "door_blocked": (40, 40, 40)}


def main():
    plan = json.load(io.open(os.path.join(ROOT, "data", "map_plan.json"), encoding="utf-8"))
    res = json.load(io.open(os.path.join(ROOT, "shots", "full", "map_audit_new.json"), encoding="utf-8"))
    b = plan["bounds"]
    scale = 0.7
    out = os.path.join(ROOT, "shots", "full", "map_audit_new.png")
    img = map_plan_draw.draw(plan, out, b, scale, labels="none", lots=True, title="New map audit: %d findings" % res["total"]).convert("RGB")
    d = ImageDraw.Draw(img)
    counts = {}
    for f in res["findings"]:
        c = COLS.get(f["check"], (0, 0, 0))
        counts[f["check"]] = counts.get(f["check"], 0) + 1
        x, z = (f["pos"][0] - b[0]) * scale, (f["pos"][2] - b[1]) * scale
        d.ellipse((x - 6, z - 6, x + 6, z + 6), outline=c, width=3)
    y = img.height - 30 - 22 * len(COLS)
    for k, c in COLS.items():
        d.ellipse((20, y, 34, y + 14), outline=c, width=3)
        d.text((42, y - 2), "%s: %d" % (k, counts.get(k, 0)), fill=(20, 20, 20), font=map_plan_draw.font(16), stroke_width=2, stroke_fill=(255, 255, 255))
        y += 22
    img.save(out)
    print("[mapaudit] picture", out, counts)


if __name__ == "__main__":
    main()
