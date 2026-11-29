"""Exploded poses per layer group (along mounting axes), callout anchors, z-order and occlusion.

Usage:
    blender -b design_source/blender/motorcyclecare_hero.blend -P tools/welcome_render/04_explode.py \
        -- [--pose B] [--occlusion]

Writes design_source/blender/explode.json (offsets of every pose, projected 2D offsets and scale of
the selected pose, anchors, z-order, holdout lists) and saves the anchor empties into the .blend.
World axes: +X = camera side (bike's left), -Y = front, +Z = up. Distances in GLB units.
"""
import json
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import bpy
import numpy as np
from mathutils import Vector

import common as C
import studio

S = C.CAMERA_SIDE
# Balanced pose: direction (unnormalised) and travel at full explode (lift = 1). Directions are
# mostly vertical: on a portrait phone the free space is above and below the bike, not beside it.
POSE_B = {
    'fairing': ((0.4 * S, -0.45, 1.0), 0.30),
    'tank': ((0.15 * S, 0.0, 1.0), 0.36),
    'side_cover': ((1.0 * S, 0.05, -0.5), 0.26),
    'belly': ((0.8 * S, -0.3, -0.6), 0.12),
    'seat': ((0.1 * S, 0.25, 1.0), 0.30),
    'tail': ((0.15 * S, 0.6, 1.0), 0.26),
    'front_fender': ((0.3 * S, -0.25, 1.0), 0.14),
    'air_filter': ((0.4 * S, 0.0, 1.0), 0.24),
    'oil_cap': ((0.3 * S, 0.0, 1.0), 0.32),
    # the filter cluster stays seated: only the filler cap and dipstick come out (no loose fragments)
    'engine_oil': ((1.0 * S, 0.0, 0.0), 0.04),
    'brake_front': (None, 0.26),  # radial from the axle, derived from geometry
}
DRAMATIC_TRAVEL = {'fairing': 0.42, 'tank': 0.55, 'side_cover': 0.34, 'belly': 0.28, 'seat': 0.44,
                   'tail': 0.36, 'front_fender': 0.20, 'air_filter': 0.34, 'oil_cap': 0.20,
                   'engine_oil': 0.22, 'brake_front': 0.20}
# A compact (60 % of B), B balanced, C dramatic (same directions, longer travel).
POSES = {
    'A': {g: (d, round(t * 0.6, 3)) for g, (d, t) in POSE_B.items()},
    'B': POSE_B,
    'C': {g: (d, DRAMATIC_TRAVEL[g]) for g, (d, _) in POSE_B.items()},
}

# Order in which panels open during the inspection act (front to back, top to bottom).
PANEL_ORDER = ('fairing', 'front_fender', 'tank', 'belly', 'side_cover', 'seat', 'tail')


def meshes_of(group):
    return [o for o in C.bike_meshes() if o['group'] == group]


def part_objs(part):
    return [o for o in C.bike_meshes() if o['part'] == part]


def verts(objs):
    return studio.all_vertices(objs)


def brake_direction():
    cal = Vector(verts(meshes_of('brake_front')).mean(0))
    hub_pts = verts(part_objs('FrontTyreBrakeDish'))
    hub = Vector((hub_pts.min(0) + hub_pts.max(0)) / 2)
    radial = cal - hub
    radial.x = 0
    radial.normalize()
    # away from the disc, toward the viewer and down, so the caliper ends clear of the fairing
    return tuple(radial * 0.35 + Vector((0.7 * S, 0, -0.6)))


def pose_offsets(pose):
    out = {}
    for g, (d, travel) in POSES[pose].items():
        d = Vector(brake_direction() if d is None else d).normalized()
        out[g] = [round(float(v), 4) for v in d * travel]
    return out


def anchors():
    """Anchor points on the camera-facing surface of each tracked component."""
    def surface_point(objs):
        p = verts(objs)
        lo, hi = p.min(0), p.max(0)
        c = (lo + hi) / 2
        return Vector((hi[0] if S > 0 else lo[0], c[1], c[2]))

    res = {
        # Engine oil: filler cap with dipstick on the left crankcase (visible oil service point).
        'engine_oil': ('oil_cap', surface_point(part_objs('OilFillCap'))),
        'brake_pads': ('brake_front', surface_point(part_objs('FrontBreak'))),
        'air_filter': ('air_filter', surface_point(part_objs('AirFilter'))),
    }
    # Spark plug area: top of the upper cylinder head (the plug itself is not modelled).
    p = verts(part_objs('CylinderTop'))
    hi = p.max(0)
    top = p[p[:, 2] > hi[2] - 0.03]
    res['spark_plug'] = ('base', Vector((float(np.percentile(top[:, 0], 90 if S > 0 else 10)),
                                         float(top[:, 1].mean()), float(hi[2] - 0.01))))
    return res


