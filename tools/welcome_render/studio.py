"""Studio, lighting, cameras and render settings for the welcome figure."""
import math
import os

import bpy
import numpy as np
from mathutils import Vector

import common as C

FIGURE = dict(yaw=17.0, elev=6.0, lens=90.0, width_frac=0.80, center_y=0.47)
REVEAL = dict(yaw_start=50.0, elev_start=3.0)
ASPECT = 1.62  # figure box width / height
FINAL_W = 1650  # 3.0x: assembled bike about 1320 px wide
PREVIEW_W = 800


def all_vertices(meshes):
    out = []
    for o in meshes:
        me = o.data
        co = np.empty(len(me.vertices) * 3, dtype=np.float32)
        me.vertices.foreach_get('co', co)
        co = co.reshape(-1, 3)
        mw = np.array(o.matrix_world)
        co = co @ mw[:3, :3].T + mw[:3, 3]
        out.append(co)
    return np.concatenate(out)


def project(cam_obj, pts, res_x, res_y):
    """Projects world points to normalised frame coords (0..1, y down) and returns depth."""
    cam = cam_obj.data
    m = np.array(cam_obj.matrix_world.inverted())
    pc = pts @ m[:3, :3].T + m[:3, 3]
    z = -pc[:, 2]
    k = cam.lens / cam.sensor_width
    aspect = res_x / res_y
    x = pc[:, 0] / z * k + 0.5 - cam.shift_x
    y = 0.5 - pc[:, 1] / z * k * aspect + cam.shift_y * aspect
    return np.stack([x, y], 1), z


def setup_render(engine='CYCLES', preview=True, width=None):
    sc = bpy.context.scene
    w = width or (PREVIEW_W if preview else FINAL_W)
    sc.render.resolution_x = w
    sc.render.resolution_y = round(w / ASPECT)
    sc.render.resolution_percentage = 100
    sc.render.film_transparent = True
    sc.render.filter_size = 1.0
    sc.view_settings.view_transform = 'AgX'
    for look in ('AgX - Medium High Contrast', 'Medium High Contrast', 'AgX - Base Contrast', 'None'):
        try:
            sc.view_settings.look = look
            break
        except TypeError:
            continue
    sc.view_settings.exposure = 0.0
    sc.display_settings.display_device = 'sRGB'
    sc.render.image_settings.file_format = 'PNG'
    sc.render.image_settings.color_mode = 'RGBA'
    sc.render.image_settings.color_depth = '8'
    if engine == 'CYCLES':
        sc.render.engine = 'CYCLES'
        prefs = bpy.context.preferences.addons['cycles'].preferences
        # OptiX kernels need a newer NVIDIA driver than the one on the build machine (566.07);
        # CUDA is the default. Override with MC_CYCLES_DEVICE=OPTIX|CUDA|CPU.
        wanted = os.environ.get('MC_CYCLES_DEVICE', 'CUDA')
        for backend in ([wanted] if wanted != 'CPU' else []):
            try:
                prefs.compute_device_type = backend
                prefs.refresh_devices()
                gpus = [d for d in prefs.devices if d.type == backend]
                if gpus:
                    for d in prefs.devices:
                        d.use = d.type == backend
                    sc.cycles.device = 'GPU'
                    break
            except TypeError:
                continue
        sc.cycles.samples = 96 if preview else 384
        sc.cycles.use_adaptive_sampling = True
        sc.cycles.adaptive_threshold = 0.02 if preview else 0.008
        sc.cycles.use_denoising = True
        sc.cycles.denoiser = 'OPENIMAGEDENOISE'
        sc.cycles.film_transparent_glass = True
        sc.cycles.max_bounces = 10
        sc.cycles.glossy_bounces = 6
        sc.cycles.transmission_bounces = 8
        sc.cycles.transparent_max_bounces = 16
        sc.cycles.caustics_reflective = False
        sc.cycles.caustics_refractive = False
        sc.cycles.blur_glossy = 0.5
    else:
        sc.render.engine = 'BLENDER_EEVEE'
        sc.eevee.taa_render_samples = 64 if preview else 128
        sc.eevee.use_raytracing = True
        sc.eevee.use_shadows = True
        sc.eevee.use_fast_gi = True
    return sc


def _area(name, size, size_y, energy, loc, target, color=(1.0, 0.98, 0.95), spread=None):
    lt = bpy.data.lights.new(name, 'AREA')
    lt.shape = 'RECTANGLE'
    lt.size, lt.size_y = size, size_y
    lt.energy = energy
    lt.color = color
    if spread is not None:
        lt.spread = math.radians(spread)
    ob = bpy.data.objects.new(name, lt)
    bpy.context.scene.collection.objects.link(ob)
    ob.location = loc
    C.look_at(ob, target)
    return ob


