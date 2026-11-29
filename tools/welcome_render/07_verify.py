"""Verifies the exported welcome assets. Exits non-zero when a check fails.

Runs with the system Python (Pillow + numpy). The handoff check decodes the last frame of the reveal
clip with Blender (decode_frame.py).

Usage:
    python tools/welcome_render/07_verify.py --blender "<path to blender.exe>"

Checks:
    manifest     every referenced file exists, boxes are normalised, z-orders are complete
    anchors      every callout anchor lies inside the box of the layer it rides on
    halo         exported edges match the render (no fringe added by cropping/resizing/WebP)
    budget       production assets <= 4.5 MB
    handoff      last reveal frame vs assembled layer composite: PSNR >= 32 dB, shift <= 1 px at 3.0x
    sources      SHA-256 of design_source/scooter/ identical to source_checksums.sha256
"""
import hashlib
import json
import os
import subprocess
import sys
import tempfile

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, '..', '..'))
ASSETS = os.path.join(ROOT, 'assets', 'welcome')
STUDIO = np.array((0xF3, 0xEE, 0xE8), np.float32) / 255
BUDGET = 4.5 * 1024 * 1024
results = []


def check(name, ok, detail):
    results.append((name, bool(ok), detail))
    print('%-8s %-4s %s' % (name, 'OK' if ok else 'FAIL', detail))


def arg(name):
    return sys.argv[sys.argv.index(name) + 1] if name in sys.argv else None


def rgba(path):
    return np.asarray(Image.open(path).convert('RGBA'), np.float32) / 255


def flatten(a):
    return a[..., :3] * a[..., 3:4] + STUDIO * (1 - a[..., 3:4])


def entries(man):
    out = [man['base']['shadowed'], man['base']['clean'], man['glow'], man['shadows']['floor'],
           man['shadows']['floorOpen']]
    for l in man['layers']:
        out += [l['contextEntry'], l['isolatedEntry']]
    return out


