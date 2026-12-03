"""Realistic renders of the welcome bike for the auth pages and the owner dashboard.

* auth_login: one image for every auth page (Log in, Create account, Reset password): the whole bike, 3/4
  front-left (close-ups of single parts were hard to recognise as a motorcycle at this size). The pages share
  it as a Hero, so it stays still between them. No floor shadow: the hero's hairline cuts the bike.
* dash_sport: the owner dashboard's dark hero (assets/bikes/sport.webp, picked by the catalog's motorcycle
  type): the whole bike 3/4 front-right, facing right, a little from above, lit for a dark background (soft key
  from the front-left, a strong cool rim from the back-right, a gentle fill, the headlight on) with silver
  paint, and a soft contact shadow under the tyres. The hero draws its own glow behind it.

Same working scene and lookdev (B2) as the welcome figure, with a camera of its own. auth_login keeps the
high-key studio saved in the .blend, with a lower-contrast look, a little more exposure and a soft fill from the
camera; the dark shots switch that studio off for a rig of their own and repaint the bodywork silver for the
shot only (nothing is saved). The floor still bounces light; the camera sees it only in the shadow pass.

Two halves in one file:

* Run with Python 3 (Pillow + numpy): the driver. It starts Blender headless once for all requested shots,
  then cleans the alpha, exports the WebP assets, checks them and writes the contact sheet.

      python tools/auth_render/render_heroes.py --preview --blender "C:/Program Files/Blender Foundation/Blender 5.2/blender.exe"
      python tools/auth_render/render_heroes.py --final   --blender "..."
      options: --only auth_login,dash_sport   --export-only (reuse the render already made)

* Run inside Blender (started by the driver):

      blender -b design_source/blender/motorcyclecare_hero.blend -P tools/auth_render/render_heroes.py -- \
          --render auth_login --quality preview --out design_source/renders/auth/preview

The source model and the .blend are never modified: nothing is saved.
"""
import json
import math
import os
import subprocess
import sys
import time
import warnings

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, '..', '..'))
WELCOME_TOOLS = os.path.join(ROOT, 'tools', 'welcome_render')
BLEND = os.path.join(ROOT, 'design_source', 'blender', 'motorcyclecare_hero.blend')
RENDER_DIR = os.path.join(ROOT, 'design_source', 'renders', 'auth')
ASSETS = os.path.join(ROOT, 'assets')
SHEET = os.path.join(ROOT, '.review', 'auth_render_sheet.png')
DEFAULT_BLENDER = r'C:\Program Files\Blender Foundation\Blender 5.2\blender.exe'

STUDIO = (0xF3, 0xEE, 0xE8)
# The dashboard's dark hero and the glow behind the bike (lib/screens/owner/dashboard_theme.dart, DashColors).
HERO_DARK = (0x1D, 0x1E, 0x1C)
HERO_GLOW = (0x2C, 0x2D, 0x2A)
WEBP = dict(quality=88, alpha_quality=100, method=6)
LOOKDEV = 'B2'

# preview: half resolution (1.5 px per dp), few samples; final: 3.0x.
QUALITY = {
    'preview': dict(scale=1.5, samples=64, threshold=0.03),
    'final': dict(scale=3, samples=384, threshold=0.008),
}

# Budgets per asset folder (and at most 200 KB per file).
BUDGETS = {'auth': 1.4 * 1024 * 1024, 'bikes': 1024 * 1024}

# Softer than the welcome figure (which uses AgX 'Medium High Contrast'): highlights stay off white,
# shadows off black.
LOOKS = ('AgX - Base Contrast', 'Base Contrast', 'None')
EXPOSURE = 0.08
FILL_PER_M2 = 4.0  # camera fill, W per square metre of camera distance

# Where the auth hero shows the image: the text column takes the left of the screen, so only the image's left
# part is in view (VISIBLE_W of its width); the rest runs off the right edge of the screen. The image also
# reaches BELOW_HAIRLINE of its height under the hero's bottom hairline (lib/screens/auth/auth_kit.dart,
# AuthHero). The dashboard shows its images whole (a shot's 'visible' is 1.0).
VISIBLE_W = 0.67
BELOW_HAIRLINE = 0.07

