"""Adds studio lighting, shadow catcher, the figure camera and the reveal orbit camera to the
working scene.

Usage:
    blender -b design_source/blender/motorcyclecare_hero.blend -P tools/welcome_render/03_scene.py
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import bpy
from mathutils import Vector

import common as C
import studio

REVEAL_FPS = 60
REVEAL_SECONDS = 2.4


def bike_meshes():
    return [o for o in bpy.data.objects if o.type == 'MESH' and 'part' in o]


def clear_studio():
    for o in list(bpy.data.objects):
        if o.type in ('LIGHT', 'CAMERA', 'EMPTY') or o.name.startswith(('ShadowCatcher', 'NegativeFill')):
            bpy.data.objects.remove(o, do_unlink=True)


def cubic_bezier(x1, y1, x2, y2):
    """CSS-style cubic-bezier easing (same definition as Flutter's Cubic)."""
    def f(t):
        lo, hi = 0.0, 1.0
        for _ in range(60):
            m = (lo + hi) / 2
            x = 3 * x1 * m * (1 - m) ** 2 + 3 * x2 * m * m * (1 - m) + m ** 3
            lo, hi = (m, hi) if x < t else (lo, m)
        m = (lo + hi) / 2
        return 3 * y1 * m * (1 - m) ** 2 + 3 * y2 * m * m * (1 - m) + m ** 3
    return f


# Soft start (the clip begins on a still poster), long decelerating settle, no overshoot.
REVEAL_EASE = (0.25, 0.1, 0.1, 1.0)


def reveal_camera(fig):
    """Orbit camera keyed on every frame: starts low at the 3/4 front (yaw 50 deg, elevation 3 deg)
    and lands exactly on the figure camera on the last frame (same lens, shift and transform)."""
    sc = bpy.context.scene
    target = Vector(fig['target'])
    dist = fig['dist']
    cam = fig.data.copy()
    cam.name = 'RevealCam'
    ob = bpy.data.objects.new('RevealCam', cam)
    sc.collection.objects.link(ob)
    sc.frame_start = 1
    sc.frame_end = round(REVEAL_FPS * REVEAL_SECONDS)
    sc.render.fps = REVEAL_FPS
    f, r = studio.FIGURE, studio.REVEAL
    ease = cubic_bezier(*REVEAL_EASE)
    n = sc.frame_end - sc.frame_start
    for i in range(n + 1):
        e = ease(i / n)
        yaw = r['yaw_start'] + (f['yaw'] - r['yaw_start']) * e
        elev = r['elev_start'] + (f['elev'] - r['elev_start']) * e
        if i == n:
            ob.matrix_world = fig.matrix_world.copy()
        else:
            ob.location = C.camera_position(target, yaw, elev, dist)
            C.look_at(ob, target)
        frame = sc.frame_start + i
        ob.keyframe_insert('location', frame=frame)
        ob.keyframe_insert('rotation_euler', frame=frame)
    return ob


def main():
    clear_studio()
    meshes = bike_meshes()
    sc = studio.setup_render('CYCLES', preview=True)
    studio.setup_studio(meshes)
    fig = studio.setup_figure_camera(meshes, sc.render.resolution_x, sc.render.resolution_y)
    reveal_camera(fig)
    sc.camera = fig
    bpy.ops.wm.save_as_mainfile(filepath=C.BLEND, compress=True)
    print('SCENE camera dist %.2f m, shift %.3f %.3f' % (fig['dist'], fig.data.shift_x, fig.data.shift_y))


main()