def main():
    with open(os.path.join(ASSETS, 'manifest.json'), encoding='utf-8') as f:
        man = json.load(f)
    # manifest
    files = [e['file'] for e in entries(man)] + [man['fallback']]
    if 'frames' in man['reveal']:
        files += [man['reveal']['video'], man['reveal']['poster']]
    missing = [f for f in files if not os.path.exists(os.path.join(ASSETS, f))]
    missing3 = [f for f in files if f.endswith('.webp') and f != man['reveal']['poster']
                and not os.path.exists(os.path.join(ASSETS, '3.0x', f))]
    boxes_ok = all(0 <= v <= 1.0001 for e in entries(man) for v in e['bbox'])
    z_ok = sorted(man['zAssembled']) == sorted(man['zExploded']) and len(man['zAssembled']) == len(man['layers']) + 2
    # a layer box spanning the whole frame means stray alpha survived the export
    loose = [e['file'] for l in man['layers'] for e in (l['contextEntry'], l['isolatedEntry'])
             if e['bbox'][2] > 0.95 and e['bbox'][3] > 0.95]
    boxes_ok = boxes_ok and not loose
    check('manifest', not missing and not missing3 and boxes_ok and z_ok and 'frames' in man['reveal'],
          f'{len(files)} files, missing={missing + missing3}, boxes_ok={boxes_ok} (loose: {loose}), z_ok={z_ok}, '
          f'video={"frames" in man["reveal"]}')
    # anchors inside their layer
    layers = {l['id']: l for l in man['layers']}
    bad = []
    for key, a in man['anchors'].items():
        e = layers[a['layer']]['contextEntry'] if a['layer'] in layers else man['glow']
        x, y, w, h = e['bbox']
        u, v = a['uv']
        if not (x <= u <= x + w and y <= v <= y + h):
            bad.append(key)
    check('anchors', not bad, f'{len(man["anchors"])} anchors, outside their layer: {bad}')
    # halo: an export halo is a fringe the render does not have. Flatten the exported WebP and the source
    # render over black and over white and compare them on the semi-transparent edge pixels.
    src_dir = os.path.join(ROOT, 'design_source', 'renders', 'final')
    worst = (0.0, '')
    for e in entries(man):
        if e['file'].startswith('shadow_floor'):
            continue  # floor shadows are reshaped on purpose (contact pool, edge feather): no object edges
        a = rgba(os.path.join(ASSETS, '3.0x', e['file']))
        src = os.path.join(src_dir, e['file'].replace('.webp', '.png'))
        if not os.path.exists(src):
            continue
        x0, y0, x1, y1 = e['bbox_px']
        b = rgba(src)[y0:y1, x0:x1]
        edge = (b[..., 3] > 0.05) & (b[..., 3] < 0.95)
        if edge.sum() < 20:
            continue
        diffs = []
        for bg in (0.0, 1.0):
            fa = a[..., :3] * a[..., 3:4] + bg * (1 - a[..., 3:4])
            fb = b[..., :3] * b[..., 3:4] + bg * (1 - b[..., 3:4])
            diffs.append(np.abs(fa - fb).max(-1)[edge])
        p99 = float(np.percentile(np.concatenate(diffs), 99))
        if p99 > worst[0]:
            worst = (p99, e['file'])
    check('halo', worst[0] < 0.15, f'export vs render on edges, worst 99th percentile difference '
          f'{worst[0] * 255:.1f}/255 ({worst[1]})')
    # budget
    total = sum(os.path.getsize(os.path.join(dp, fn)) for dp, _, fns in os.walk(ASSETS) for fn in fns)
    check('budget', total <= BUDGET, f'{total / 1024 / 1024:.2f} MB of {BUDGET / 1024 / 1024:.1f} MB')
    # handoff
    blender = arg('--blender')
    if blender and 'frames' in man['reveal']:
        with tempfile.TemporaryDirectory() as tmp:
            out = os.path.join(tmp, 'last.png')
            subprocess.run([blender, '-b', '--factory-startup', '-P', os.path.join(HERE, 'decode_frame.py'), '--',
                            os.path.join(ASSETS, man['reveal']['video']), str(man['reveal']['frames']), out],
                           check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            last = np.asarray(Image.open(out).convert('RGB'), np.float32) / 255
        ref_full = rgba(os.path.join(ROOT, man['reveal']['handoffFrame']))
        fw, fh = man['figure']['frame']
        canvas = np.zeros((fh, fw, 4), np.float32)
        canvas[:ref_full.shape[0], :ref_full.shape[1]] = ref_full[:fh, :fw]
        vw = last.shape[1]
        vh = round(vw * fh / fw)
        ref = Image.fromarray(np.uint8(np.round(flatten(canvas) * 255))).resize((vw, vh), Image.LANCZOS)
        ref = np.asarray(ref, np.float32) / 255
        vid = last[:vh]
        best = (-1, 0, 0)
        for dy in range(-3, 4):
            for dx in range(-3, 4):
                a = vid[3 + dy:vh - 3 + dy, 3 + dx:vw - 3 + dx]
                b = ref[3:vh - 3, 3:vw - 3]
                mse = float(np.mean((a - b) ** 2))
                p = 99.0 if mse == 0 else 10 * np.log10(1 / mse)
                if p > best[0]:
                    best = (p, dx, dy)
        shift3x = max(abs(best[1]), abs(best[2])) * fw / vw
        aligned = vid[3:vh - 3, 3:vw - 3]
        mse0 = float(np.mean((aligned - ref[3:vh - 3, 3:vw - 3]) ** 2))
        p0 = 10 * np.log10(1 / mse0)
        check('handoff', p0 >= 32 and shift3x <= 1.0,
              f'PSNR {p0:.2f} dB at zero shift (best {best[0]:.2f} dB at dx={best[1]}, dy={best[2]}), '
              f'shift {shift3x:.2f} px at 3.0x')
    else:
        check('handoff', False, 'reveal clip missing or --blender not given')
    # sources
    bad = []
    with open(os.path.join(HERE, 'source_checksums.sha256'), encoding='utf-8') as f:
        for line in f:
            digest, rel = line.split(None, 1)
            rel = rel.strip()
            with open(os.path.join(ROOT, rel), 'rb') as g:
                if hashlib.sha256(g.read()).hexdigest() != digest:
                    bad.append(rel)
    check('sources', not bad, f'changed: {bad}' if bad else 'all source files identical')
    failed = [r for r in results if not r[1]]
    print('VERIFY %s (%d/%d checks passed)' % ('PASS' if not failed else 'FAIL', len(results) - len(failed),
                                               len(results)))
    sys.exit(1 if failed else 0)


if __name__ == '__main__':
    main()
