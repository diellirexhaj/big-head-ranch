"""Before/after picture pairs: mean pixel difference + a side-by-side sheet with a difference map.

Usage: python tools/pic_diff.py <dir_a> <tag_a> <dir_b> <tag_b> <out_dir>
Compares lk_<tag_a>_<spot>.png with lk_<tag_b>_<spot>.png for every spot found in dir_a.
Prints one line per spot: mean absolute difference (0-255, all channels), share of pixels that changed
by more than 24 levels, and writes <out_dir>/pair_<spot>.png (before | after on top; below: difference x4 | changed pixels in red).
Test tool only (Pillow, free/open).
"""
import os
import sys

from PIL import Image, ImageChops, ImageOps


def main() -> None:
    da, ta, db, tb, out = sys.argv[1:6]
    os.makedirs(out, exist_ok=True)
    pre = "lk_%s_" % ta
    for fn in sorted(os.listdir(da)):
        if not fn.startswith(pre) or not fn.endswith(".png"):
            continue
        spot = fn[len(pre):-4]
        fb = os.path.join(db, "lk_%s_%s.png" % (tb, spot))
        if not os.path.exists(fb):
            continue
        a = Image.open(os.path.join(da, fn)).convert("RGB")
        b = Image.open(fb).convert("RGB")
        d = ImageChops.difference(a, b)
        px = list(d.getdata())
        n = len(px)
        tot = sum(p[0] + p[1] + p[2] for p in px)
        big = sum(1 for p in px if max(p) > 24)
        print("%-16s mean diff %.2f / 255, pixels changed > 24 levels: %.2f %%" % (spot, tot / (3.0 * n), 100.0 * big / n))
        w, h = a.size
        sheet = Image.new("RGB", (w * 2, h * 2), (0, 0, 0))
        sheet.paste(a, (0, 0))
        sheet.paste(b, (w, 0))
        amp = d.point(lambda v: min(255, v * 4))
        sheet.paste(ImageOps.grayscale(amp).convert("RGB"), (0, h))
        mask = ImageOps.grayscale(d).point(lambda v: 255 if v > 24 else 0)
        sheet.paste(Image.composite(Image.new("RGB", (w, h), (255, 40, 40)), ImageOps.grayscale(b).convert("RGB"), mask), (w, h))
        sheet = sheet.resize((w, h))
        sheet.save(os.path.join(out, "pair_%s.png" % spot))


if __name__ == "__main__":
    main()
