"""Exports the rendered passes to production assets in assets/welcome/ and writes manifest.json.

Runs with the system Python (Pillow + numpy), not inside Blender; video encoding is delegated to
Blender (encode_video.py) because ffmpeg is not required on the machine.

Usage:
    python tools/welcome_render/06_export.py [--preview] [--blender "<path to blender.exe>"]

Steps:
    1. crop every pass to its alpha bounding box, write WebP (main = 2.0x, 3.0x/ = full resolution)
    2. write manifest.json (bounding boxes, coarse silhouettes, z-order, exploded transforms, anchors, timings)
    3. composite QA images with the same 2D transforms the app uses:
       figure_assembled (handoff frame), figure_final (fallback), exploded composite
    4. composite the reveal frames over the studio colour and encode reveal.mp4 + poster
"""
import json
import os
import shutil
import subprocess
import sys

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, '..', '..'))
BLEND_DIR = os.path.join(ROOT, 'design_source', 'blender')
ASSETS = os.path.join(ROOT, 'assets', 'welcome')
STUDIO = (0xF3, 0xEE, 0xE8)
BIKE_FRAC = 0.80          # assembled bike width / figure frame width (studio.FIGURE['width_frac'])
WEBP = dict(quality=88, alpha_quality=100, method=6)
REVEAL_MS = 2400

TRACKED = ('air_filter', 'engine_oil', 'oil_cap', 'brake_front')
PANELS = ('fairing', 'tank', 'side_cover', 'belly', 'seat', 'tail', 'front_fender')
# Callout keys (welcome_demo.dart) and the layer each anchor rides on.
CALLOUTS = {'brake_pads': '01', 'engine_oil': '02', 'air_filter': '03', 'spark_plug': '04'}


def arg(name, default=None):
    if name in sys.argv:
        i = sys.argv.index(name)
        return sys.argv[i + 1] if i + 1 < len(sys.argv) and not sys.argv[i + 1].startswith('--') else True
    return default


def load(path):
    return np.asarray(Image.open(path).convert('RGBA'), dtype=np.float32) / 255.0


FEATHER = 0.05  # fraction of the frame width faded out at every frame edge


def edge_mask(h, w):
    """1 inside the frame, easing to 0 at the frame border: full-frame passes (floor shadow, base) must
    not end in a visible seam where the frame is smaller than the studio zone."""
    d = FEATHER * w
    ys = np.arange(h, dtype=np.float32)[:, None]
    xs = np.arange(w, dtype=np.float32)[None, :]
    dist = np.minimum(np.minimum(xs, w - 1 - xs), np.minimum(ys, h - 1 - ys))
    t = np.clip(dist / d, 0, 1)
    return t * t * (3 - 2 * t)


def _smooth(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0, 1)
    return t * t * (3 - 2 * t)


def bike_box(a):
    ys, xs = np.nonzero(a[..., 3] > 0.95)
    return xs.min(), xs.max(), ys.min(), ys.max()


def contact_pool(h, w, box):
    """Elliptical pool under the tyres where the floor shadow is kept; it fades to zero outside, so the
    shadow reads as contact with the floor instead of a grey band across the frame."""
    x0, x1, _, y1 = box
    bw = x1 - x0
    cx, rx, ry = (x0 + x1) / 2, 0.6 * bw, 0.15 * bw
    ys = np.arange(h, dtype=np.float32)[:, None]
    xs = np.arange(w, dtype=np.float32)[None, :]
    d = np.sqrt(((xs - cx) / rx) ** 2 + ((ys - y1) / ry) ** 2)
    return 1 - _smooth(0.75, 1.2, d)


def near_bike(a, grow=10):
    m = a[..., 3] > 0.5
    for _ in range(grow):
        g = m.copy()
        g[1:] |= m[:-1]
        g[:-1] |= m[1:]
        g[:, 1:] |= m[:, :-1]
        g[:, :-1] |= m[:, 1:]
        m = g
    return m


def pool_floor(a, pool, keep):
    """Applies the contact pool to floor pixels only (pixels away from the bike)."""
    out = a.copy()
    out[..., 3] = np.where(keep, a[..., 3], a[..., 3] * pool)
    return out


