"""Prepares the MotorcycleCare guide mascot for the welcome screen.

Source (never modified): design_source/mascot/mascot_base.png, RGBA. Steps:
  1. alpha: keep the helmet silhouette (largest connected component, dilated a few pixels so the
     anti-aliased edge stays), clear the faint haze around it, crop to the silhouette plus 4 %;
  2. colour: move the orange of the helmet to the brand accent family (#E2622B), keeping its shading;
     greys, the white face and the visor are not touched;
  3. face: measure the eyes, eye highlights, mouth, tongue and cheeks (outlines sampled around their
     centres, colours) into mascot.json, and paint them out of a copy (smooth fill from the surrounding
     skin) for the blank-face body; the app paints the features back with any expression. Also measured:
     the face opening of the helmet (its outline) and the visor (glass and rim colours, the line of its
     lower edge), from which the app draws the visor coming down over the eyes;
  4. export mascot_body.webp (blank face) and mascot_default.webp (original face) for a 64 dp display, like
     the figure assets: main file = 2.0x pixels, 3.0x/ = 3.0x pixels; plus the colour review sheet
     (.review/mascot_color.png) and an alpha check (design_source/renders/mascot/).

The face drawn by the app is compared with the original by mascot_compare.py (after the face goldens of
test/welcome_mascot_face_test.dart are rendered).

Usage: python tools/welcome_render/mascot_prepare.py
"""
import argparse
import colorsys
import hashlib
import io
import json
import math
import os
import shutil
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy import ndimage

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
SRC = os.path.join(ROOT, 'design_source', 'mascot', 'mascot_base.png')
OUT = os.path.join(ROOT, 'assets', 'welcome', 'mascot')
REVIEW = os.path.join(ROOT, '.review')
WORK = os.path.join(ROOT, 'design_source', 'renders', 'mascot')

DISPLAY_DP = 64
ACCENT = (0xE2, 0x62, 0x2B)
CTA = (0xB8, 0x4A, 0x1A)
STUDIO = (0xF3, 0xEE, 0xE8)
PAGE = (0xFC, 0xF8, 0xF4)
MAX_BYTES = 60 * 1024


def sha256(path):
    with open(path, 'rb') as f:
        return hashlib.sha256(f.read()).hexdigest()


# ---------------------------------------------------------------------------------------------- colour
def rgb_to_hsv(rgb):
    """rgb in 0..1, shape (..., 3) -> h (0..1), s, v."""
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    mx = rgb.max(-1)
    mn = rgb.min(-1)
    d = mx - mn
    h = np.zeros_like(mx)
    nz = d > 1e-9
    rc = np.where(nz, (mx - r) / np.where(nz, d, 1), 0)
    gc = np.where(nz, (mx - g) / np.where(nz, d, 1), 0)
    bc = np.where(nz, (mx - b) / np.where(nz, d, 1), 0)
    h = np.where(r == mx, bc - gc, np.where(g == mx, 2.0 + rc - bc, 4.0 + gc - rc))
    h = np.where(nz, (h / 6.0) % 1.0, 0)
    s = np.where(mx > 1e-9, d / np.where(mx > 1e-9, mx, 1), 0)
    return h, s, mx


def hsv_to_rgb(h, s, v):
    i = np.floor(h * 6).astype(int) % 6
    f = h * 6 - np.floor(h * 6)
    p = v * (1 - s)
    q = v * (1 - s * f)
    t = v * (1 - s * (1 - f))
    r = np.choose(i, [v, q, p, p, t, v])
    g = np.choose(i, [t, v, v, q, p, p])
    b = np.choose(i, [p, p, t, v, v, q])
    return np.stack([r, g, b], -1)


def smooth(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0, 1)
    return t * t * (3 - 2 * t)


# ---------------------------------------------------------------------------------------------- steps
def clean_alpha(img):
    """Silhouette = largest component of alpha > 128, holes filled, dilated 6 px; alpha outside is cleared,
    and so is alpha below 3/255 anywhere (invisible, but it would stretch the crop and read as haze when
    scaled)."""
    a = img[..., 3]
    lab, n = ndimage.label(a > 128)
    sizes = ndimage.sum(np.ones_like(a), lab, range(1, n + 1))
    keep = lab == (1 + int(np.argmax(sizes)))
    keep = ndimage.binary_fill_holes(keep)
    zone = ndimage.binary_dilation(keep, structure=np.ones((3, 3)), iterations=6) & (a >= 3)
    out = img.copy()
    out[..., 3] = np.where(zone, a, 0)
    haze = int(((a > 0) & ~zone).sum())
    return out, keep, haze


