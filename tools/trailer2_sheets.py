"""Contact sheets of a film: one small picture every N frames, time printed on each.

usage: python tools/trailer2_sheets.py FILM.mp4 OUT_PREFIX [--every 15] [--cols 5] [--rows 6] [--width 384]
          [--start-frame 0] [--end-frame -1] [--cuts cuts.json]
Writes OUT_PREFIX_01.png, OUT_PREFIX_02.png, ... (frames are pulled with the ffmpeg of the imageio-ffmpeg package).
With --cuts (the edit list written by trailer2_edit.py) every picture also shows the shot it belongs to.
"""
import argparse
import json
import os
import subprocess
import sys
import tempfile

import imageio_ffmpeg
from PIL import Image, ImageDraw, ImageFont


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("film")
    ap.add_argument("out_prefix")
    ap.add_argument("--every", type=int, default=15)
    ap.add_argument("--cols", type=int, default=5)
    ap.add_argument("--rows", type=int, default=6)
    ap.add_argument("--width", type=int, default=384)
    ap.add_argument("--fps", type=float, default=30.0)
    ap.add_argument("--start-frame", type=int, default=0)
    ap.add_argument("--end-frame", type=int, default=-1)
    ap.add_argument("--cuts", default="")
    a = ap.parse_args()
    ff = imageio_ffmpeg.get_ffmpeg_exe()
    shots = []
    if a.cuts:
        with open(a.cuts, encoding="utf-8") as f:
            shots = json.load(f)["shots"]
    tmp = tempfile.mkdtemp(prefix="sheet_", dir=os.path.dirname(os.path.abspath(a.out_prefix)))
    sel = "gte(n\\,%d)*not(mod(n-%d\\,%d))" % (a.start_frame, a.start_frame, a.every)
    if a.end_frame >= 0:
        sel += "*lte(n\\,%d)" % a.end_frame
    subprocess.run([ff, "-y", "-loglevel", "error", "-i", a.film, "-vf",
                    "select='%s',scale=%d:-2:flags=lanczos" % (sel, a.width),
                    "-fps_mode", "passthrough", os.path.join(tmp, "f_%06d.png")], check=True)
    files = sorted(os.listdir(tmp))
    # frame_pts numbers are in the stream time base; turn them back into frame numbers in order
    frames = []
    for i, fn in enumerate(files):
        frames.append((a.start_frame + i * a.every, os.path.join(tmp, fn)))
    if not frames:
        print("no frames")
        return 1
    with Image.open(frames[0][1]) as first:
        tw, th = first.size
    per = a.cols * a.rows
    try:
        font = ImageFont.truetype("C:/Windows/Fonts/consolab.ttf", 17)
    except OSError:
        font = ImageFont.load_default()
    pages = 0
    for p0 in range(0, len(frames), per):
        page = frames[p0:p0 + per]
        sheet = Image.new("RGB", (a.cols * (tw + 6) + 6, a.rows * (th + 28) + 6), (24, 24, 28))
        d = ImageDraw.Draw(sheet)
        for k, (n, path) in enumerate(page):
            im = Image.open(path).convert("RGB")
            x = 6 + (k % a.cols) * (tw + 6)
            y = 6 + (k // a.cols) * (th + 28)
            sheet.paste(im, (x, y + 22))
            label = "%6.2fs  f%d" % (n / a.fps, n)
            for s in shots:
                if s["film_start"] <= n < s["film_end"]:
                    label += "  " + s["name"]
                    break
            d.text((x + 2, y + 2), label, fill=(255, 230, 150), font=font)
            im.close()
        pages += 1
        out = "%s_%02d.png" % (a.out_prefix, pages)
        sheet.save(out)
        print("wrote", out, "frames", page[0][0], "-", page[-1][0])
    for fn in files:
        os.remove(os.path.join(tmp, fn))
    os.rmdir(tmp)
    return 0


if __name__ == "__main__":
    sys.exit(main())
