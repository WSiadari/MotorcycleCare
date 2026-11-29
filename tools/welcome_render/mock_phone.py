"""Places figure renders into a phone-sized mock of the welcome layout (1 px = 1 dp) so that poses and
lookdev can be judged at the size they ship at. QA helper only; the real layout is the Flutter screen.

Usage (system Python with Pillow):
    python tools/welcome_render/mock_phone.py <out.png> <overscan> <render.png>[=label] ...
"""
import sys

from PIL import Image, ImageDraw, ImageFont

W, H = 360, 780          # OPPO CPH1823 in dp
BG, STUDIO, INK, MUTED, LINE = (0xFC, 0xF8, 0xF4), (0xF3, 0xEE, 0xE8), (0x1E, 0x1A, 0x17), (0x6F, 0x68, 0x62), (0xEF, 0xE6, 0xDC)
TOP = 24 + 48            # status bar + header
ZONE_H = max(380, min(round(H * 0.54), 520))
ODO_H = 64
RAIL_H = 36
BIKE_FRAC = 0.80         # bike width / figure box width (studio.FIGURE['width_frac'])
BIKE_MARGIN = 60         # bike width = W - 60 dp


def mock(render, overscan, label):
    im = Image.new('RGB', (W, H), BG)
    dr = ImageDraw.Draw(im)
    dr.rectangle([0, TOP, W, TOP + ZONE_H], fill=STUDIO)
    box_w = (W - BIKE_MARGIN) / BIKE_FRAC
    box_h = box_w / 1.62
    cy = TOP + RAIL_H + (ZONE_H - ODO_H - 2 * RAIL_H) / 2
    dr.line([0, TOP + RAIL_H, W, TOP + RAIL_H], fill=LINE)
    dr.line([0, TOP + ZONE_H - ODO_H - RAIL_H, W, TOP + ZONE_H - ODO_H - RAIL_H], fill=LINE)
    fig = Image.open(render).convert('RGBA')
    fw = round(box_w * overscan)
    fig = fig.resize((fw, round(fw * fig.height / fig.width)), Image.LANCZOS)
    layer = Image.new('RGBA', (W, H), (0, 0, 0, 0))
    layer.paste(fig, (round(W / 2 - fig.width / 2), round(cy - fig.height / 2)), fig)
    zone = Image.new('L', (W, H), 0)
    ImageDraw.Draw(zone).rectangle([0, TOP, W, TOP + ZONE_H], fill=255)
    im.paste(layer, (0, 0), Image.composite(layer.split()[3], Image.new('L', (W, H), 0), zone))
    dr.line([0, TOP, W, TOP], fill=LINE)
    dr.line([0, TOP + ZONE_H, W, TOP + ZONE_H], fill=LINE)
    try:
        f = ImageFont.truetype('arialbd.ttf', 15)
        f2 = ImageFont.truetype('arial.ttf', 11)
        f3 = ImageFont.truetype('arialbd.ttf', 30)
    except OSError:
        f = f2 = f3 = ImageFont.load_default()
    dr.text((16, 38), 'MotorcycleCare', fill=INK, font=f)
    dr.text((250, 40), 'DEMO · SAMPLE DATA', fill=MUTED, font=f2)
    oy = TOP + ZONE_H - ODO_H + 10
    dr.text((16, oy), '1 2 7 5 0  km', fill=INK, font=f)
    dr.line([16, oy + 40, W - 16, oy + 40], fill=INK)
    dr.text((16, TOP + ZONE_H + 40), 'Every kilometre,\naccounted for.', fill=INK, font=f3)
    dr.text((8, H - 16), label, fill=MUTED, font=f2)
    return im


def main():
    out, overscan, items = sys.argv[1], float(sys.argv[2]), sys.argv[3:]
    tiles = []
    for it in items:
        path, _, label = it.partition('=')
        tiles.append(mock(path, overscan, label or path))
    sheet = Image.new('RGB', (W * len(tiles) + 12 * (len(tiles) - 1), H), (255, 255, 255))
    for i, t in enumerate(tiles):
        sheet.paste(t, (i * (W + 12), 0))
    sheet.save(out)


if __name__ == '__main__':
    main()