def crop(img, pad=0.04):
    ys, xs = np.where(img[..., 3] > 0)
    x0, x1, y0, y1 = xs.min(), xs.max() + 1, ys.min(), ys.max() + 1
    p = int(round(pad * max(x1 - x0, y1 - y0)))
    x0, y0 = max(0, x0 - p), max(0, y0 - p)
    x1, y1 = min(img.shape[1], x1 + p), min(img.shape[0], y1 + p)
    return img[y0:y1, x0:x1].copy(), (x0, y0)


def orange_weight(h, s, v):
    hd = h * 360
    return smooth(20, 25, hd) * (1 - smooth(44, 50, hd)) * smooth(0.40, 0.60, s) * smooth(0.30, 0.45, v)


def recolor(img):
    rgb = img[..., :3] / 255.0
    h, s, v = rgb_to_hsv(rgb)
    w = orange_weight(h, s, v) * (img[..., 3] > 0)
    core = w > 0.9
    mh, ms, mv = np.median(h[core]), np.median(s[core]), np.median(v[core])
    th, ts, tv = colorsys.rgb_to_hsv(*(c / 255 for c in ACCENT))
    nh = (h + (th - mh)) % 1.0
    ns = np.clip(s * (ts / ms), 0, 1)
    nv = np.clip(v * (tv / mv), 0, 1)
    new = hsv_to_rgb(nh, ns, nv)
    out = img.copy()
    out[..., :3] = np.clip((rgb * (1 - w[..., None]) + new * w[..., None]) * 255, 0, 255)
    return out, {'from': [float(mh * 360), float(ms), float(mv)], 'to': [th * 360, ts, tv], 'pixels': int(core.sum())}


def features(img):
    """Masks of the face features (full resolution of the cropped image)."""
    rgb = img[..., :3] / 255.0
    h, s, v = rgb_to_hsv(rgb)
    hd = h * 360
    opaque = img[..., 3] > 200
    skin = opaque & (s < 0.12) & (v > 0.86)
    lab, n = ndimage.label(skin)
    sizes = ndimage.sum(np.ones(skin.shape), lab, range(1, n + 1))
    face = ndimage.binary_fill_holes(lab == 1 + int(np.argmax(sizes)))
    navy = face & (hd > 195) & (hd < 250) & (s > 0.2) & (v < 0.55)
    lab, n = ndimage.label(navy)
    sizes = ndimage.sum(np.ones(navy.shape), lab, range(1, n + 1))
    eyes = [ndimage.binary_fill_holes(lab == 1 + int(i)) for i in np.argsort(sizes)[::-1][:2]]
    eyes.sort(key=lambda m: np.where(m)[1].mean())
    lights = [e & ~navy for e in eyes]
    red = face & ((hd < 24) | (hd > 345)) & (s > 0.33) & (v > 0.35)
    lab, n = ndimage.label(red)
    sizes = ndimage.sum(np.ones(red.shape), lab, range(1, n + 1))
    mouth = ndimage.binary_fill_holes(lab == 1 + int(np.argmax(sizes)))
    tongue = mouth & (v > 0.85)
    tongue = ndimage.binary_opening(tongue, iterations=1)
    pink = face & ((hd < 30) | (hd > 345)) & (s > 0.10) & (s < 0.42) & (v > 0.85) & ~ndimage.binary_dilation(mouth, iterations=4)
    lab, n = ndimage.label(pink)
    sizes = ndimage.sum(np.ones(pink.shape), lab, range(1, n + 1))
    cheeks = [ndimage.binary_fill_holes(lab == 1 + int(i)) for i in np.argsort(sizes)[::-1][:2]]
    cheeks.sort(key=lambda m: np.where(m)[1].mean())
    return {'face': face, 'eyes': eyes, 'lights': lights, 'mouth': mouth, 'tongue': tongue, 'cheeks': cheeks}


