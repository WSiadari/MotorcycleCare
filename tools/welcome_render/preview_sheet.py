"""Composites transparent preview renders over the studio colour and builds a labelled contact sheet.

Usage (system Python with Pillow):
    python tools/welcome_render/preview_sheet.py <out.png> <render.png>[=label] ...
"""
import sys

from PIL import Image, ImageDraw, ImageFont

STUDIO = (0xF3, 0xEE, 0xE8)
INK = (0x1E, 0x1A, 0x17)


def flatten(path):
    im = Image.open(path).convert('RGBA')
    bg = Image.new('RGBA', im.size, STUDIO + (255,))
    bg.alpha_composite(im)
    return bg.convert('RGB')


def main():
    out, items = sys.argv[1], sys.argv[2:]
    tiles = []
    for it in items:
        path, _, label = it.partition('=')
        tiles.append((flatten(path), label or path.rsplit('/', 1)[-1]))
    w = max(t.width for t, _ in tiles)
    h = sum(t.height + 34 for t, _ in tiles)
    sheet = Image.new('RGB', (w, h), (0xFC, 0xF8, 0xF4))
    dr = ImageDraw.Draw(sheet)
    try:
        font = ImageFont.truetype('arial.ttf', 18)
    except OSError:
        font = ImageFont.load_default()
    y = 0
    for t, label in tiles:
        dr.text((12, y + 8), label, fill=INK, font=font)
        sheet.paste(t, (0, y + 34))
        y += t.height + 34
    sheet.save(out)


if __name__ == '__main__':
    main()