def setup_studio(meshes):
    sc = bpy.context.scene
    lo, hi = C.bbox(meshes)
    center = (lo + hi) / 2
    floor_z = lo.z

    world = bpy.data.worlds.new('Studio')
    sc.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes['Background']
    bg.inputs['Color'].default_value = (0.72, 0.69, 0.65, 1.0)
    bg.inputs['Strength'].default_value = 0.28

    side = C.CAMERA_SIDE  # camera side of the bike along X
    lights = [
        # key: large soft box overhead, slightly toward the camera side
        _area('Key', 3.2, 1.8, 75, Vector((side * 0.7, 0.0, hi.z + 2.4)), center + Vector((0, 0, -0.2)),
              spread=90),
        # vertical strip boxes: long reflection lines along paint and metal
        _area('StripRear', 0.35, 2.6, 17, Vector((side * 2.6, 2.9, center.z + 0.4)), center, spread=60),
        _area('StripFront', 0.35, 2.6, 22, Vector((side * 2.4, -3.1, center.z + 0.5)), center, spread=60),
        # low fill from the camera direction
        _area('Fill', 4.0, 1.4, 12, Vector((side * 5.0, -1.2, floor_z + 0.5)), center, spread=120),
    ]
    for ob in lights:
        if ob.name.startswith('Strip'):
            # stand the strip upright: long side vertical
            ob.rotation_euler.rotate_axis('Z', math.radians(90))

    # negative fill: a dark card above the tail on the camera side gives the tail a dark reflection,
    # so its outline does not dissolve into the light backdrop
    bpy.ops.mesh.primitive_plane_add(size=1, location=(side * 1.6, hi.y + 0.6, hi.z + 0.7))
    card = bpy.context.active_object
    card.name = 'NegativeFill'
    card.scale = (2.2, 1.4, 1)
    C.look_at(card, Vector((0, hi.y - 0.3, center.z + 0.3)))
    card.rotation_euler.rotate_axis('X', 3.14159)
    mat = bpy.data.materials.new('MC_NegativeFill')
    mat.use_nodes = True
    mat.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value = (0.0, 0.0, 0.0, 1)
    mat.node_tree.nodes['Principled BSDF'].inputs['Roughness'].default_value = 1.0
    card.data.materials.append(mat)
    card.visible_camera = False
    card.visible_shadow = False

    bpy.ops.mesh.primitive_plane_add(size=30, location=(0, 0, floor_z))
    floor = bpy.context.active_object
    floor.name = 'ShadowCatcher'
    floor.is_shadow_catcher = True
    return dict(center=center, floor_z=floor_z, lights=lights, floor=floor)


def setup_figure_camera(meshes, res_x, res_y, name='FigureCam', yaw=None, elev=None):
    sc = bpy.context.scene
    cam = bpy.data.cameras.new(name)
    cam.lens = FIGURE['lens']
    cam.sensor_fit = 'HORIZONTAL'
    cam.sensor_width = 36.0
    cam.clip_start, cam.clip_end = 0.5, 60
    ob = bpy.data.objects.new(name, cam)
    sc.collection.objects.link(ob)
    lo, hi = C.bbox(meshes)
    target = (lo + hi) / 2
    pts = all_vertices(meshes)
    pts = pts[:: max(1, len(pts) // 200000)]
    yaw = FIGURE['yaw'] if yaw is None else yaw
    elev = FIGURE['elev'] if elev is None else elev
    dist = 9.0
    for _ in range(6):
        ob.location = C.camera_position(target, yaw, elev, dist)
        C.look_at(ob, target)
        bpy.context.view_layer.update()
        uv, _ = project(ob, pts, res_x, res_y)
        width = uv[:, 0].max() - uv[:, 0].min()
        dist = float(dist * width / FIGURE['width_frac'])
    ob.location = C.camera_position(target, yaw, elev, dist)
    C.look_at(ob, target)
    bpy.context.view_layer.update()
    uv, _ = project(ob, pts, res_x, res_y)
    # centre horizontally and place the bike's vertical centre at center_y with lens shift
    cx = (uv[:, 0].max() + uv[:, 0].min()) / 2
    cy = (uv[:, 1].max() + uv[:, 1].min()) / 2
    cam.shift_x = cx - 0.5
    cam.shift_y = (FIGURE['center_y'] - cy) * res_y / res_x
    sc.camera = ob
    ob['target'] = list(target)
    ob['dist'] = float(dist)
    return ob