# --------------------------------------------------------------------------- occlusion (ID renders)
def _id_colour(i):
    """Exact 8-bit sRGB code for part id i (step 4 per channel), as a linear colour."""
    r, g = (i % 60) * 4 + 8, (i // 60) * 4 + 8

    def lin(b):
        c = b / 255
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4

    return (lin(r), lin(g), lin(0), 1.0)


def id_render(path, visible_parts=None):
    sc = bpy.context.scene
    for o in C.bike_meshes():
        o.hide_render = visible_parts is not None and o['part'] not in visible_parts
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)
    img = bpy.data.images.load(path)
    img.colorspace_settings.name = 'Non-Color'
    w, h = img.size
    px = np.array(img.pixels[:], dtype=np.float32).reshape(h, w, 4)[::-1]  # top row first
    bpy.data.images.remove(img)
    rgb = np.round(px[..., :3] * 255).astype(int)
    alpha = px[..., 3] > 0.5
    pid = ((rgb[..., 1] - 8 + 2) // 4) * 60 + (rgb[..., 0] - 8 + 2) // 4
    pid[~alpha] = -1
    return pid


def occlusion(zorder, tmp_dir):
    """For every layer L, the parts of layers drawn below L that are in front of L somewhere in the
    assembled view. Those become holdouts in L's context pass, so that stacking the context passes
    in z-order reproduces the beauty render."""
    sc = bpy.context.scene
    keep = (sc.render.engine, sc.view_settings.view_transform, sc.view_settings.look,
            sc.render.resolution_x, sc.render.resolution_y)
    # holdout lists are computed at the final resolution so that small occluders are not missed
    sc.render.resolution_x = studio.FINAL_W
    sc.render.resolution_y = round(studio.FINAL_W / studio.ASPECT)
    sc.render.engine = 'BLENDER_WORKBENCH'
    sc.display.shading.light = 'FLAT'
    sc.display.shading.color_type = 'OBJECT'
    sc.display.render_aa = 'OFF'
    sc.render.film_transparent = True
    sc.render.dither_intensity = 0
    sc.view_settings.view_transform = 'Standard'
    sc.view_settings.look = 'None'
    sc.render.image_settings.file_format = 'PNG'
    sc.render.image_settings.color_mode = 'RGBA'
    sc.render.image_settings.color_depth = '8'
    meshes = C.bike_meshes()
    parts = sorted({o['part'] for o in meshes})
    pid_of = {p: i for i, p in enumerate(parts)}
    group_of = {o['part']: o['group'] for o in meshes}
    for o in meshes:
        o.color = _id_colour(pid_of[o['part']])
    floor = bpy.data.objects.get('ShadowCatcher')
    if floor:
        floor.hide_render = True
    full = id_render(os.path.join(tmp_dir, 'id_full.png'))
    rank = {g: i for i, g in enumerate(zorder)}
    result = {}
    for g in zorder:
        if g == 'base':
            continue
        own = {p for p in parts if group_of[p] == g}
        mask = id_render(os.path.join(tmp_dir, f'id_{g}.png'), own) >= 0
        front = full[mask]
        counts = {}
        for i in np.unique(front[front >= 0]):
            p = parts[i]
            if group_of[p] != g:
                counts[p] = int((front == i).sum())
        holdouts = sorted(p for p, n in counts.items() if n >= 9 and rank[group_of[p]] < rank[g])
        above = sorted(p for p, n in counts.items() if n >= 9 and rank[group_of[p]] > rank[g])
        result[g] = {'holdouts': holdouts, 'covered_by_higher': above,
                     'mask_px': int(mask.sum()),
                     'own_visible_px': int(np.isin(full, [pid_of[p] for p in own]).sum())}
    # glow pass: the upper cylinder head, drawn just above base
    mask = id_render(os.path.join(tmp_dir, 'id_glow.png'), {'CylinderTop'}) >= 0
    front = full[mask]
    hold = sorted(parts[i] for i in np.unique(front[front >= 0])
                  if parts[i] != 'CylinderTop' and group_of[parts[i]] == 'base' and (front == i).sum() >= 9)
    result['cylinder_head_glow'] = {'holdouts': hold, 'covered_by_higher': [], 'mask_px': int(mask.sum()),
                                    'own_visible_px': int((full == pid_of['CylinderTop']).sum())}
    (sc.render.engine, sc.view_settings.view_transform, sc.view_settings.look,
     sc.render.resolution_x, sc.render.resolution_y) = keep
    if floor:
        floor.hide_render = False
    for o in meshes:
        o.hide_render = False
    return result


def main():
    pose = C.opt('--pose', 'B')
    sc = bpy.context.scene
    cam = bpy.data.objects['FigureCam']
    rx, ry = sc.render.resolution_x, sc.render.resolution_y
    data = {'pose': pose, 'poses': {p: pose_offsets(p) for p in POSES}, 'groups': {}, 'anchors': {},
            'panel_order': list(PANEL_ORDER)}
    for g, off in data['poses'][pose].items():
        p = verts(meshes_of(g))
        c = p.mean(0)
        uv0, z0 = studio.project(cam, c[None, :], rx, ry)
        uv1, z1 = studio.project(cam, (c + np.array(off))[None, :], rx, ry)
        data['groups'][g] = {
            'offset_m': off, 'centroid': [round(float(v), 4) for v in c],
            'centroid_uv': [round(float(uv0[0, 0]), 5), round(float(uv0[0, 1]), 5)],
            'dx': round(float(uv1[0, 0] - uv0[0, 0]), 5), 'dy': round(float(uv1[0, 1] - uv0[0, 1]), 5),
            'scale': round(float(z0[0] / z1[0]), 5), 'depth_m': round(float(z0[0]), 4),
            'depth_exploded_m': round(float(z1[0]), 4),
        }
    for o in [o for o in bpy.data.objects if o.name.startswith('anchor_')]:
        bpy.data.objects.remove(o, do_unlink=True)
    for key, (group, pos) in anchors().items():
        e = bpy.data.objects.new('anchor_' + key, None)
        e.empty_display_type = 'SPHERE'
        e.empty_display_size = 0.02
        sc.collection.objects.link(e)
        e.location = pos
        e['group'] = group
        uv, z = studio.project(cam, np.array([list(pos)]), rx, ry)
        data['anchors'][key] = {'group': group, 'world': [round(v, 4) for v in pos],
                                'uv': [round(float(uv[0, 0]), 5), round(float(uv[0, 1]), 5)],
                                'depth_m': round(float(z[0]), 4)}
    # z-order: base, glow, tracked components (inside the bike), then panels from far to near.
    panels = sorted(C.PANEL_GROUPS, key=lambda g: -data['groups'][g]['depth_m'])
    zorder = ['base', 'cylinder_head_glow', 'air_filter', 'engine_oil', 'oil_cap', 'brake_front'] + panels
    # exploded z-order: panels by exploded depth, tracked components out in front of everything
    zexp = ['base', 'cylinder_head_glow'] + sorted(
        C.PANEL_GROUPS, key=lambda g: -data['groups'][g]['depth_exploded_m']) + \
        ['air_filter', 'engine_oil', 'oil_cap', 'brake_front']
    data['zorder_assembled'] = zorder
    data['zorder_exploded'] = zexp
    if C.opt('--occlusion'):
        tmp = os.path.join(C.BLEND_DIR, 'idmaps')
        os.makedirs(tmp, exist_ok=True)
        data['occlusion'] = occlusion([g for g in zorder if g != 'cylinder_head_glow'], tmp)
    with open(os.path.join(C.BLEND_DIR, 'explode.json'), 'w', encoding='utf-8') as f:
        json.dump(data, f, indent=1)
    bpy.ops.wm.save_as_mainfile(filepath=C.BLEND, compress=True)
    for g, v in data['groups'].items():
        print('EXPLODE %-13s dx=%+.4f dy=%+.4f scale=%.4f' % (g, v['dx'], v['dy'], v['scale']))
    for k, v in data['anchors'].items():
        print('ANCHOR  %-13s uv=%s' % (k, v['uv']))
    for g, v in data.get('occlusion', {}).items():
        print('OCCL    %-13s holdouts=%3d above=%3d own_vis=%6d mask=%6d' % (
            g, len(v['holdouts']), len(v['covered_by_higher']), v['own_visible_px'], v['mask_px']))


if __name__ == '__main__':
    main()
