"""Builds the working scene from the GLB: HD variant only, no text or logo, mirrored, flattened,
grouped into layers, front calipers split per side, procedural lookdev.

Usage:
    blender -b --factory-startup -P tools/welcome_render/02_prepare.py -- [--variant A]
Writes design_source/blender/motorcyclecare_hero.blend (scene without studio; see 03_scene.py).
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import bmesh
import bpy

import common as C
import lookdev

# Parts that exist on both sides of the bike in one mesh; the half on the camera side keeps the
# part name, the far half becomes '<part>.far' in the base group.
SPLIT_BY_SIDE = ('FrontBreak', 'FrontBrakePin1', 'FrontBrakePin2')


def split_by_side(meshes):
    near_sign = C.CAMERA_SIDE
    out = list(meshes)
    for o in [m for m in meshes if m['part'] in SPLIT_BY_SIDE]:
        bm = bmesh.new()
        bm.from_mesh(o.data)
        far = [f for f in bm.faces if f.calc_center_median().x * near_sign < 0]
        if not far or len(far) == len(bm.faces):
            bm.free()
            continue
        far_mesh = o.data.copy()
        far_obj = o.copy()
        far_obj.data = far_mesh
        bpy.context.scene.collection.objects.link(far_obj)
        far_obj['part'] = o['part'] + '.far'
        far_obj['group'] = 'base'
        # keep near faces in o, far faces in far_obj
        bmesh.ops.delete(bm, geom=far, context='FACES')
        bm.to_mesh(o.data)
        bm.free()
        bm2 = bmesh.new()
        bm2.from_mesh(far_mesh)
        near = [f for f in bm2.faces if f.calc_center_median().x * near_sign >= 0]
        bmesh.ops.delete(bm2, geom=near, context='FACES')
        bm2.to_mesh(far_mesh)
        bm2.free()
        out.append(far_obj)
    return out


def collections_by_group(meshes):
    sc = bpy.context.scene
    cols = {}
    for o in meshes:
        g = o['group']
        if g not in cols:
            cols[g] = bpy.data.collections.new('L_' + g)
            sc.collection.children.link(cols[g])
        for c in list(o.users_collection):
            c.objects.unlink(o)
        cols[g].objects.link(o)
    return cols


def main():
    argv = C.args()
    variant = argv[argv.index('--variant') + 1] if '--variant' in argv else 'B2'
    meshes = C.import_hd()
    meshes = split_by_side(meshes)
    collections_by_group(meshes)
    lookdev.apply(meshes, variant)
    bpy.context.scene['lookdev_variant'] = variant
    for img in list(bpy.data.images):
        if img.users == 0:
            bpy.data.images.remove(img)
    os.makedirs(C.BLEND_DIR, exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=C.BLEND, compress=True)
    print('PREPARED', len(meshes), 'meshes, variant', variant)


main()
