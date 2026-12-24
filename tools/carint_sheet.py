"""Contact sheets for the car interior pictures (carint seat).

    python tools/carint_sheet.py <out.png> <columns> <tile width> <picture> [<picture> ...]

Every picture is scaled to the tile width, its file name is written in the corner.
"""
import sys, os
from PIL import Image, ImageDraw


def main():
    out, cols, tw = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])
    files = [f for f in sys.argv[4:] if os.path.exists(f)]
    if not files:
        print('no pictures')
        return
    tiles = []
    for f in files:
        im = Image.open(f).convert('RGB')
        th = int(im.height * tw / im.width)
        im = im.resize((tw, th), Image.LANCZOS)
        d = ImageDraw.Draw(im)
        name = os.path.splitext(os.path.basename(f))[0]
        d.rectangle([0, 0, 8 + 7 * len(name), 16], fill=(20, 20, 30))
        d.text((4, 2), name, fill=(255, 240, 200))
        tiles.append(im)
    th = max(t.height for t in tiles)
    rows = (len(tiles) + cols - 1) // cols
    sheet = Image.new('RGB', (cols * tw, rows * th), (30, 30, 36))
    for i, t in enumerate(tiles):
        sheet.paste(t, ((i % cols) * tw, (i // cols) * th))
    os.makedirs(os.path.dirname(os.path.abspath(out)), exist_ok=True)
    sheet.save(out)
    print('wrote', out, sheet.size)


main()
