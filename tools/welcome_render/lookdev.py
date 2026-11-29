"""Procedural materials for the HD variant. The source HD materials carry only colour factors,
so every surface is rebuilt here. Assignment depends on the source material and the part name."""
import bpy

from common import PANEL_GROUPS

# Lookdev variants compared at the art-direction checkpoint. Paint colours are sRGB; alloy is linear.
VARIANTS = {
    'A': dict(label='Satin graphite, bright alloy', paint=(0.180, 0.169, 0.161), paint_rough=0.35, coat=0.5,
              alloy=(0.62, 0.62, 0.61), alloy_rough=0.26),
    'B': dict(label='Gloss graphite, gunmetal alloy', paint=(0.150, 0.143, 0.138), paint_rough=0.22, coat=1.0,
              alloy=(0.30, 0.30, 0.30), alloy_rough=0.30),
    # B refined after review: less mirror-like clear coat, more readable alloy, same graphite paint.
    'B2': dict(label='Graphite semi-gloss, gunmetal alloy', paint=(0.160, 0.152, 0.146), paint_rough=0.34,
               coat=0.55, coat_rough=0.12, alloy=(0.36, 0.36, 0.355), alloy_rough=0.34),
    'B2o': dict(label='B2 + burnt-orange shock spring', paint=(0.160, 0.152, 0.146), paint_rough=0.34,
                coat=0.55, coat_rough=0.12, alloy=(0.36, 0.36, 0.355), alloy_rough=0.34,
                accent=(0.55, 0.20, 0.07)),
    'C': dict(label='Warm stone paint, bright alloy', paint=(0.43, 0.405, 0.38), paint_rough=0.38, coat=0.4,
              alloy=(0.62, 0.62, 0.61), alloy_rough=0.26),
}


def srgb_to_linear(c):
    return tuple(x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c)


def _new(name):
    m = bpy.data.materials.get(name)
    if m:
        bpy.data.materials.remove(m)
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    return m, m.node_tree.nodes, m.node_tree.links, m.node_tree.nodes['Principled BSDF']


def _set(bsdf, **kw):
    names = {
        'base': 'Base Color', 'metal': 'Metallic', 'rough': 'Roughness', 'coat': 'Coat Weight',
        'coat_rough': 'Coat Roughness', 'aniso': 'Anisotropic', 'aniso_rot': 'Anisotropic Rotation',
        'trans': 'Transmission Weight', 'ior': 'IOR', 'alpha': 'Alpha', 'spec': 'Specular IOR Level',
    }
    for k, v in kw.items():
        sock = bsdf.inputs[names[k]]
        sock.default_value = (*v, 1.0) if k == 'base' else v


def _rough_noise(nodes, links, bsdf, lo, hi, scale=60.0, detail=6.0):
    """Drives roughness with fine noise between lo and hi."""
    tc = nodes.new('ShaderNodeTexCoord')
    nz = nodes.new('ShaderNodeTexNoise')
    nz.inputs['Scale'].default_value = scale
    nz.inputs['Detail'].default_value = detail
    mr = nodes.new('ShaderNodeMapRange')
    mr.inputs['To Min'].default_value = lo
    mr.inputs['To Max'].default_value = hi
    links.new(tc.outputs['Object'], nz.inputs['Vector'])
    links.new(nz.outputs['Fac'], mr.inputs['Value'])
    links.new(mr.outputs['Result'], bsdf.inputs['Roughness'])
    return nz


def _bump(nodes, links, bsdf, scale, strength, distance=0.0005, stretch=None):
    tc = nodes.new('ShaderNodeTexCoord')
    nz = nodes.new('ShaderNodeTexNoise')
    nz.inputs['Scale'].default_value = scale
    nz.inputs['Detail'].default_value = 8.0
    src = tc.outputs['Object']
    if stretch:
        mp = nodes.new('ShaderNodeMapping')
        mp.inputs['Scale'].default_value = stretch
        links.new(src, mp.inputs['Vector'])
        src = mp.outputs['Vector']
    links.new(src, nz.inputs['Vector'])
    bp = nodes.new('ShaderNodeBump')
    bp.inputs['Strength'].default_value = strength
    bp.inputs['Distance'].default_value = distance
    links.new(nz.outputs['Fac'], bp.inputs['Height'])
    links.new(bp.outputs['Normal'], bsdf.inputs['Normal'])
    return bp