def opening_and_visor(img, face):
    """The helmet's face opening (the skin area without the visor's light rim, which touches it) and the
    visor glass (the largest cool, light, low-saturation area outside the face)."""
    core = ndimage.binary_opening(face, structure=np.ones((3, 3)), iterations=12)
    lab, n = ndimage.label(core)
    sizes = ndimage.sum(np.ones(core.shape), lab, range(1, n + 1))
    opening = ndimage.binary_fill_holes(lab == 1 + int(np.argmax(sizes)))
    opening = ndimage.binary_dilation(opening, iterations=12) & face
    rim = face & ~opening
    h, s, v = rgb_to_hsv(img[..., :3] / 255.0)
    hd = h * 360
    glass = (img[..., 3] > 200) & (hd > 200) & (hd < 280) & (s > 0.03) & (s < 0.30) & (v > 0.55) & ~face
    lab, n = ndimage.label(glass)
    sizes = ndimage.sum(np.ones(glass.shape), lab, range(1, n + 1))
    visor = lab == 1 + int(np.argmax(sizes))
    return opening, visor, rim


def visor_edge(visor, opening):
    """Straight line through the lowest visor pixel of each column above the face opening: two points at
    the opening's left and right ends."""
    oy, ox = np.where(opening)
    cy = int(oy.mean())
    pts = []
    for x in range(ox.min() + 20, ox.max() - 20, 2):
        col = np.where(visor[:cy, x])[0]
        if len(col):
            pts.append((x, col.max()))
    pts = np.array(pts, float)
    k, b = np.polyfit(pts[:, 0], pts[:, 1], 1)
    return (ox.min(), k * ox.min() + b), (ox.max(), k * ox.max() + b)


def outline(mask, n=72):
    """Outline of a star-shaped blob: furthest mask pixel along n rays from its centroid (sub-pixel by
    bilinear sampling of a slightly blurred mask at the 0.5 level)."""
    ys, xs = np.where(mask)
    cx, cy = xs.mean(), ys.mean()
    soft = ndimage.gaussian_filter(mask.astype(float), 0.7)
    pts = []
    rmax = math.hypot(xs.max() - xs.min(), ys.max() - ys.min())
    for k in range(n):
        a = 2 * math.pi * k / n
        dx, dy = math.cos(a), math.sin(a)
        r = 0.0
        last = 1.0
        step = 0.25
        rr = 0.0
        while rr < rmax:
            x, y = cx + dx * rr, cy + dy * rr
            val = ndimage.map_coordinates(soft, [[y], [x]], order=1)[0]
            if val < 0.5 <= last:
                r = rr - step * (0.5 - val) / max(1e-6, last - val)
            last = val
            rr += step
        pts.append((cx + dx * r, cy + dy * r))
    return (cx, cy), pts


def mean_color(img, mask, erode=2):
    m = ndimage.binary_erosion(mask, iterations=erode) if erode and mask.sum() > 50 else mask
    c = img[..., :3][m].mean(0)
    return [int(round(x)) for x in c]


def inpaint(img, mask, iters=4000, seed=7):
    """Fills [mask] with a smooth (harmonic) continuation of the surrounding colours, then adds grain with the
    strength of the skin's own fine noise, so the filled areas do not read as flatter patches."""
    out = img.astype(float).copy()
    ys, xs = np.where(mask)
    y0, y1, x0, x1 = max(0, ys.min() - 2), ys.max() + 3, max(0, xs.min() - 2), xs.max() + 3
    sub = out[y0:y1, x0:x1, :3]
    m = mask[y0:y1, x0:x1]
    # start from the mean of the border
    border = ndimage.binary_dilation(m, iterations=2) & ~m
    sub[m] = sub[border].mean(0)
    for _ in range(iters):
        avg = (np.roll(sub, 1, 0) + np.roll(sub, -1, 0) + np.roll(sub, 1, 1) + np.roll(sub, -1, 1)) / 4
        sub[m] = avg[m]
    # grain: high-pass of the untouched skin around the filled areas
    ring = ndimage.binary_dilation(m, iterations=14) & ~ndimage.binary_dilation(m, iterations=3)
    orig = img[y0:y1, x0:x1, :3].astype(float)
    hp = orig - ndimage.gaussian_filter(orig, sigma=(1.2, 1.2, 0))
    sigma = hp[ring].std(0)
    rng = np.random.default_rng(seed)
    noise = rng.normal(0, 1, sub.shape) * sigma
    noise = noise - ndimage.gaussian_filter(noise, sigma=(1.2, 1.2, 0))
    sub[m] = sub[m] + noise[m] * (sigma / np.maximum(noise[m].std(0), 1e-6))
    out[y0:y1, x0:x1, :3] = sub
    return out


def to_image(arr):
    return Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8), 'RGBA')


