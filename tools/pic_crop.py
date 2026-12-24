"""Zoomed before/after crop of one region (for far details): python tools/pic_crop.py A.png B.png x0 y0 x1 y1 out.png [zoom]
Stacks the crop of A above the crop of B, scaled up by zoom (default 2). Test tool only (Pillow)."""
import sys

from PIL import Image


def main() -> None:
    a, b = Image.open(sys.argv[1]).convert("RGB"), Image.open(sys.argv[2]).convert("RGB")
    box = tuple(int(v) for v in sys.argv[3:7])
    z = float(sys.argv[8]) if len(sys.argv) > 8 else 2.0
    ca, cb = a.crop(box), b.crop(box)
    w, h = int(ca.width * z), int(ca.height * z)
    out = Image.new("RGB", (w, h * 2 + 6), (255, 0, 0))
    out.paste(ca.resize((w, h), Image.NEAREST), (0, 0))
    out.paste(cb.resize((w, h), Image.NEAREST), (0, h + 6))
    out.save(sys.argv[7])


if __name__ == "__main__":
    main()