def build(variant):
    v = VARIANTS[variant]
    mats = {}

    m, n, l, b = _new('MC_Paint')
    _set(b, base=srgb_to_linear(v['paint']), metal=0.0, rough=v['paint_rough'], coat=v['coat'],
         coat_rough=v.get('coat_rough', 0.06))
    _rough_noise(n, l, b, v['paint_rough'] - 0.04, v['paint_rough'] + 0.04, scale=25)
    mats['paint'] = m

    m, n, l, b = _new('MC_Alloy')
    _set(b, base=v['alloy'], metal=1.0, rough=v['alloy_rough'], aniso=0.45)
    _bump(n, l, b, scale=400, strength=0.08, stretch=(1.0, 1.0, 60.0))
    mats['alloy'] = m

    m, n, l, b = _new('MC_CastAlloy')
    _set(b, base=tuple(c * 0.85 for c in v['alloy']), metal=1.0, rough=v['alloy_rough'] + 0.1)
    _rough_noise(n, l, b, v['alloy_rough'] + 0.05, v['alloy_rough'] + 0.18, scale=120)
    mats['cast'] = m

    # swingarm and frame: darker brushed alloy so that the tracked parts stand out against them
    m, n, l, b = _new('MC_DarkAlloy')
    _set(b, base=(0.11, 0.11, 0.115), metal=1.0, rough=0.36, aniso=0.5)
    _bump(n, l, b, scale=400, strength=0.06, stretch=(1.0, 1.0, 60.0))
    mats['dark_alloy'] = m

    m, n, l, b = _new('MC_Steel')
    _set(b, base=(0.56, 0.56, 0.57), metal=1.0, rough=0.2)
    _rough_noise(n, l, b, 0.16, 0.26, scale=300)
    mats['steel'] = m

    m, n, l, b = _new('MC_Disc')
    _set(b, base=(0.6, 0.6, 0.61), metal=1.0, rough=0.24, aniso=0.6)
    _bump(n, l, b, scale=800, strength=0.05)
    mats['disc'] = m

    m, n, l, b = _new('MC_Titanium')
    _set(b, base=(0.60, 0.50, 0.40), metal=1.0, rough=0.24, aniso=0.3)
    _rough_noise(n, l, b, 0.2, 0.3, scale=80)
    mats['titanium'] = m

    # Caliper: satin black body with machined (bright) convex edges via Pointiness (Cycles).
    m, n, l, b = _new('MC_Caliper')
    _set(b, base=(0.018, 0.018, 0.018), metal=0.0, rough=0.42)
    geo = n.new('ShaderNodeNewGeometry')
    ramp = n.new('ShaderNodeValToRGB')
    ramp.color_ramp.elements[0].position = 0.53
    ramp.color_ramp.elements[1].position = 0.6
    alloy = n.new('ShaderNodeBsdfPrincipled')
    _set(alloy, base=(0.75, 0.75, 0.75), metal=1.0, rough=0.2)
    mix = n.new('ShaderNodeMixShader')
    out = n['Material Output']
    l.new(geo.outputs['Pointiness'], ramp.inputs['Fac'])
    l.new(ramp.outputs['Color'], mix.inputs['Fac'])
    l.new(b.outputs['BSDF'], mix.inputs[1])
    l.new(alloy.outputs['BSDF'], mix.inputs[2])
    l.new(mix.outputs['Shader'], out.inputs['Surface'])
    mats['caliper'] = m

    m, n, l, b = _new('MC_Tyre')
    _set(b, base=(0.016, 0.016, 0.016), metal=0.0, rough=0.85, spec=0.4)
    _bump(n, l, b, scale=900, strength=0.15)
    mats['tyre'] = m

    m, n, l, b = _new('MC_Seat')
    _set(b, base=(0.022, 0.021, 0.02), metal=0.0, rough=0.7)
    _bump(n, l, b, scale=1500, strength=0.12)
    mats['seat'] = m

    m, n, l, b = _new('MC_Hose')
    _set(b, base=(0.02, 0.02, 0.02), metal=0.0, rough=0.55)
    _bump(n, l, b, scale=600, strength=0.2)
    mats['hose'] = m

    m, n, l, b = _new('MC_BlackPlastic')
    _set(b, base=(0.016, 0.016, 0.017), metal=0.0, rough=0.28)
    mats['plastic'] = m

    m, n, l, b = _new('MC_Smoke')
    _set(b, base=(0.05, 0.05, 0.055), metal=0.0, rough=0.03, trans=0.85, ior=1.49)
    mats['smoke'] = m

    m, n, l, b = _new('MC_Lens')
    _set(b, base=(0.95, 0.95, 0.95), metal=0.0, rough=0.02, trans=1.0, ior=1.49)
    mats['lens'] = m

    m, n, l, b = _new('MC_RedLens')
    _set(b, base=(0.55, 0.03, 0.025), metal=0.0, rough=0.08, trans=0.7, ior=1.49)
    mats['red_lens'] = m

    m, n, l, b = _new('MC_Mirror')
    _set(b, base=(0.9, 0.9, 0.9), metal=1.0, rough=0.02)
    mats['mirror'] = m

    m, n, l, b = _new('MC_LedOff')
    _set(b, base=(0.06, 0.06, 0.065), metal=0.0, rough=0.18)
    mats['led'] = m

    m, n, l, b = _new('MC_Accent')
    _set(b, base=v.get('accent', (0.3, 0.3, 0.3)), metal=0.0, rough=0.32, coat=0.4, coat_rough=0.1)
    mats['accent'] = m

    m, n, l, b = _new('MC_BatteryCase')
    _set(b, base=(0.05, 0.05, 0.05), metal=0.0, rough=0.5)
    mats['battery'] = m
    return mats