def save_webp(im, path):
    buf = io.BytesIO()
    im.save(buf, 'WEBP', lossless=True, method=6)
    data = buf.getvalue()
    if len(data) > MAX_BYTES:
        buf = io.BytesIO()
        im.save(buf, 'WEBP', quality=92, alpha_quality=100, method=6)
        data = buf.getvalue()
    with open(path, 'wb') as f:
        f.write(data)
    return len(data)


def on(bg, im):
    b = Image.new('RGBA', im.size, bg + (255,))
    b.alpha_composite(im)
    return b.convert('RGB')


def review_sheet(src, recolored, origin, after):
    """.review/mascot_color.png: before / after on the studio and page colours; at display size beside the
    Get started button (accentStrong) and the accent; and alpha x40 (haze around the source, none after)."""
    hh, ww = recolored.shape[:2]
    before = to_image(src[origin[1]:origin[1] + hh, origin[0]:origin[0] + ww])
    font = ImageFont.truetype(os.path.join(ROOT, 'assets', 'fonts', 'PlusJakartaSans-Medium.ttf'), 15)
    bold = ImageFont.truetype(os.path.join(ROOT, 'assets', 'fonts', 'PlusJakartaSans-Bold.ttf'), 34)
    ink = (30, 26, 23)
    cell = 300
    ch = round(cell * hh / ww)
    sheet = Image.new('RGB', (cell * 4 + 50, ch + 40 + 260 + 40 + 330), (255, 255, 255))
    d = ImageDraw.Draw(sheet)
    for i, (title, im, bg) in enumerate([('before, studio #F3EEE8', before, STUDIO), ('after, studio #F3EEE8', after, STUDIO),
                                         ('before, page #FCF8F4', before, PAGE), ('after, page #FCF8F4', after, PAGE)]):
        sheet.paste(on(bg, im).resize((cell, ch), Image.LANCZOS), (10 + i * (cell + 10), 10))
        d.text((10 + i * (cell + 10), ch + 16), title, fill=ink, font=font)
    # display size (64 dp at 3.0x) on the studio colour, next to the CTA as the app draws it
    y = ch + 50
    band = Image.new('RGB', (cell * 4 + 30, 240), STUDIO)
    small = after.resize((192, round(192 * hh / ww)), Image.LANCZOS)
    band.paste(on(STUDIO, small), (30, 24))
    bd = ImageDraw.Draw(band)
    bx = 260
    bd.rounded_rectangle((bx, 40, bx + 560, 40 + 156), radius=42, fill=CTA)
    tw = bd.textlength('Get started', font=bold)
    bd.text((bx + 280 - tw / 2, 40 + 78 - 22), 'Get started', fill=(255, 255, 255), font=bold)
    bd.rounded_rectangle((bx + 600, 40, bx + 900, 40 + 156), radius=42, fill=ACCENT)
    sheet.paste(band, (10, y))
    d.text((10, y + 244), '64 dp at 3.0x beside Get started (#B84A1A, accentStrong) and the accent #E2622B',
           fill=ink, font=font)
    # alpha x40: the faint haze of the source, and the cleaned silhouette
    y += 290
    amp_before = np.clip(src[..., 3] * 40, 0, 255).astype(np.uint8)
    amp_after = np.zeros_like(amp_before)
    amp_after[origin[1]:origin[1] + hh, origin[0]:origin[0] + ww] = np.clip(recolored[..., 3] * 40, 0, 255).astype(np.uint8)
    aw = 300
    ah = round(aw * src.shape[0] / src.shape[1])
    for i, (title, a) in enumerate([('alpha x40, source', amp_before), ('alpha x40, cleaned', amp_after)]):
        sheet.paste(Image.fromarray(a).resize((aw, ah)).convert('RGB'), (10 + i * (aw + 10), y))
        d.text((10 + i * (aw + 10), y + ah + 4), title, fill=ink, font=font)
    os.makedirs(REVIEW, exist_ok=True)
    sheet.save(os.path.join(REVIEW, 'mascot_color.png'))


