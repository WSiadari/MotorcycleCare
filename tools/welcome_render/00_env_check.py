"""Reports the Blender version, render engines, GPU devices and API features used by the pipeline.

Usage:
    blender -b --factory-startup -P tools/welcome_render/00_env_check.py
"""
import json
import sys

import bpy

report = {'blender': bpy.app.version_string, 'python': sys.version.split()[0]}

engines = [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties['engine'].enum_items]
report['engines'] = engines

scene = bpy.context.scene
report['view_transforms'] = [
    e.identifier for e in scene.view_settings.bl_rna.properties['view_transform'].enum_items_static
]
try:
    scene.view_settings.view_transform = 'AgX'
    report['agx_looks'] = [
        e.identifier for e in scene.view_settings.bl_rna.properties['look'].enum_items
    ]
except TypeError as exc:
    report['agx_looks'] = f'unavailable: {exc}'

# Cycles devices
try:
    prefs = bpy.context.preferences.addons['cycles'].preferences
    devices = {}
    for backend in ('OPTIX', 'CUDA', 'HIP', 'ONEAPI', 'METAL'):
        try:
            prefs.compute_device_type = backend
            prefs.refresh_devices()
            found = [d.name for d in prefs.devices if d.type == backend]
            if found:
                devices[backend] = found
        except TypeError:
            pass
    report['cycles_devices'] = devices
except KeyError:
    report['cycles_devices'] = 'cycles add-on not loaded'

# Principled BSDF inputs
mat = bpy.data.materials.new('probe')
mat.use_nodes = True
bsdf = next(n for n in mat.node_tree.nodes if n.type == 'BSDF_PRINCIPLED')
report['principled_inputs'] = [i.name for i in bsdf.inputs]
bpy.data.materials.remove(mat)

# Output formats
report['image_formats'] = [
    e.identifier for e in scene.render.image_settings.bl_rna.properties['file_format'].enum_items
]
report['eevee_props'] = sorted(p for p in dir(scene.eevee) if not p.startswith('_'))[:80]
report['import_ops'] = [op for op in ('fbx', 'gltf') if hasattr(bpy.ops.import_scene, op)]

print('ENV_REPORT ' + json.dumps(report, indent=1))