def clean_full_frame(a, mask):
    out = a.copy()
    alpha = out[..., 3]
    alpha[alpha < 4 / 255] = 0  # denoiser residue
    out[..., 3] = alpha * mask
    return out


# Coarse silhouettes: the frame is divided into CELL_COLS square cells across; a cell is solid when any of
# its pixels is more than SOLID_ALPHA opaque (SHADOW_ALPHA for the floor shadow, whose visible part sets
# where the bike stands above the component bar). The app maps these cells with the layer transforms and
# the camera to keep the guide mascot and its balloon off the bike.
CELL_COLS = 120
SOLID_ALPHA = 0.25
SHADOW_ALPHA = 0.10


def cell_rects(a, bbox_px, frame_w, threshold=SOLID_ALPHA):
    """Solid cells of a cropped pass (in frame cells), merged into rectangles [c0, r0, c1, r1) : runs per
    row, joined with identical runs of the rows below."""
    cell = frame_w / CELL_COLS
    x0, y0, x1, y1 = bbox_px
    solid = a[..., 3] > threshold
    c_lo, c_hi = int(x0 // cell), int(np.ceil(x1 / cell))
    r_lo, r_hi = int(y0 // cell), int(np.ceil(y1 / cell))
    grid = np.zeros((r_hi - r_lo, c_hi - c_lo), bool)
    for r in range(r_lo, r_hi):
        ya, yb = max(0, round(r * cell) - y0), min(y1 - y0, round((r + 1) * cell) - y0)
        if yb <= ya:
            continue
        row = solid[ya:yb].any(0)
        for c in range(c_lo, c_hi):
            xa, xb = max(0, round(c * cell) - x0), min(x1 - x0, round((c + 1) * cell) - x0)
            if xb > xa and row[xa:xb].any():
                grid[r - r_lo, c - c_lo] = True
    rects, open_runs = [], {}
    for r in range(grid.shape[0] + 1):
        runs = set()
        if r < grid.shape[0]:
            c = 0
            while c < grid.shape[1]:
                if grid[r, c]:
                    s = c
                    while c < grid.shape[1] and grid[r, c]:
                        c += 1
                    runs.add((s, c))
                else:
                    c += 1
        for run in list(open_runs):
            if run not in runs:
                rects.append([run[0] + c_lo, open_runs.pop(run) + r_lo, run[1] + c_lo, r + r_lo])
        for run in runs:
            open_runs.setdefault(run, r)
    return sorted(rects, key=lambda q: (q[1], q[0]))


def alpha_bbox(a, pad=3):
    ys, xs = np.nonzero(a[..., 3] > 1 / 255)
    if len(xs) == 0:
        return None
    h, w = a.shape[:2]
    x0, y0 = max(0, xs.min() - pad), max(0, ys.min() - pad)
    x1, y1 = min(w, xs.max() + 1 + pad), min(h, ys.max() + 1 + pad)
    return int(x0), int(y0), int(x1), int(y1)


def to_image(a):
    return Image.fromarray(np.clip(np.round(a * 255), 0, 255).astype(np.uint8), 'RGBA')


def save_webp(img, name, scale_main):
    """Writes the full-resolution image to 3.0x/ and a downscaled copy as the main (2.0x) asset."""
    os.makedirs(os.path.join(ASSETS, '3.0x'), exist_ok=True)
    img.save(os.path.join(ASSETS, '3.0x', name), 'WEBP', **WEBP)
    w, h = img.size
    small = img.resize((max(1, round(w * scale_main)), max(1, round(h * scale_main))), Image.LANCZOS)
    small.save(os.path.join(ASSETS, name), 'WEBP', **WEBP)


def over(dst, src):
    """Straight-alpha 'over' compositing (src over dst), both float RGBA arrays of the same size."""
    sa = src[..., 3:4]
    da = dst[..., 3:4]
    oa = sa + da * (1 - sa)
    rgb = (src[..., :3] * sa + dst[..., :3] * da * (1 - sa)) / np.maximum(oa, 1e-6)
    return np.concatenate([rgb, oa], -1)


def place(canvas_shape, crop, bbox_px, dx=0.0, dy=0.0, scale=1.0, origin=None, alpha=1.0):
    """Places a cropped layer on a canvas with the app's transform: scale about `origin` (px),
    then translate by (dx, dy) px. Bilinear resampling via Pillow."""
    h, w = canvas_shape[:2]
    x0, y0, x1, y1 = bbox_px
    img = to_image(crop)
    if scale != 1.0:
        ox, oy = origin
        nw, nh = (x1 - x0) * scale, (y1 - y0) * scale
        img = img.resize((max(1, round(nw)), max(1, round(nh))), Image.BICUBIC)
        x0 = ox + (x0 - ox) * scale
        y0 = oy + (y0 - oy) * scale
    layer = Image.new('RGBA', (w, h), (0, 0, 0, 0))
    layer.paste(img, (round(x0 + dx), round(y0 + dy)))
    out = np.asarray(layer, dtype=np.float32) / 255.0
    if alpha < 1.0:
        out = out.copy()
        out[..., 3] *= alpha
    return out


def smoothstep(e0, e1, x):
    t = min(max((x - e0) / (e1 - e0), 0.0), 1.0)
    return t * t * (3 - 2 * t)


def composite(passes, man, state, frame_wh, shadows=True):
    """state: dict group -> lift (0..1); panels use 'panels' progress. Returns float RGBA canvas."""
    w, h = frame_wh
    canvas = np.zeros((h, w, 4), np.float32)
    panels = state.get('panels', 0.0)

    def put(name, entry, lift=0.0, alpha=1.0, exploded=None):
        nonlocal canvas
        bb = entry['bbox_px']
        if exploded and lift > 0:
            e = exploded
            o = (e['origin'][0] * w, e['origin'][1] * h)
            canvas = over(canvas, place(canvas.shape, passes[name], bb, e['dx'] * w * lift, e['dy'] * h * lift,
                                        1 + (e['scale'] - 1) * lift, o, alpha))
        else:
            canvas = over(canvas, place(canvas.shape, passes[name], bb, alpha=alpha))

    if shadows:
        put('shadow_floor', man['shadows']['floor'], alpha=1 - panels)
    if shadows and panels > 0:
        put('shadow_floor_open', man['shadows']['floorOpen'], alpha=panels)
    put('base_shadowed', man['base']['shadowed'])
    if panels > 0:
        put('base_clean', man['base']['clean'], alpha=panels)
    order = man['zAssembled'] if panels == 0 and all(state.get(g, 0) == 0 for g in TRACKED) else man['zExploded']
    layers = {l['id']: l for l in man['layers']}
    for g in order:
        if g == 'base':
            continue
        if g == 'cylinder_head_glow':
            if state.get('glow', 0) > 0:
                put('cylinder_head_glow', man['glow'], alpha=state['glow'])
            continue
        l = layers[g]
        lift = panels if g in PANELS else state.get(g, 0.0)
        iso = smoothstep(0.0, 0.3, lift)
        if iso < 1:
            put(g + '_ctx', l['contextEntry'], lift, 1 - iso, l['exploded'])
        if iso > 0:
            put(g + '_iso', l['isolatedEntry'], lift, iso, l['exploded'])
    return canvas


def flatten(a, bg=STUDIO):
    rgb = a[..., :3] * a[..., 3:4] + np.array(bg, np.float32) / 255 * (1 - a[..., 3:4])
    return rgb


def psnr(a, b):
    mse = np.mean((a - b) ** 2)
    return 99.0 if mse == 0 else 10 * np.log10(1.0 / mse)


def main():
    preview = bool(arg('--preview'))
    src = os.path.join(ROOT, 'design_source', 'renders', 'preview', 'layers') if preview else \
        os.path.join(ROOT, 'design_source', 'renders', 'final')
    with open(os.path.join(BLEND_DIR, 'explode.json'), encoding='utf-8') as f:
        ex = json.load(f)
    # the figure's files are rewritten; the guide mascot (mascot_prepare.py) lives in its own folder
    os.makedirs(ASSETS, exist_ok=True)
    for entry in os.listdir(ASSETS):
        path = os.path.join(ASSETS, entry)
        if entry == 'mascot':
            continue
        if os.path.isdir(path):
            shutil.rmtree(path)
        else:
            os.remove(path)
    names = ['beauty', 'base_shadowed', 'base_clean', 'cylinder_head_glow', 'shadow_floor', 'shadow_floor_open']
    names += [f'{g}_{k}' for g in TRACKED + PANELS for k in ('ctx', 'iso')]
    full = {n: load(os.path.join(src, n + '.png')) for n in names}
    h, w = full['beauty'].shape[:2]
    # denoiser residue: faint alpha along the frame border and below 6/255 would stretch every layer's
    # bounding box to the full frame (and show as a faint line when scaled down)
    for n in names:
        if n == 'beauty':
            continue
        a = full[n]
        a[:3, :, 3] = 0
        a[-3:, :, 3] = 0
        a[:, :3, 3] = 0
        a[:, -3:, 3] = 0
        if not n.startswith('shadow_floor'):
            a[..., 3][a[..., 3] < 6 / 255] = 0
    mask = edge_mask(h, w)
    for n in ('beauty', 'base_shadowed', 'base_clean', 'shadow_floor', 'shadow_floor_open'):
        full[n] = clean_full_frame(full[n], mask)
    pool = contact_pool(h, w, bike_box(full['beauty']))
    for n in ('shadow_floor', 'shadow_floor_open'):
        full[n] = pool_floor(full[n], pool, np.zeros((h, w), bool))
    scale_main = 2 / 3
    entries, crops = {}, {}
    for n in names:
        if n == 'beauty':
            continue
        bb = alpha_bbox(full[n])
        x0, y0, x1, y1 = bb
        crops[n] = full[n][y0:y1, x0:x1]
        save_webp(to_image(crops[n]), n + '.webp', scale_main)
        entries[n] = {'file': n + '.webp', 'bbox': [round(x0 / w, 5), round(y0 / h, 5), round((x1 - x0) / w, 5),
                                                     round((y1 - y0) / h, 5)], 'bbox_px': [x0, y0, x1, y1],
                      'px3x': [x1 - x0, y1 - y0]}
        if n == 'shadow_floor':
            entries[n]['cells'] = cell_rects(crops[n], bb, w, SHADOW_ALPHA)
        elif n not in ('shadow_floor_open', 'cylinder_head_glow'):
            entries[n]['cells'] = cell_rects(crops[n], bb, w)
    groups = ex['groups']
    layers = []
    for g in TRACKED + PANELS:
        gd = groups[g]
        layers.append({
            'id': g, 'kind': 'tracked' if g in TRACKED else 'panel',
            'context': g + '_ctx.webp', 'isolated': g + '_iso.webp',
            'contextEntry': entries[g + '_ctx'], 'isolatedEntry': entries[g + '_iso'],
            'zAssembled': ex['zorder_assembled'].index(g), 'zExploded': ex['zorder_exploded'].index(g),
            'panelOrder': ex['panel_order'].index(g) if g in PANELS else None,
            'exploded': {'dx': gd['dx'], 'dy': gd['dy'], 'scale': gd['scale'], 'origin': gd['centroid_uv']},
        })
    anchors = {}
    for key, a in ex['anchors'].items():
        anchors[key] = {'layer': a['group'], 'uv': a['uv'], 'callout': CALLOUTS[key]}
    man = {
        'version': 1,
        'pose': ex['pose'],
        'figure': {'frame': [w, h], 'aspect': round(w / h, 4), 'bikeWidthFraction': BIKE_FRAC,
                   'camera': {'yawDeg': 17, 'elevDeg': 6, 'focalMm': 90},
                   'cells': {'cols': CELL_COLS, 'heightFraction': round(w / CELL_COLS / h, 6)}},
        'reveal': {'video': 'reveal.mp4', 'poster': 'reveal_poster.webp', 'durationMs': REVEAL_MS,
                   'handoffFrame': 'design_source/renders/qa/figure_assembled.webp'},
        'base': {'shadowed': entries['base_shadowed'], 'clean': entries['base_clean']},
        'glow': entries['cylinder_head_glow'],
        'shadows': {'floor': entries['shadow_floor'], 'floorOpen': entries['shadow_floor_open']},
        'layers': layers,
        'zAssembled': ex['zorder_assembled'],
        'zExploded': ex['zorder_exploded'],
        'anchors': anchors,
        'fallback': 'figure_final.webp',
    }
    # QA composites with the app's transforms
    passes = crops
    assembled = composite(passes, man, {}, (w, h))
    # beauty with the same contact pool: only its floor part is attenuated (exact, via the bike's own alpha)
    bike_a = composite(passes, man, {}, (w, h), shadows=False)[..., 3:4]
    b = full['beauty']
    a0 = b[..., 3:4]
    a1 = bike_a + pool[..., None] * np.clip(a0 - bike_a, 0, 1)
    beauty = np.concatenate([np.clip(b[..., :3] * a0 / np.maximum(a1, 1e-6), 0, 1), a1], -1)
    p_assembled = psnr(flatten(assembled), flatten(beauty))
    final_state = {'oil_cap': 0.25, 'engine_oil': 0.25, 'brake_front': 1.0}
    final = composite(passes, man, final_state, (w, h))
    exploded = composite(passes, man, {'panels': 1.0, 'oil_cap': 0.25, 'engine_oil': 0.25, 'brake_front': 1.0,
                                       'air_filter': 0.3, 'glow': 1.0}, (w, h))
    qa_dir = os.path.join(ROOT, 'design_source', 'renders', 'qa')
    os.makedirs(qa_dir, exist_ok=True)
    to_image(assembled).save(os.path.join(qa_dir, 'composite_assembled.png'))
    to_image(final).save(os.path.join(qa_dir, 'composite_final.png'))
    to_image(exploded).save(os.path.join(qa_dir, 'composite_exploded.png'))
    Image.fromarray(np.uint8(np.round(np.abs(flatten(assembled) - flatten(beauty)) * 255 * 4).clip(0, 255))) \
        .save(os.path.join(qa_dir, 'diff_assembled_x4.png'))
    save_webp(to_image(final), 'figure_final.webp', scale_main)
    # handoff reference for 07_verify (not bundled with the app)
    to_image(assembled).save(os.path.join(qa_dir, 'figure_assembled.webp'), 'WEBP', **WEBP)
    man['qa'] = {'psnrAssembledVsBeautyDb': round(float(p_assembled), 2)}
    # reveal
    rdir = os.path.join(os.path.dirname(src), 'reveal') if preview else os.path.join(src, 'reveal')
    if os.path.isdir(rdir) and arg('--blender'):
        frames = sorted(f for f in os.listdir(rdir) if f.startswith('frame_') and f.endswith('.png'))
        odir = os.path.join(os.path.dirname(rdir), 'reveal_flat')
        os.makedirs(odir, exist_ok=True)
        vmask = None
        for f in frames:
            a = load(os.path.join(rdir, f))
            if vmask is None:
                vmask = edge_mask(*a.shape[:2])
            a = clean_full_frame(a, vmask)
            a = pool_floor(a, contact_pool(a.shape[0], a.shape[1], bike_box(a)), near_bike(a))
            rgb = np.uint8(np.round(flatten(a) * 255))
            if rgb.shape[0] % 2:  # H.264 4:2:0 needs even dimensions: pad one studio-coloured row
                rgb = np.concatenate([rgb, np.full((1, rgb.shape[1], 3), STUDIO, np.uint8)], 0)
            Image.fromarray(rgb).save(os.path.join(odir, f))
        first = Image.open(os.path.join(odir, frames[0]))
        poster_w = 1080
        first.resize((poster_w, round(poster_w * first.height / first.width)), Image.LANCZOS) \
            .save(os.path.join(ASSETS, 'reveal_poster.webp'), 'WEBP', quality=85, method=6)
        out = os.path.join(ASSETS, 'reveal.mp4')
        subprocess.run([arg('--blender'), '-b', '--factory-startup', '-P', os.path.join(HERE, 'encode_video.py'),
                        '--', odir, out, str(len(frames))], check=True, stdout=subprocess.DEVNULL)
        if not os.path.exists(out):  # Blender exits 0 even when the script fails
            raise RuntimeError('video encoding failed: ' + out)
        man['reveal']['frames'] = len(frames)
        man['reveal']['size'] = list(first.size)
    with open(os.path.join(ASSETS, 'manifest.json'), 'w', encoding='utf-8', newline='\n') as f:
        json.dump(man, f, indent=1)
    total = sum(os.path.getsize(os.path.join(dp, fn)) for dp, _, fns in os.walk(ASSETS) for fn in fns)
    print('EXPORT layers=%d psnr_assembled=%.2f dB total=%.0f KB' % (len(layers), p_assembled, total / 1024))


if __name__ == '__main__':
    main()