# Dark hero rig (dash_* shots), placed around the camera: watts of the soft key (front-left of the picture),
# the cool rim (behind the bike, on the right of the picture) and the fill (from the camera, a little right);
# the world dims to DARK_WORLD so the paint reflects a dark room, not the studio.
DARK_KEY_W = 130
DARK_RIM_W = 420
DARK_FILL_W = 12
DARK_WORLD = 0.02
DARK_LOOK = ('AgX - Medium High Contrast', 'Medium High Contrast', 'None')
# Silver bodywork for the dark hero (sRGB), and the headlight's light (W/m2-ish emission strength).
SILVER = dict(base=(0.62, 0.63, 0.64), metal=0.6, rough=(0.18, 0.26), coat=1.0, coat_rough=0.05)
HEADLIGHT = dict(color=(0.88, 0.94, 1.0), strength=3.0)
# Parts hidden in the dark shots (the rear number plate has no text, but plates have no place in the hero).
DARK_HIDE = ('LicensePlate',)

# Contact shadow (shots with 'shadow'): the shadow pass is kept only within SHADOW_REACH (share of the image height)
# under the bike's silhouette, softened, faded at the image edges and lightened to SHADOW_STRENGTH, so it
# reads as the bike standing on the studio floor, not as a grey band.
SHADOW_STRENGTH = 0.6
SHADOW_REACH = 0.05
SHADOW_SOFTEN = 0.012
SHADOW_FEATHER = 0.04  # share of the image width faded out at each edge

# Camera shots. 'side' is the side of the bike the camera is on along X (+1: the bike's left, the front on the
# left of the picture; -1: its right, the bike facing right); yaw > 0 turns the camera toward the front (-Y), elev
# lifts it. 'place' frames the subject's projection in the normalized image (0..1, y up): its left edge at `left`,
# its lowest point at `bottom` (the front wheel stands there), at most `top` high and reaching at most `right`.
# 'visible' is the share of the image width the app shows (the rest is cut by the screen edge). 'asset' is the
# folder under assets/ and the file name; 'size_dp' the image size in dp (exported at 2.0x and 3.0x). 'dark'
# shots use the dark hero rig and the silver paint.
_WHOLE_BIKE = dict(target=(0.0, -0.3, 0.62), yaw=45, elev=10, lens=70, subject=None, side=1,
                   place=dict(left=0.04, bottom=0.055, top=0.9, right=1.2), visible=VISIBLE_W, dark=False)
SHOTS = {
    'auth_login': dict(
        _WHOLE_BIKE,
        label='Whole bike, 3/4 front-left (every auth page)',
        asset=('auth', 'auth_login'), size_dp=(240, 230), shadow=False,
    ),
    'dash_sport': dict(
        _WHOLE_BIKE,
        target=(0.0, -0.25, 0.6), yaw=50, elev=16, lens=60, side=-1,
        # the whole bike in the picture, with floor under the front tyre for the shadow
        place=dict(left=0.03, bottom=0.075, top=0.97, right=0.97), visible=1.0, dark=True,
        label='Dark hero, 3/4 front-right (sport)',
        asset=('bikes', 'sport'), size_dp=(208, 216), shadow=True,
    ),
}


def shot_names(only):
    names = list(SHOTS)
    if only:
        wanted = only.split(',')
        unknown = [n for n in wanted if n not in SHOTS]
        if unknown:
            sys.exit(f'unknown shot(s): {unknown}')
        names = wanted
    return names


def pixel_size(quality, name):
    s = QUALITY[quality]['scale']
    w, h = SHOTS[name]['size_dp']
    return round(w * s), round(h * s)


def asset_paths(name):
    """{scale: path} of a shot's exported WebP files."""
    folder, file = SHOTS[name]['asset']
    return {2: os.path.join(ASSETS, folder, f'{file}.webp'), 3: os.path.join(ASSETS, folder, '3.0x', f'{file}.webp')}


