"""Renders from the working scene.

Usage (headless on design_source/blender/motorcyclecare_hero.blend), after `--`:
    --lookdev B,B2 [--engine CYCLES|EEVEE]   beauty preview per lookdev variant
    --exploded --pose B [--lift 1.0]         3D exploded pose preview with 25 % overscan (QA)
    --layers [--final] [--only a,b]          every layer pass, base passes, glow, floor shadows, beauty
                                             (--only: beauty, base, glow, shadows or group names)
    --reveal [--final] [--frames 1-144]      reveal orbit frames (transparent PNG)
Previews go to design_source/renders/preview, final passes to design_source/renders/final.
"""
import json
import os
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import bpy
from mathutils import Vector

import common as C
import lookdev
import studio

VARIANT = 'B2'


def render_to(path):
    sc = bpy.context.scene
    sc.render.filepath = path
    t = time.time()
    bpy.ops.render.render(write_still=True)
    dt = time.time() - t
    print('RENDERED %s in %.1f s' % (os.path.basename(path), dt))
    return dt


def explode_data():
    with open(os.path.join(C.BLEND_DIR, 'explode.json'), encoding='utf-8') as f:
        return json.load(f)


def lookdev_previews(variants, engine):
    sc = studio.setup_render(engine, preview=True)
    sc.camera = bpy.data.objects['FigureCam']
    times = {}
    for v in variants:
        lookdev.apply(C.bike_meshes(), v)
        times[v] = render_to(os.path.join(C.PREVIEW_DIR, f'lookdev_{v}_{engine.lower()}.png'))
    return times


def with_overscan(factor):
    """Widens the figure camera by `factor` around the same centre (for QA of exploded poses)."""
    sc = bpy.context.scene
    cam = bpy.data.objects['FigureCam'].data
    cam.sensor_width *= factor
    cam.shift_x /= factor
    cam.shift_y /= factor
    sc.render.resolution_x = round(sc.render.resolution_x * factor)
    sc.render.resolution_y = round(sc.render.resolution_y * factor)


def exploded_preview(pose, lift, overscan=1.25):
    sc = studio.setup_render('CYCLES', preview=True)
    sc.camera = bpy.data.objects['FigureCam']
    with_overscan(overscan)
    lookdev.apply(C.bike_meshes(), VARIANT)
    offsets = explode_data()['poses'][pose]
    for o in C.bike_meshes():
        if o['group'] in offsets:
            o.location = Vector(offsets[o['group']]) * lift
    return render_to(os.path.join(C.PREVIEW_DIR, f'exploded_{pose}_{int(lift * 100):03d}.png'))


# ----------------------------------------------------------------------------------- layer passes
def set_pass(visible, holdout=(), shadow_casters='all', floor=False):
    """visible: objects seen by the camera; holdout: objects cut out of the pass;
    shadow_casters: 'all' keeps every other object as an invisible shadow/reflection caster,
    'none' hides them completely (isolated pass)."""
    visible, holdout = set(visible), set(holdout)
    for o in C.bike_meshes():
        o.is_holdout = o in holdout
        if o in visible or o in holdout:
            o.hide_render = False
            o.visible_camera = True
        elif shadow_casters == 'all':
            o.hide_render = False
            o.visible_camera = False
        else:
            o.hide_render = True
    # the floor always bounces light onto the bike; it is seen by the camera only in shadow passes
    f = bpy.data.objects['ShadowCatcher']
    f.hide_render = False
    f.visible_camera = floor