DISC_PARTS = ('FrontTyreBrakeDish', 'RearTyreBrakeDish')
CALIPER_PARTS = ('FrontBreak', 'RearBreak')
EXHAUST_PARTS = ('ExhaustTubePipe', 'ExhaustMainfoldDown', 'ExhaustMainfoldUp')
CAST_PARTS = ('FrontTyreBead', 'RearTyreBead', 'FrontTypeBeadMix', 'RearTyreBeadMix')
DARK_PARTS = ('RareSideCover', 'MidFrame', 'FrontFrame', 'MidFramePin')  # swingarm, frame


def pick(src_name, part, group):
    """Maps a source material on a given part to one of the procedural materials."""
    if part in DARK_PARTS and src_name in ('Aluminum', 'StreakedMetal'):
        return 'dark_alloy'
    if src_name == 'Aluminum':
        return 'paint' if group in PANEL_GROUPS else 'cast'
    if src_name == 'StreakedMetal':
        if group in PANEL_GROUPS:
            return 'dark_alloy'  # metal trim on body panels stays darker than the engine alloy
        if part in DISC_PARTS:
            return 'disc'
        if part in EXHAUST_PARTS:
            return 'titanium'
        if part in CALIPER_PARTS:
            return 'caliper'
        if part in CAST_PARTS:
            return 'cast'
        return 'alloy'
    if src_name == 'Iron':
        return 'caliper' if part in CALIPER_PARTS else 'steel'
    if src_name == 'Titanium':
        return 'titanium'
    if src_name == 'RubberTyre':
        return 'seat' if part == 'Seat' else 'tyre'
    if src_name == 'RubberGrid':
        return 'hose'
    if src_name == 'PlasticCol':
        return 'smoke' if part == 'WindShieldUp' else 'plastic'
    if src_name == 'PlasticWhite':
        return 'lens'
    if src_name == 'PlasticRed':
        return 'red_lens'
    if src_name == 'Mirror':
        return 'mirror'
    if src_name == 'Light':
        return 'led'
    if src_name.startswith('Battery'):
        return 'battery'
    raise KeyError(src_name)


ACCENT_PARTS = ('Cylinder.004',)  # rear shock absorber


def apply(meshes, variant):
    mats = build(variant)
    accent = 'accent' in VARIANTS[variant]
    for o in meshes:
        for i, slot in enumerate(o.material_slots):
            key = pick(o['src_mats'][i], o['part'], o['group'])
            if accent and o['part'] in ACCENT_PARTS:
                key = 'accent'
            slot.link = 'OBJECT'
            slot.material = mats[key]
    return mats
