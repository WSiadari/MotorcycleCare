"""Shared paths, part grouping and helpers for the welcome render pipeline (run inside Blender)."""
import math
import os
import sys

import bpy
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, '..', '..'))
SRC_DIR = os.path.join(ROOT, 'design_source', 'scooter')
GLB = os.path.join(SRC_DIR, 'motorcycle_szh2i2_demo.glb')
BLEND_DIR = os.path.join(ROOT, 'design_source', 'blender')
BLEND = os.path.join(BLEND_DIR, 'motorcyclecare_hero.blend')
PREVIEW_DIR = os.path.join(ROOT, 'design_source', 'renders', 'preview')
FINAL_DIR = os.path.join(ROOT, 'design_source', 'renders', 'final')
ASSET_DIR = os.path.join(ROOT, 'assets', 'welcome')

# Low-detail variant and objects carrying text or a logo; removed before anything else.
REMOVE = ('SZH2I2Cover', 'SZH2I2FrontFork', 'Text', 'TextLight', 'BatteryLogo')

# World axes after import: +X = bike's left side (camera side), -Y = front, +Z = up.
CAMERA_SIDE = 1.0

# Layer groups. Every remaining top-level object of the HD variant belongs to exactly one group;
# anything not listed falls into 'base'.
GROUPS = {
    'fairing': [
        'FrontCoverTop', 'FrontCoverUnder', 'WindShieldUp', 'WindShieldUnder', 'WindShieldLink', 'Ear',
        'HeadLight', 'SideLight1', 'SideLight2', 'SideLight3', 'FrontSideLightHolder', 'FrontLightStand',
        'FrontCoverGlassLinkL3', 'FrontCoverGlassLinkL4', 'FrontCoverGlassLinkL7', 'FrontCoverGlassLinkL9',
        'FrontCoverGlassLinkL11', 'FrontCoverRobeLinkL3', 'FrontCoverRobeLinkL4', 'FrontCoverRobeLinkL7',
        'FrontCoverRobeLinkL9', 'FrontCoverRobeLinkL11', 'FrontCoverSteelScrewLinkL3',
        'FrontCoverSteelScrewLinkL4', 'FrontCoverSteelScrewLinkL7', 'FrontCoverSteelScrewLinkL9',
        'FrontCoverSteelScrewLinkL11', 'Mirror', 'SideUpCover', 'SideUpCoverGrid',
    ],
    # Fuel tank and its cover lift together: this is how the air box and the spark plugs are reached.
    'tank': ['FuelTankCover', 'FuelTankCover.001', 'FuelTank.000', 'FuelTank.001'],
    'side_cover': ['SideCover'],
    'belly': ['FrontDownPlane'],
    'seat': ['Seat'],
    'tail': [
        'TopTail', 'TailDown', 'TailDownSideCover', 'TailSideMidCover', 'TailUpSideCover', 'TailLight',
        'TailLight.001', 'LicensePlate', 'LicensePin', 'UnderSeatFront', 'UnderSeatBack',
    ],
    'front_fender': ['FrontTyreUpCover', 'FrontTyreUnderCover'],
    'engine_oil': ['OilFilter.001', 'OilFilter.003', 'OilFilter.004', 'OilFilter.005', 'OilFilterDown',
                   'OilFilterPinDown'],
    'oil_cap': ['OilFillCap'],
    'brake_front': ['FrontBreak', 'FrontBrakePin1', 'FrontBrakePin2'],
    'air_filter': ['AirFilter'],
}

PANEL_GROUPS = ('fairing', 'tank', 'side_cover', 'belly', 'seat', 'tail', 'front_fender')
TRACKED_GROUPS = ('engine_oil', 'oil_cap', 'brake_front', 'air_filter')
MOVING_GROUPS = PANEL_GROUPS + TRACKED_GROUPS


def args():
    return sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []


def opt(name, default=None):
    a = args()
    if name in a:
        i = a.index(name)
        return a[i + 1] if i + 1 < len(a) and not a[i + 1].startswith('--') else True
    return default


def group_of(name):
    for g, names in GROUPS.items():
        if name in names:
            return g
    return 'base'


def subtree(obj):
    out = [obj]
    for c in obj.children:
        out += subtree(c)
    return out


def import_hd():
    """Imports the GLB, removes LD/text objects, flattens the hierarchy and tags each mesh with
    its top-level part name and layer group (custom properties 'part' and 'group').
    All transforms are applied: every object has its origin at the world origin."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=GLB)
    objs = bpy.data.objects
    for name in REMOVE:
        for o in subtree(objs[name]):
            bpy.data.objects.remove(o, do_unlink=True)
    root = objs['RootNode']
    for part, top in {o.name: o for o in root.children}.items():
        for o in subtree(top):
            if o.type == 'MESH':
                o['part'] = part
                o['group'] = group_of(part)
                o['src_mats'] = [s.material.name if s.material else '' for s in o.material_slots]
    meshes = [o for o in objs if o.type == 'MESH']
    for o in meshes:
        mw = o.matrix_world.copy()
        o.parent = None
        o.matrix_world = mw
    for o in [o for o in objs if o.type == 'EMPTY']:
        bpy.data.objects.remove(o, do_unlink=True)
    bpy.ops.object.select_all(action='DESELECT')
    for o in meshes:
        o.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True, isolate_users=True)
    return meshes


def bike_meshes():
    return [o for o in bpy.data.objects if o.type == 'MESH' and 'part' in o]


def bbox(objs):
    pts = [o.matrix_world @ Vector(c) for o in objs for c in o.bound_box]
    lo = Vector([min(p[i] for p in pts) for i in range(3)])
    hi = Vector([max(p[i] for p in pts) for i in range(3)])
    return lo, hi


def look_at(obj, target):
    obj.rotation_euler = (Vector(target) - obj.location).to_track_quat('-Z', 'Y').to_euler()


def camera_position(target, yaw_deg, elev_deg, dist):
    """Camera on the bike's left side; yaw > 0 turns the view toward the front (-Y)."""
    yaw, el = math.radians(yaw_deg), math.radians(elev_deg)
    d = Vector((CAMERA_SIDE * math.cos(yaw) * math.cos(el), -math.sin(yaw) * math.cos(el), math.sin(el)))
    return Vector(target) + d * dist
