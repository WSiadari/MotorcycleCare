"""Compares the guide mascot's face as the app draws it with the original drawing.

Reads the face renders of test/welcome_mascot_test.dart (test/goldens/mascot/face_*_x1.png and _x3.png:
the original face image, and the face features the app paints on the blank-face body for each mood),
and writes .review/mascot_face_compare.png: original and 'greet' side by side at 1x and 3x (64 dp), the
face enlarged, their difference x4 with the PSNR over the face, and the five expressions.

Usage (after `flutter test test/welcome_mascot_test.dart --update-goldens`):
    python tools/welcome_render/mascot_compare.py
"""
import json
import os

import numpy as np
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
GOLDENS = os.path.join(ROOT, 'test', 'goldens', 'mascot')
OUT = os.path.join(ROOT, '.review', 'mascot_face_compare.png')
MOODS = ['greet', 'worried', 'thinking', 'happy', 'wow']


def load(name):
    return np.asarray(Image.open(os.path.join(GOLDENS, name)).convert('RGB'), dtype=np.float32)


def face_box(shape):
    """Face features' extent (eyes, mouth, cheeks) from mascot.json, with a margin, in pixels."""
    with open(os.path.join(ROOT, 'assets', 'welcome', 'mascot', 'mascot.json'), encoding='utf-8') as f:
        face = json.load(f)['face']
    pts = [p for e in face['eyes'] for p in e['outline']] + face['mouth']['outline'] + \
          [p for c in face['cheeks'] for p in c['outline']]
    xs, ys = [p[0] for p in pts], [p[1] for p in pts]
    h, w = shape[:2]
    m = 0.03
    return (int((min(xs) - m) * w), int((min(ys) - m) * h), int(np.ceil((max(xs) + m) * w)),
            int(np.ceil((max(ys) + m) * h)))


def psnr(a, b):
    mse = np.mean((a / 255 - b / 255) ** 2)
    return 99.0 if mse == 0 else 10 * np.log10(1 / mse)


def main():
    font = ImageFont.truetype(os.path.join(ROOT, 'assets', 'fonts', 'PlusJakartaSans-Medium.ttf'), 14)
    ink = (30, 26, 23)
    rows = []
    report = {}
    for scale in (1, 3):
        a, b = load(f'face_original_x{scale}.png'), load(f'face_greet_x{scale}.png')
        x0, y0, x1, y1 = face_box(a.shape)
        p = psnr(a[y0:y1, x0:x1], b[y0:y1, x0:x1])
        report[f'{scale}x'] = round(float(p), 2)
        diff = np.clip(np.abs(a - b) * 4, 0, 255).astype(np.uint8)
        k = 4 if scale == 1 else 2  # enlarged face
        crop = lambda im: Image.fromarray(im[y0:y1, x0:x1].astype(np.uint8)).resize(((x1 - x0) * k, (y1 - y0) * k),
                                                                                    Image.NEAREST)
        rows.append([
            (f'original face, {scale}x (64 dp)', Image.fromarray(a.astype(np.uint8))),
            (f'greet drawn by the app, {scale}x', Image.fromarray(b.astype(np.uint8))),
            (f'original, face x{k}', crop(a)),
            (f'app, face x{k}', crop(b)),
            (f'difference x4 (face PSNR {p:.1f} dB)', Image.fromarray(diff[y0:y1, x0:x1]).resize(((x1 - x0) * k, (y1 - y0) * k),
                                                                                               Image.NEAREST)),
        ])
    rows.append([(m, Image.open(os.path.join(GOLDENS, f'face_{m}_x3.png')).convert('RGB')) for m in MOODS])
    pad, label = 16, 22
    measure = ImageDraw.Draw(Image.new('RGB', (1, 1)))
    col = lambda title, im: max(im.width, int(measure.textlength(title, font=font)) + 4)
    widths = [sum(col(t, im) for t, im in r) + pad * (len(r) + 1) for r in rows]
    heights = [max(im.height for _, im in r) + label + pad for r in rows]
    sheet = Image.new('RGB', (max(widths), sum(heights) + pad), (255, 255, 255))
    d = ImageDraw.Draw(sheet)
    y = pad
    for r, h in zip(rows, heights):
        x = pad
        for title, im in r:
            d.text((x, y), title, fill=ink, font=font)
            sheet.paste(im, (x, y + label))
            x += col(title, im) + pad
        y += h
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    sheet.save(OUT)
    print(json.dumps({'facePsnrDb': report, 'sheet': os.path.relpath(OUT, ROOT).replace('\\', '/')}))


if __name__ == '__main__':
    main()
