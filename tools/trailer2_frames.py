"""Pull single pictures out of a film at given times (or frame numbers) and lay them out on one sheet.

usage: python tools/trailer2_frames.py FILM OUT.png [--width 960] [--cols 2] [--frames] T1 T2 ...
Times are seconds (or frame numbers with --frames, at 30 per second). Used to look closely at a few moments.
"""
import argparse
import os
import subprocess
import sys
import tempfile

import imageio_ffmpeg
from PIL import Image, ImageDraw, ImageFont


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("film")
    ap.add_argument("out")
    ap.add_argument("times", nargs="+", type=float)
    ap.add_argument("--width", type=int, default=960)
    ap.add_argument("--cols", type=int, default=2)
    ap.add_argument("--frames", action="store_true")
    ap.add_argument("--fps", type=float, default=30.0)
    a = ap.parse_args()
    ff = imageio_ffmpeg.get_ffmpeg_exe()
    tmp = tempfile.mkdtemp(prefix="frames_", dir=os.path.dirname(os.path.abspath(a.out)))
    ims = []
    for i, t in enumerate(a.times):
        n = int(round(t)) if a.frames else int(round(t * a.fps))
        path = os.path.join(tmp, "x_%03d.png" % i)
        # exact frame: select by number (slow seek is fine for a few pictures)
        subprocess.run([ff, "-y", "-loglevel", "error", "-i", a.film, "-vf",
                        "select='eq(n\\,%d)',scale=%d:-2:flags=lanczos" % (n, a.width),
                        "-fps_mode", "passthrough", "-frames:v", "1", path], check=True)
        if os.path.exists(path):
            with Image.open(path) as im:
                ims.append((n, im.convert("RGB")))
            os.remove(path)
    os.rmdir(tmp)
    if not ims:
        return 1
    tw, th = ims[0][1].size
    rows = (len(ims) + a.cols - 1) // a.cols
    sheet = Image.new("RGB", (a.cols * (tw + 6) + 6, rows * (th + 28) + 6), (24, 24, 28))
    d = ImageDraw.Draw(sheet)
    try:
        font = ImageFont.truetype("C:/Windows/Fonts/consolab.ttf", 20)
    except OSError:
        font = ImageFont.load_default()
    for k, (n, im) in enumerate(ims):
        x = 6 + (k % a.cols) * (tw + 6)
        y = 6 + (k // a.cols) * (th + 28)
        sheet.paste(im, (x, y + 24))
        d.text((x + 2, y + 2), "%.2fs  f%d" % (n / a.fps, n), fill=(255, 230, 150), font=font)
    sheet.save(a.out)
    print("wrote", a.out)
    return 0


if __name__ == "__main__":
    sys.exit(main())