# ---------------------------------------------------------------------------------------------- main
def main():
    argparse.ArgumentParser(description=__doc__).parse_args()
    src_hash = sha256(SRC)
    src = np.array(Image.open(SRC).convert('RGBA')).astype(float)
    cleaned, sil, haze = clean_alpha(src)
    cropped, origin = crop(cleaned)
    recolored, shift = recolor(cropped)
    f = features(recolored)
    hh, ww = recolored.shape[:2]

    def norm(p):
        return [round(p[0] / ww, 5), round(p[1] / hh, 5)]

    face = {
        'size': [ww, hh],
        'eyes': [],
        'mouth': None,
        'cheeks': [],
    }
    for e, l in zip(f['eyes'], f['lights']):
        c, pts = outline(e)
        lab, n = ndimage.label(l)
        lights = []
        for i in range(1, n + 1):
            lm = lab == i
            if lm.sum() < 4:
                continue
            ys, xs = np.where(lm)
            lights.append({'centre': norm((xs.mean(), ys.mean())), 'radius': round(math.sqrt(lm.sum() / math.pi) / ww, 5)})
        face['eyes'].append({'centre': norm(c), 'outline': [norm(p) for p in pts], 'color': mean_color(recolored, e & ~l),
                             'lights': lights, 'lightColor': mean_color(recolored, l, erode=1) if l.sum() else [255, 255, 255]})
    mc, mpts = outline(f['mouth'])
    tc, tpts = outline(f['tongue']) if f['tongue'].sum() > 20 else (mc, [])
    face['mouth'] = {'centre': norm(mc), 'outline': [norm(p) for p in mpts], 'color': mean_color(recolored, f['mouth'] & ~f['tongue']),
                     'tongue': [norm(p) for p in tpts], 'tongueCentre': norm(tc), 'tongueColor': mean_color(recolored, f['tongue'])}
    for ch in f['cheeks']:
        c, pts = outline(ch)
        face['cheeks'].append({'centre': norm(c), 'outline': [norm(p) for p in pts], 'color': mean_color(recolored, ch)})

    opening, visor, rim = opening_and_visor(recolored, f['face'])
    oc, opts = outline(opening, n=96)
    face['opening'] = {'centre': norm(oc), 'outline': [norm(p) for p in opts]}
    e0, e1 = visor_edge(visor, opening)
    face['visor'] = {'color': mean_color(recolored, visor), 'rimColor': mean_color(recolored, rim, erode=0),
                     'edge': [norm(e0), norm(e1)]}

    # blank face: features painted out from the surrounding skin
    paint = np.zeros(f['face'].shape, bool)
    for m in f['eyes'] + f['cheeks'] + [f['mouth']]:
        paint |= m
    # the features' anti-aliased rims go too
    paint = ndimage.binary_dilation(paint, iterations=10) & f['face']
    blank = inpaint(recolored, paint)

    if os.path.isdir(OUT):
        shutil.rmtree(OUT)
    os.makedirs(os.path.join(OUT, '3.0x'))
    os.makedirs(WORK, exist_ok=True)
    full_default = to_image(recolored)
    full_body = to_image(blank)
    full_default.save(os.path.join(WORK, 'mascot_default_full.png'))
    full_body.save(os.path.join(WORK, 'mascot_body_full.png'))
    sizes = {}
    for scale, sub in ((2, ''), (3, '3.0x')):
        w = DISPLAY_DP * scale
        h = round(w * hh / ww)
        for name, im in (('mascot_default', full_default), ('mascot_body', full_body)):
            path = os.path.join(OUT, sub, name + '.webp')
            sizes[os.path.relpath(path, ROOT).replace('\\', '/')] = save_webp(im.resize((w, h), Image.LANCZOS), path)
    meta = {
        'source': 'design_source/mascot/mascot_base.png',
        'sourceSha256': src_hash,
        'displayWidthDp': DISPLAY_DP,
        'aspect': round(hh / ww, 5),
        'haloPixelsCleared': haze,
        'orangeShift': shift,
        'face': face,
    }
    with open(os.path.join(OUT, 'mascot.json'), 'w', encoding='utf-8') as fp:
        json.dump(meta, fp, indent=1)

    review_sheet(src, recolored, origin, full_default)
    residue = int(((recolored[..., 3] > 0) & ~ndimage.binary_dilation(
        sil[origin[1]:origin[1] + hh, origin[0]:origin[0] + ww], structure=np.ones((3, 3)), iterations=6)).sum())
    print(json.dumps({'sourceSha256': src_hash, 'crop': [ww, hh], 'origin': [int(origin[0]), int(origin[1])], 'hazeCleared': haze,
                      'residueOutside': residue, 'orangeShift': shift, 'sizes': sizes,
                      'eyes': len(face['eyes']), 'lights': [len(e['lights']) for e in face['eyes']],
                      'cheeks': len(face['cheeks']), 'visor': face['visor']}, indent=1))
    if any(v > MAX_BYTES for v in sizes.values()):
        print('SIZE FAIL')
        sys.exit(1)


if __name__ == '__main__':
    main()