# ============================================================================================== Blender side
def blender_main(argv):
    import bpy
    from bpy_extras.object_utils import world_to_camera_view
    from mathutils import Vector

    sys.path.insert(0, WELCOME_TOOLS)
    import common as C
    import lookdev
    import studio

    def arg(name, default=None):
        return argv[argv.index(name) + 1] if name in argv else default

    names = arg('--render').split(',')
    quality = arg('--quality', 'preview')
    out_dir = arg('--out')
    q = QUALITY[quality]
    w, h = pixel_size(quality, names[0])
    os.makedirs(out_dir, exist_ok=True)

    # the welcome render settings (Cycles GPU, AgX, film transparent, denoise), then the auth adjustments
    sc = studio.setup_render('CYCLES', preview=quality == 'preview', width=w)
    for look in LOOKS:
        try:
            sc.view_settings.look = look
            break
        except TypeError:
            continue
    sc.view_settings.exposure = EXPOSURE
    sc.cycles.samples = q['samples']
    sc.cycles.adaptive_threshold = q['threshold']
    print('SETTINGS', json.dumps({'device': sc.cycles.device, 'look': sc.view_settings.look,
                                  'view': sc.view_settings.view_transform, 'samples': sc.cycles.samples,
                                  'resolution': [w, h]}))

    meshes = C.bike_meshes()
    mats = lookdev.apply(meshes, LOOKDEV)
    for o in meshes:
        o.hide_render = False
        o.visible_camera = True
        o.is_holdout = False
    floor = bpy.data.objects['ShadowCatcher']
    floor.hide_render = False
    floor.visible_camera = False  # it bounces light; the camera sees it only in the shadow pass

    # checks at the source: every surface has a lookdev material, nothing carries text or a logo
    bad = sorted({(o['part'], s.material.name if s.material else None)
                  for o in meshes for s in o.material_slots if not s.material or not s.material.name.startswith('MC_')})
    print('MATERIAL_CHECK ' + json.dumps(bad))
    words = [o.name for o in bpy.data.objects if any(k in o.name.lower() for k in ('text', 'logo'))]
    textures = sorted({n.image.name for m in bpy.data.materials if m.node_tree and m.users
                       for n in m.node_tree.nodes if n.type == 'TEX_IMAGE' and n.image})
    print('TEXT_CHECK ' + json.dumps({'objects': words, 'textures_in_use': textures}))

    cam_data = bpy.data.cameras.new('AuthCam')
    cam_data.sensor_fit = 'HORIZONTAL'
    cam_data.sensor_width = 36.0
    cam_data.clip_start, cam_data.clip_end = 0.1, 60
    cam = bpy.data.objects.new('AuthCam', cam_data)
    sc.collection.objects.link(cam)
    sc.camera = cam

    fill_data = bpy.data.lights.new('AuthFill', 'AREA')
    fill_data.shape = 'RECTANGLE'
    fill_data.size, fill_data.size_y = 2.4, 1.6
    fill_data.color = (1.0, 0.98, 0.95)
    fill = bpy.data.objects.new('AuthFill', fill_data)
    sc.collection.objects.link(fill)

    # the dark hero: its own rig instead of the studio saved in the .blend, silver paint, the headlight on
    studio_rig = [o for o in bpy.data.objects if o.type == 'LIGHT' and o is not fill] + \
        [o for o in bpy.data.objects if o.name == 'NegativeFill']

    def area(name, size, size_y, color):
        d = bpy.data.lights.new(name, 'AREA')
        d.shape = 'RECTANGLE'
        d.size, d.size_y = size, size_y
        d.color = color
        ob = bpy.data.objects.new(name, d)
        sc.collection.objects.link(ob)
        return ob

    dark_key = area('DarkKey', 1.6, 1.2, (1.0, 0.97, 0.93))
    dark_rim = area('DarkRim', 0.4, 2.2, (0.82, 0.9, 1.0))
    dark_fill = area('DarkFill', 3.0, 2.0, (0.95, 0.97, 1.0))
    dark_rig = [dark_key, dark_rim, dark_fill]
    world_bg = sc.world.node_tree.nodes['Background'] if sc.world and sc.world.use_nodes else None
    paint = mats['paint'].node_tree.nodes
    paint_bsdf = paint['Principled BSDF']
    paint_range = next(n for n in paint if n.type == 'MAP_RANGE')
    led = mats['led'].node_tree.nodes['Principled BSDF']
    hidden = [o for o in meshes if o['part'] in DARK_HIDE]

    def remember(sock):
        v = sock.default_value
        return tuple(v) if hasattr(v, '__len__') else v

    saved = dict(
        look=sc.view_settings.look, exposure=sc.view_settings.exposure,
        world=(remember(world_bg.inputs['Color']), world_bg.inputs['Strength'].default_value) if world_bg else None,
        paint={k: remember(paint_bsdf.inputs[k]) for k in ('Base Color', 'Metallic', 'Coat Weight', 'Coat Roughness')},
        paint_range=(paint_range.inputs['To Min'].default_value, paint_range.inputs['To Max'].default_value),
        led={k: remember(led.inputs[k]) for k in ('Emission Color', 'Emission Strength')},
    )

    def style(dark):
        for o in studio_rig:
            o.hide_render = dark
        for o in dark_rig:
            o.hide_render = not dark
        fill.hide_render = dark
        for o in hidden:
            o.hide_render = dark
        if dark:
            for look in DARK_LOOK:
                try:
                    sc.view_settings.look = look
                    break
                except TypeError:
                    continue
            sc.view_settings.exposure = 0.0
            if world_bg:
                world_bg.inputs['Color'].default_value = (0.5, 0.52, 0.55, 1.0)
                world_bg.inputs['Strength'].default_value = DARK_WORLD
            paint_bsdf.inputs['Base Color'].default_value = (*lookdev.srgb_to_linear(SILVER['base']), 1.0)
            paint_bsdf.inputs['Metallic'].default_value = SILVER['metal']
            paint_bsdf.inputs['Coat Weight'].default_value = SILVER['coat']
            paint_bsdf.inputs['Coat Roughness'].default_value = SILVER['coat_rough']
            paint_range.inputs['To Min'].default_value, paint_range.inputs['To Max'].default_value = SILVER['rough']
            led.inputs['Emission Color'].default_value = (*HEADLIGHT['color'], 1.0)
            led.inputs['Emission Strength'].default_value = HEADLIGHT['strength']
        else:
            sc.view_settings.look = saved['look']
            sc.view_settings.exposure = saved['exposure']
            if world_bg:
                world_bg.inputs['Color'].default_value, world_bg.inputs['Strength'].default_value = saved['world']
            for k, v in saved['paint'].items():
                paint_bsdf.inputs[k].default_value = v
            paint_range.inputs['To Min'].default_value, paint_range.inputs['To Max'].default_value = saved['paint_range']
            for k, v in saved['led'].items():
                led.inputs[k].default_value = v

    times = {}
    for name in names:
        shot = SHOTS[name]
        w, h = pixel_size(quality, name)
        sc.render.resolution_x, sc.render.resolution_y = w, h
        cam_data.lens = shot['lens']
        cam_data.shift_x = cam_data.shift_y = 0
        target = Vector(shot['target'])
        yaw, el = math.radians(shot['yaw']), math.radians(shot['elev'])
        side = shot['side'] * C.CAMERA_SIDE
        view = Vector((side * math.cos(yaw) * math.cos(el), -math.sin(yaw) * math.cos(el), math.sin(el)))
        style(shot['dark'])
        subject = meshes if shot['subject'] is None else [o for o in meshes if o['part'] in shot['subject']]
        pts = []
        for o in subject:
            vs = o.data.vertices
            step = max(1, len(vs) // 400)
            mw = o.matrix_world
            pts += [mw @ vs[i].co for i in range(0, len(vs), step)]

        def place_camera(dist):
            cam.location = target + view * dist
            cam.rotation_euler = (target - cam.location).to_track_quat('-Z', 'Y').to_euler()
            bpy.context.view_layer.update()

        def bounds():
            uv = [world_to_camera_view(sc, cam, p) for p in pts]
            xs, ys = [p.x for p in uv], [p.y for p in uv]
            return min(xs), max(xs), min(ys), max(ys)

        pl = shot['place']
        dist = 5.0
        place_camera(dist)
        for _ in range(6):
            x0, x1, y0, y1 = bounds()
            dist *= max((x1 - x0) / (pl['right'] - pl['left']), (y1 - y0) / (pl['top'] - pl['bottom']))
            place_camera(dist)
        for _ in range(4):
            x0, x1, y0, y1 = bounds()
            cam_data.shift_x += x0 - pl['left']
            cam_data.shift_y += (y0 - pl['bottom']) * h / w
            bpy.context.view_layer.update()
        x0, x1, y0, y1 = bounds()
        print(f'FRAME {name}: dist {dist:.2f} m, shift {cam_data.shift_x:.3f}/{cam_data.shift_y:.3f}, '
              f'subject x {x0:.2f}..{x1:.2f} y {y0:.2f}..{y1:.2f}, look {sc.view_settings.look}')

        # soft fill from just above the camera
        fill.location = cam.location + Vector((0, 0, 0.25 * dist))
        fill.rotation_euler = (target - fill.location).to_track_quat('-Z', 'Y').to_euler()
        fill_data.energy = FILL_PER_M2 * dist * dist
        if shot['dark']:
            # around the camera: f toward the bike, r to the right of the picture
            f = (target - cam.location).normalized()
            r = f.cross(Vector((0, 0, 1))).normalized()
            up = Vector((0, 0, 1))
            for ob, pos, watts in ((dark_key, target - f * 2.2 - r * 2.2 + up * 1.8, DARK_KEY_W),
                                   (dark_rim, target + f * 2.4 + r * 1.6 + up * 1.2, DARK_RIM_W),
                                   (dark_fill, target - f * 4.0 + r * 0.8 + up * 0.4, DARK_FILL_W)):
                ob.location = pos
                ob.rotation_euler = (target - pos).to_track_quat('-Z', 'Y').to_euler()
                ob.data.energy = watts

        sc.render.filepath = os.path.join(out_dir, f'{name}.png')
        t = time.time()
        bpy.ops.render.render(write_still=True)
        if shot['shadow']:
            # shadow pass: the bike still casts shadows and bounces light but is not seen; the floor is
            for o in meshes:
                o.visible_camera = False
            floor.visible_camera = True
            sc.render.filepath = os.path.join(out_dir, f'{name}_shadow.png')
            bpy.ops.render.render(write_still=True)
            for o in meshes:
                o.visible_camera = True
            floor.visible_camera = False
        times[name] = round(time.time() - t, 1)
        print(f'RENDERED {name} in {times[name]} s')
    print('RENDER_TIMES ' + json.dumps(times))


# ============================================================================================== driver side
def run_blender(blender, names, quality, out_dir):
    cmd = [blender, '-b', BLEND, '--factory-startup', '-P', os.path.abspath(__file__), '--',
           '--render', ','.join(names), '--quality', quality, '--out', out_dir]
    p = subprocess.run(cmd, capture_output=True, text=True, encoding='utf-8', errors='replace')
    times, checks = {}, {}
    for line in p.stdout.splitlines():
        if line.startswith(('FRAME', 'SETTINGS', 'RENDERED', 'Error', 'Traceback')) or 'Error:' in line:
            print('   ', line)
        for key in ('MATERIAL_CHECK', 'TEXT_CHECK'):
            if line.startswith(key + ' '):
                checks[key] = json.loads(line[len(key) + 1:])
        if line.startswith('RENDER_TIMES '):
            times = json.loads(line[len('RENDER_TIMES '):])
    if p.returncode != 0 or not times:
        print(p.stdout[-3000:])
        print(p.stderr[-3000:])
        sys.exit('Blender failed')
    return times, checks


def _np():
    import numpy as np
    from PIL import Image
    return np, Image


def _resize_rgba(Image, img, size):
    """Resizes with premultiplied alpha, so no dark or light fringe appears at the edges."""
    return img.convert('RGBa').resize(size, Image.LANCZOS).convert('RGBA')


def _smooth(np, e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0, 1)
    return t * t * (3 - 2 * t)


def contact_shadow(np, bike_alpha, shadow_alpha):
    """The shadow pass's alpha, kept only just under the bike (its silhouette smeared a little downward and
    blurred) and faded at the image edges: the broad shadow of the overhead softbox goes."""
    from PIL import Image, ImageFilter
    h, w = bike_alpha.shape
    solid = (bike_alpha > 0.5).astype(np.float64)
    reach = max(1, round(SHADOW_REACH * h))
    smear = solid.copy()
    for dy in range(1, reach + 1):
        smear[dy:] = np.maximum(smear[dy:], solid[:-dy] * (1 - dy / (reach + 1)))
    img = Image.fromarray(np.round(smear * 255).astype(np.uint8))
    near = np.asarray(img.filter(ImageFilter.GaussianBlur(SHADOW_SOFTEN * h))).astype(np.float64) / 255
    yy = np.arange(h, dtype=np.float64)[:, None]
    xx = np.arange(w, dtype=np.float64)[None, :]
    edge = _smooth(np, 0, SHADOW_FEATHER * w, np.minimum(np.minimum(xx, w - 1 - xx), np.minimum(yy, h - 1 - yy)))
    return np.clip(shadow_alpha * near * edge * SHADOW_STRENGTH, 0, 1)


def finish(name, quality, out_dir):
    """Cleans the render's alpha, puts the bike over its contact shadow (shots with one), then sizes it for
    3.0x and 2.0x. Returns {scale: RGBA image}."""
    np, Image = _np()
    from PIL import ImageFilter
    a = np.asarray(Image.open(os.path.join(out_dir, f'{name}.png')).convert('RGBA')).astype(np.float64)
    alpha = a[..., 3] / 255
    alpha[alpha < 4 / 255] = 0  # denoiser residue
    # faint specks with nothing solid around them (denoiser residue in the frame corners); the bike's own
    # soft edge always has a solid pixel within 2 px
    near = np.asarray(Image.fromarray(np.round(alpha * 255).astype(np.uint8)).filter(ImageFilter.MaxFilter(5)))
    alpha[(alpha < 0.3) & (near < 0.5 * 255)] = 0
    rgb = a[..., :3]
    if SHOTS[name]['shadow']:
        sh = np.asarray(Image.open(os.path.join(out_dir, f'{name}_shadow.png')).convert('RGBA')).astype(np.float64)
        shadow = contact_shadow(np, alpha, sh[..., 3] / 255)
        # the bike over a black shadow, back to straight alpha
        out_a = alpha + shadow * (1 - alpha)
        rgb = rgb * (alpha / np.maximum(out_a, 1e-6))[..., None]
        alpha = out_a
        alpha[alpha < 2 / 255] = 0
    a = np.dstack([rgb, alpha * 255])
    a[alpha <= 0, :3] = 0
    src = Image.fromarray(np.clip(np.round(a), 0, 255).astype(np.uint8), 'RGBA')
    out = {}
    w, h = SHOTS[name]['size_dp']
    for s in (3, 2):
        size = (w * s, h * s)
        out[s] = src if src.size == size else _resize_rgba(Image, src, size)
    return out


def export(name, images):
    paths = asset_paths(name)
    sizes = {}
    for s, img in images.items():
        os.makedirs(os.path.dirname(paths[s]), exist_ok=True)
        img.save(paths[s], 'WEBP', **WEBP)
        sizes[s] = os.path.getsize(paths[s])
    return sizes


def verify(names):
    """Budget, size, magenta (missing texture), halo and edge checks on the exported WebP files.
    Returns ({folder: total bytes}, problems)."""
    np, Image = _np()
    problems = []
    totals = {}
    for folder, budget in BUDGETS.items():
        total = 0
        for root, _, files in os.walk(os.path.join(ASSETS, folder)):
            for f in files:
                total += os.path.getsize(os.path.join(root, f))
        totals[folder] = total
        if total > budget:
            problems.append(f'assets/{folder} total {total / 1024:.0f} KB > {budget / 1024 / 1024:.1f} MB')
    for name in names:
        shot = SHOTS[name]
        shadow = shot['shadow']
        for s, path in asset_paths(name).items():
            size = os.path.getsize(path)
            if size > 200 * 1024:
                problems.append(f'{path}: {size / 1024:.0f} KB > 200 KB')
            a = np.asarray(Image.open(path).convert('RGBA')).astype(np.float64) / 255
            want = (SHOTS[name]['size_dp'][0] * s, SHOTS[name]['size_dp'][1] * s)
            if (a.shape[1], a.shape[0]) != want:
                problems.append(f'{path}: {a.shape[1]}x{a.shape[0]}, expected {want}')
            rgb, al = a[..., :3], a[..., 3]
            magenta = (rgb[..., 0] > 0.8) & (rgb[..., 1] < 0.25) & (rgb[..., 2] > 0.8) & (al > 0.5)
            if magenta.sum() > 0:
                problems.append(f'{path}: {int(magenta.sum())} magenta pixels (missing texture)')
            # halo: a semi-transparent edge pixel much lighter than the solid pixels next to it (not for the dark
            # shots: their rim light makes the edge the lightest part on purpose)
            lum = rgb @ np.array([0.2126, 0.7152, 0.0722])
            solid = al > 0.95
            pad = np.pad(np.where(solid, lum, np.nan), 2, constant_values=np.nan)
            stack = np.stack([pad[dy:dy + al.shape[0], dx:dx + al.shape[1]] for dy in range(5) for dx in range(5)])
            with np.errstate(all='ignore'), warnings.catch_warnings():
                warnings.simplefilter('ignore', RuntimeWarning)
                near = np.nanmax(stack, axis=0)
            edge = (al > 0.05) & (al < 0.6) & ~np.isnan(near)
            halo = edge & (lum > near + 0.25)
            if not shot['dark'] and edge.sum() and halo.sum() / edge.sum() > 0.01:
                problems.append(f'{path}: light halo on {halo.sum() / edge.sum():.1%} of the edge')
            # the edges in view: top and left, the bottom too where no hairline cuts the image, and the right when
            # the image is shown whole
            shown = al.shape[0] if shadow else round(al.shape[0] * (1 - BELOW_HAIRLINE))
            seen_w = round(al.shape[1] * shot['visible'])
            edges = [al[0, :seen_w].max(), al[:shown, 0].max()] + ([al[-1, :seen_w].max()] if shadow else []) +                 ([al[:, -1].max()] if shot['visible'] >= 1 else [])
            if max(edges) > 0.02:
                problems.append(f'{path}: the image touches an edge that is in view (a hard cut)')
    return totals, problems


def contact_sheet(names, quality):
    np, Image = _np()
    from PIL import ImageDraw, ImageFont
    sizes = {n: (SHOTS[n]['size_dp'][0] * 3, SHOTS[n]['size_dp'][1] * 3) for n in names}
    pad, label_h = 36, 64
    th = max(h for _, h in sizes.values())
    zh = th // 2
    sheet = Image.new('RGB', (pad + sum(w + pad for w, _ in sizes.values()), pad + label_h + th + pad + zh + pad),
                      STUDIO)
    draw = ImageDraw.Draw(sheet)
    try:
        font = ImageFont.truetype(os.path.join(ROOT, 'assets', 'fonts', 'PlusJakartaSans-SemiBold.ttf'), 26)
    except OSError:
        font = ImageFont.load_default()
    accent = (0xE2, 0x62, 0x2B)  # AppColors.accent at 0.28 over the page: the hero disc
    peach = tuple(int(round(STUDIO[i] * 0.72 + accent[i] * 0.28)) for i in range(3))
    x = pad
    for name in names:
        w3, h3 = sizes[name]
        shot = SHOTS[name]
        shadow = shot['shadow']
        y = pad + label_h
        draw.text((x, pad), f'{name} ({quality})', fill=(0x1E, 0x1A, 0x17), font=font)
        draw.text((x, pad + 30), shot['label'], fill=(0x6F, 0x68, 0x62), font=font)
        if shot['dark']:
            # the dashboard's dark hero with its glow (about 60 % of a phone's width around the bike's middle)
            yy, xx = np.mgrid[0:h3, 0:w3].astype(np.float64)
            t = np.clip(np.hypot(xx - w3 / 2, yy - h3 / 2) / (0.9 * w3), 0, 1)
            mix = (1 - t * t * (3 - 2 * t))[..., None]
            tile = Image.fromarray(np.round(np.array(HERO_DARK) * (1 - mix) + np.array(HERO_GLOW) * mix)
                                   .astype(np.uint8), 'RGB')
        else:
            tile = Image.new('RGB', (w3, h3), STUDIO)
            d = ImageDraw.Draw(tile)
            # the auth hero disc: 190/232 of the image height across, centred 90/240 in and 100/230 down
            r = 95 / 232 * h3
            cx, cy = 90 / 240 * w3, 100 / 230 * h3
            d.ellipse((cx - r, cy - r, cx + r, cy + r), fill=peach)
        img = Image.open(asset_paths(name)[3]).convert('RGBA')
        tile.paste(img, (0, 0), img)
        # what the hero does not show: right of the visible share, under the hairline (auth only)
        veil = Image.new('RGBA', (w3, h3), (0, 0, 0, 0))
        vd = ImageDraw.Draw(veil)
        vx, vy = int(w3 * shot['visible']), h3 if shadow else int(h3 * (1 - BELOW_HAIRLINE))
        if vx < w3:
            vd.rectangle((vx, 0, w3, h3), fill=STUDIO + (170,))
        if not shadow:
            vd.rectangle((0, vy, vx, h3), fill=STUDIO + (170,))
            vd.line((0, vy, vx, vy), fill=(0xCF, 0xC3, 0xB5, 255), width=3)
        tile = Image.alpha_composite(tile.convert('RGBA'), veil).convert('RGB')
        sheet.paste(tile, (x, y))
        draw.rectangle((x, y, x + w3 - 1, y + h3 - 1), outline=(0xCF, 0xC3, 0xB5))
        # 1:1 pixels at 2x zoom from the busiest part of the visible area (sharpness check)
        a = np.asarray(img.convert('L')).astype(float)
        cw, ch = w3 // 4, zh // 2
        best, bx, by = -1, 0, 0
        for yy in range(0, vy - ch, ch // 2):
            for xx in range(0, int(w3 * shot['visible']) - cw, cw // 2):
                v = a[yy:yy + ch, xx:xx + cw].std()
                if v > best:
                    best, bx, by = v, xx, yy
        crop = Image.new('RGB', (cw, ch), HERO_DARK if shot['dark'] else STUDIO)
        part = img.crop((bx, by, bx + cw, by + ch))
        crop.paste(part, (0, 0), part)
        sheet.paste(crop.resize((cw * 2, ch * 2), Image.NEAREST), (x, y + h3 + pad))
        x += w3 + pad
    os.makedirs(os.path.dirname(SHEET), exist_ok=True)
    sheet.save(SHEET)
    return SHEET


def driver_main(argv):
    quality = 'final' if '--final' in argv else 'preview'
    blender = argv[argv.index('--blender') + 1] if '--blender' in argv else os.environ.get('MC_BLENDER', DEFAULT_BLENDER)
    only = argv[argv.index('--only') + 1] if '--only' in argv else None
    names = shot_names(only)
    out_dir = os.path.join(RENDER_DIR, quality)
    os.makedirs(out_dir, exist_ok=True)
    times_path = os.path.join(out_dir, 'render_times.json')
    log = json.load(open(times_path, encoding='utf-8')) if os.path.exists(times_path) else {'seconds': {}}
    if '--export-only' not in argv:
        print(f'render {",".join(names)} ({quality})')
        t = time.time()
        times, checks = run_blender(blender, names, quality, out_dir)
        log['seconds'].update(times)
        log['blender_total'] = round(time.time() - t, 1)
        log['checks'] = checks
        with open(times_path, 'w', encoding='utf-8') as f:
            json.dump(log, f, indent=2)
        print('    material check (non-lookdev surfaces):', checks.get('MATERIAL_CHECK'))
        print('    text check:', checks.get('TEXT_CHECK'))
    for name in names:
        sizes = export(name, finish(name, quality, out_dir))
        print(f'    {name}: 2.0x {sizes[2] / 1024:.0f} KB, 3.0x {sizes[3] / 1024:.0f} KB')
    done = [n for n in SHOTS if all(os.path.exists(p) for p in asset_paths(n).values())]
    totals, problems = verify(done)
    for folder, total in totals.items():
        print(f'assets/{folder} total {total / 1024:.0f} KB')
    for p in problems:
        print('PROBLEM', p)
    print('sheet', contact_sheet(done, quality))
    return 1 if problems else 0


if __name__ == '__main__':
    try:
        import bpy  # noqa: F401  (present only inside Blender)
        IN_BLENDER = True
    except ImportError:
        IN_BLENDER = False
    if IN_BLENDER:
        blender_main(sys.argv[sys.argv.index('--') + 1:])
    else:
        sys.exit(driver_main(sys.argv[1:]))