def glow_light(on):
    name = 'GlowLight'
    ob = bpy.data.objects.get(name)
    if ob is None:
        cyl = [o for o in C.bike_meshes() if o['part'] == 'CylinderTop']
        lo, hi = C.bbox(cyl)
        target = Vector(((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, hi.z - 0.05))
        lt = bpy.data.lights.new(name, 'AREA')
        lt.shape = 'DISK'
        lt.size = 0.45
        lt.energy = 18.0
        lt.color = (1.0, 0.93, 0.84)
        ob = bpy.data.objects.new(name, lt)
        bpy.context.scene.collection.objects.link(ob)
        ob.location = target + Vector((0.55 * C.CAMERA_SIDE, -0.15, 0.45))
        C.look_at(ob, target)
    ob.hide_render = not on


def render_layers(final, only=None):
    """Renders every pass, or only the named ones (comma list of: beauty, base, glow, shadows, or a group)."""
    want = None if not only else set(only.split(','))

    def wanted(name):
        return want is None or name in want

    sc = studio.setup_render('CYCLES', preview=not final)
    sc.camera = bpy.data.objects['FigureCam']
    lookdev.apply(C.bike_meshes(), VARIANT)
    ex = explode_data()
    occ = ex['occlusion']
    out_dir = C.FINAL_DIR if final else os.path.join(C.PREVIEW_DIR, 'layers')
    os.makedirs(out_dir, exist_ok=True)
    meshes = C.bike_meshes()
    by_group = {}
    for o in meshes:
        by_group.setdefault(o['group'], []).append(o)
    by_part = {}
    for o in meshes:
        by_part.setdefault(o['part'], []).append(o)
    moving = [o for o in meshes if o['group'] in C.MOVING_GROUPS]
    glow_light(False)
    times = {}
    # beauty reference (assembled, with floor shadow)
    if wanted('beauty'):
        set_pass(meshes, floor=True)
        times['beauty'] = render_to(os.path.join(out_dir, 'beauty.png'))
    # base: with panels casting shadows / without panels
    if wanted('base'):
        set_pass(by_group['base'])
        times['base_shadowed'] = render_to(os.path.join(out_dir, 'base_shadowed.png'))
        set_pass(by_group['base'], shadow_casters='none')
        for o in moving:
            o.hide_render = True
        times['base_clean'] = render_to(os.path.join(out_dir, 'base_clean.png'))
    # moving layers
    for g in C.MOVING_GROUPS:
        if not wanted(g):
            continue
        hold = [o for p in occ[g]['holdouts'] for o in by_part[p]]
        set_pass(by_group[g], holdout=hold)
        times[g + '_ctx'] = render_to(os.path.join(out_dir, f'{g}_ctx.png'))
        set_pass(by_group[g], shadow_casters='none')
        times[g + '_iso'] = render_to(os.path.join(out_dir, f'{g}_iso.png'))
    # cylinder head under the extra light, panels removed
    if wanted('glow'):
        hold = [o for p in occ['cylinder_head_glow']['holdouts'] for o in by_part[p]]
        set_pass(by_part['CylinderTop'], holdout=hold)
        for o in moving:
            o.hide_render = True
        glow_light(True)
        times['cylinder_head_glow'] = render_to(os.path.join(out_dir, 'cylinder_head_glow.png'))
        glow_light(False)
    # floor shadow: assembled and with the selected pose applied in 3D
    if wanted('shadows'):
        set_pass([], floor=True)
        times['shadow_floor'] = render_to(os.path.join(out_dir, 'shadow_floor.png'))
        offsets = ex['poses'][ex['pose']]
        for o in meshes:
            if o['group'] in offsets and o['group'] in C.PANEL_GROUPS:
                o.location = Vector(offsets[o['group']])
        times['shadow_floor_open'] = render_to(os.path.join(out_dir, 'shadow_floor_open.png'))
        for o in meshes:
            o.location = (0, 0, 0)
    set_pass(meshes, floor=True)
    tf = os.path.join(out_dir, 'render_times.json')
    if os.path.exists(tf):
        with open(tf, encoding='utf-8') as f:
            times = {**json.load(f).get('seconds', {}), **times}
    with open(tf, 'w', encoding='utf-8') as f:
        json.dump({'variant': VARIANT, 'resolution': [sc.render.resolution_x, sc.render.resolution_y],
                   'samples': sc.cycles.samples, 'device': sc.cycles.device, 'seconds': times}, f, indent=1)


def render_reveal(final, frames=None):
    sc = studio.setup_render('CYCLES', preview=not final, width=1080 if final else 540)
    sc.cycles.samples = 128 if final else 48
    sc.camera = bpy.data.objects['RevealCam']
    lookdev.apply(C.bike_meshes(), VARIANT)
    set_pass(C.bike_meshes(), floor=True)
    glow_light(False)
    out_dir = os.path.join(C.FINAL_DIR if final else C.PREVIEW_DIR, 'reveal')
    os.makedirs(out_dir, exist_ok=True)
    first, last = sc.frame_start, sc.frame_end
    if frames:
        first, last = (int(v) for v in frames.split('-'))
    t0 = time.time()
    for f in range(first, last + 1):
        sc.frame_set(f)
        sc.render.filepath = os.path.join(out_dir, f'frame_{f:04d}.png')
        bpy.ops.render.render(write_still=True)
    print('REVEAL %d frames in %.1f s' % (last - first + 1, time.time() - t0))


def main():
    os.makedirs(C.PREVIEW_DIR, exist_ok=True)
    os.makedirs(C.FINAL_DIR, exist_ok=True)
    if C.opt('--lookdev'):
        lookdev_previews(C.opt('--lookdev').split(','), C.opt('--engine', 'CYCLES'))
    if C.opt('--exploded'):
        exploded_preview(C.opt('--pose', 'B'), float(C.opt('--lift', 1.0)))
    if C.opt('--layers'):
        render_layers(bool(C.opt('--final')), C.opt('--only'))
    if C.opt('--reveal'):
        render_reveal(bool(C.opt('--final')), C.opt('--frames'))


main()
