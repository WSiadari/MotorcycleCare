"""Imports the source model (GLB and FBX), compares both and writes the asset inventory.

Usage:
    blender -b --factory-startup -P tools/welcome_render/01_inventory.py

Outputs:
    design_source/blender/inventory.json   per-object data for both sources
    docs/design/asset-inventory.md         object -> function -> layer group -> material -> triangles
"""
import json
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import bpy
from mathutils import Vector

import common as C

OUT_JSON = os.path.join(C.BLEND_DIR, 'inventory.json')
OUT_MD = os.path.join(C.ROOT, 'docs', 'design', 'asset-inventory.md')

# Function by name, checked against position and shape in the ID renders (first match wins).
FUNCTION_RULES = [
    (('SZH2I2Cover', 'SZH2I2FrontFork'), 'Varian LD (dihapus)'),
    (('TextLight', 'Text'), 'Tulisan pelat (dihapus)'),
    (('BatteryLogo',), 'Logo baterai (dihapus)'),
    (('OilFillCap',), 'Oli mesin: tutup pengisian + dipstick'),
    (('OilFillLineInspector',), 'Oli mesin: kaca intip level oli'),
    (('OilFilter',), 'Oli mesin: filter & saluran oli'),
    (('AirFilter',), 'Intake: kotak air filter'),
    (('AirIntake', 'MassAirFlow', 'IntakeMainfold', 'IntakeValue', 'DownMAPLink'), 'Intake: selang & manifold'),
    (('CylinderTop',), 'Mesin: silinder atas + kepala silinder'),
    (('CylinderDown',), 'Mesin: silinder bawah + kepala silinder'),
    (('Cylinder', 'EngineChamber', 'EnngineChamber', 'EnginePart', 'EnginePipe', 'FuelInjector'),
     'Mesin: blok, ruang bakar, injektor'),
    (('Exhaust',), 'Knalpot'),
    (('Turbo', 'Compressor', 'Turbine', 'Intercooler', 'InterCooler'), 'Turbo & intercooler (tidak dilacak)'),
    (('TransmissionBelt', 'BeltTransmission'), 'Penggerak akhir: belt'),
    (('Transmission', 'CluchBox', 'Cluth', 'ShiftLever', 'EnginrTransmission'), 'Transmisi, kopling, pedal gigi'),
    (('FrontBreak', 'FrontBrakePin'), 'Rem depan: kaliper + pin'),
    (('RearBreak', 'RareBrake', 'BrakeCable', 'BreakCable'), 'Rem belakang / kabel rem'),
    (('BrakeDish',), 'Cakram rem'),
    (('ABS',), 'Unit ABS'),
    (('Battery', 'Bolt.009'), 'Kelistrikan: baterai (tidak dilacak)'),
    (('RearTiyeCover', 'FrontTyreUpCover', 'FrontTyreUnderCover'), 'Spakbor'),
    (('Tyre', 'Tire', 'TypeBead'), 'Roda, ban, pelek'),
    (('WindShield', 'FrontCover', 'Ear', 'FrontDownPlane', 'SideCover', 'SideUpCover', 'TopTail', 'TailDown',
      'TailSideMid', 'TailUpSide', 'FuelTankCover'), 'Panel bodi'),
    (('Light', 'Gauges'), 'Lampu & instrumen'),
    (('FuelTank',), 'Tangki bahan bakar'),
    (('Frame', 'Fork', 'Steering', 'KickSta', 'FeetStand'), 'Rangka, garpu, standar, footstep'),
    (('Handle', 'Throttle', 'Mirror', 'Cable'), 'Kemudi & kontrol'),
    (('Seat', 'UnderSeat'), 'Jok & dudukan jok'),
    (('License',), 'Pelat nomor (kosong)'),
    (('Bolt', 'Pin'), 'Baut & pin'),
]


def function_of(name):
    for keys, label in FUNCTION_RULES:
        if any(k in name for k in keys):
            return label
    return 'Lain-lain'


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def world_bbox(obj):
    pts = [obj.matrix_world @ Vector(c) for c in obj.bound_box]
    return [min(p[i] for p in pts) for i in range(3)], [max(p[i] for p in pts) for i in range(3)]


def tri_count(obj):
    if obj.type != 'MESH':
        return 0
    obj.data.calc_loop_triangles()
    return len(obj.data.loop_triangles)


def material_info(mat):
    info = {'name': mat.name, 'textures': []}
    if mat.node_tree:
        for n in mat.node_tree.nodes:
            if n.type == 'TEX_IMAGE' and n.image:
                img = n.image
                info['textures'].append({'image': img.name, 'filepath': img.filepath,
                                         'packed': img.packed_file is not None, 'has_data': img.has_data})
            if n.type == 'BSDF_PRINCIPLED':
                info['base_color'] = [round(c, 3) for c in n.inputs['Base Color'].default_value]
                info['metallic'] = round(n.inputs['Metallic'].default_value, 3)
                info['roughness'] = round(n.inputs['Roughness'].default_value, 3)
                info['alpha'] = round(n.inputs['Alpha'].default_value, 3)
    return info


def describe(source):
    objs = list(bpy.data.objects)
    data = {'source': source, 'object_count': len(objs),
            'mesh_count': sum(o.type == 'MESH' for o in objs), 'objects': []}
    for o in objs:
        lo, hi = world_bbox(o) if o.type == 'MESH' else (None, None)
        data['objects'].append({
            'name': o.name, 'type': o.type, 'parent': o.parent.name if o.parent else None,
            'children': [c.name for c in o.children], 'tris': tri_count(o),
            'materials': [s.material.name for s in o.material_slots if s.material],
            'rotation_euler_deg': [round(math.degrees(v), 2) for v in o.rotation_euler],
            'scale': [round(v, 4) for v in o.scale],
            'bbox_min': [round(v, 4) for v in lo] if lo else None,
            'bbox_max': [round(v, 4) for v in hi] if hi else None,
        })
    data['materials'] = [material_info(m) for m in bpy.data.materials]
    data['images'] = [{'name': i.name, 'filepath': i.filepath, 'packed': i.packed_file is not None,
                       'size': list(i.size), 'has_data': i.has_data} for i in bpy.data.images]
    data['unit_scale'] = bpy.context.scene.unit_settings.scale_length
    return data


def top_level_parts(glb):
    by = {o['name']: o for o in glb['objects']}

    def subtree(n):
        out = [n]
        for c in by[n]['children']:
            out += subtree(c)
        return out

    rows = []
    for name in by['RootNode']['children']:
        names = subtree(name)
        boxes = [(by[x]['bbox_min'], by[x]['bbox_max']) for x in names if by[x]['bbox_min']]
        lo = [min(b[0][i] for b in boxes) for i in range(3)]
        hi = [max(b[1][i] for b in boxes) for i in range(3)]
        rows.append({
            'name': name, 'tris': sum(by[x]['tris'] for x in names),
            'materials': sorted({m for x in names for m in by[x]['materials']}),
            'lo': lo, 'hi': hi,
        })
    return rows


def fmt_box(lo, hi):
    # Blender axes after import: X lateral (+X = bike's left), Y length (-Y = front), Z up
    return 'X %.2f…%.2f · Y %.2f…%.2f · Z %.2f…%.2f' % (lo[0], hi[0], lo[1], hi[1], lo[2], hi[2])


def write_md(report):
    glb, fbx = report['glb'], report['fbx']
    parts = top_level_parts(glb)
    ld = [p for p in parts if p['name'].startswith('SZH2I2')]
    hd = [p for p in parts if not p['name'].startswith('SZH2I2')]
    fbx_by = {o['name']: o for o in fbx['objects']}
    scale_checks = []
    for name in ('FrontTyre.001', 'RearTyre', 'SideCover', 'AirFilter'):
        g = next(p for p in parts if p['name'] == name)
        f = fbx_by.get(name)
        if f and f['bbox_min']:
            gs = [round(g['hi'][i] - g['lo'][i], 3) for i in range(3)]
            fs = [round(f['bbox_max'][i] - f['bbox_min'][i], 3) for i in range(3)]
            scale_checks.append((name, gs, fs))
    missing = sorted({t['filepath'] for m in fbx['materials'] for t in m['textures'] if not t['has_data']})
    groups = {p['name']: C.group_of(p['name']) for p in hd}

    L = []
    L.append('# Inventaris Aset 3D: Motorcycle SZH2I2 Demo\n')
    L.append('Dihasilkan oleh `tools/welcome_render/01_inventory.py` dari `design_source/scooter/`. Aset: '
             '"Motorcycle SZH2I2 Demo" oleh ChamberSu, CC BY 4.0 (lihat `docs/ASSETS.md`).\n')
    L.append('Sumbu yang dipakai di tabel adalah sumbu Blender setelah import: **X** lateral (+X = sisi kiri '
             'pengendara), **Y** panjang motor (−Y = depan), **Z** atas. Satuan meter.\n')
    L.append('## Ringkasan\n')
    L.append('| | GLB (`motorcycle_szh2i2_demo.glb`) | FBX (`SZH2I2HDAndLDExport.fbx`) |')
    L.append('|---|---|---|')
    L.append('| Objek | %d (%d mesh, %d empty), 190 objek top-level di `RootNode` | %d mesh, tanpa hierarki |'
             % (glb['object_count'], glb['mesh_count'], glb['object_count'] - glb['mesh_count'], fbx['mesh_count']))
    L.append('| Segitiga | %s | %s |' % (f"{sum(o['tris'] for o in glb['objects']):,}",
                                          f"{sum(o['tris'] for o in fbx['objects']):,}"))
    L.append('| Material | %d | %d |' % (len(glb['materials']), len(fbx['materials'])))
    L.append('| Gambar | %d tertanam (PNG 2048²) | %d rujukan eksternal, **semuanya tidak ditemukan** |'
             % (len(glb['images']), len(fbx['images'])))
    L.append('| Unit scale | %.1f | %.1f |' % (glb['unit_scale'], fbx['unit_scale']))
    L.append('')
    L.append('**Varian HD:** %d objek top-level, %s segitiga. **Varian LD:** %d objek (%s), %s segitiga, '
             'diletakkan di belakang varian HD (Y %.2f…%.2f). LD berupa satu shell bodi sehingga tidak bisa '
             'dibongkar; LD dihapus dan tidak dipakai sama sekali.\n'
             % (len(hd), f"{sum(p['tris'] for p in hd):,}", len(ld), ', '.join(p['name'] for p in ld),
                f"{sum(p['tris'] for p in ld):,}", min(p['lo'][1] for p in ld), max(p['hi'][1] for p in ld)))
    L.append('## GLB vs FBX: sumber yang dipakai\n')
    L.append('Sumber import untuk varian HD adalah **GLB**:\n')
    L.append('- **Material.** FBX merujuk tekstur di folder `Tex/` yang tidak ikut terunduh: versi 8K '
             '(`SZh2I2Col8K.png`, `SZH2I2Nor8K.png`, `SZH2I2Rough8k.png`, `SZH2I2Metal8K.png`) dan paket '
             'tekstur Unreal (`Aluminum-Scuffed`, `plasticpattern1`, `synth-rubber`, dst.). Tekstur yang ada di '
             '`textures/` hanya versi 2K. Inilah penyebab warna magenta saat FBX dibuka. Di FBX semua material HD '
             'jatuh ke abu-abu seragam (base 0,138, metallic 1, roughness 0,7), sedangkan GLB menyimpan faktor '
             'warna per material.')
    L.append('- **Hierarki dan transform.** GLB menyimpan nama objek yang sama dengan FBX, plus satu node induk '
             'per objek. Setelah import keduanya Z ke atas dengan unit scale 1, tetapi **skalanya berbeda**: '
             'objek GLB 4/3 kali objek FBX (tabel di bawah). Rotasi dan skala lokal per objek tersimpan di kedua '
             'sumber (FBX dalam cm, skala objek ×0,01); GLB menambah node `Sketchfab_model` berskala 1/75 '
             'sehingga hasilnya 4/3 FBX. Ukuran FBX cocok dengan motor sungguhan (ban depan ± 0,61 m). Untuk render, skala tidak berpengaruh '
             '(kamera menyesuaikan); jarak exploded di `04_explode.py` dinyatakan dalam satuan GLB.')
    L.append('- **Material GLB.** Tekstur hanya dipakai material `SZH2I2` (varian LD): base color, '
             'metallic-roughness, normal, dan clearcoat. Keempat gambar tertanam dipakai; gambar ke-4 '
             '(± 183 KB) adalah tekstur clearcoat, bukan gambar yang tidak terpakai.\n')
    L.append('| Objek | Ukuran GLB (m) | Ukuran FBX (m) |')
    L.append('|---|---|---|')
    for name, gs, fs in scale_checks:
        L.append('| `%s` | %s | %s |' % (name, ' × '.join('%.3f' % v for v in gs), ' × '.join('%.3f' % v for v in fs)))
    L.append('')
    L.append('Rujukan tekstur FBX yang hilang:\n')
    for m in missing:
        L.append('- `%s`' % os.path.relpath(m, C.SRC_DIR).replace('\\', '/') if m else '- (kosong)')
    L.append('')
    L.append('## Material GLB\n')
    L.append('| Material | Base color (linear) | Metallic | Roughness | Alpha | Tekstur | Pengganti (lookdev) |')
    L.append('|---|---|---|---|---|---|---|')
    replace = {'Aluminum': 'cat (panel) / alloy cor', 'StreakedMetal': 'alloy brushed / cakram / titanium / kaliper',
               'Iron': 'baja / kaliper', 'Titanium': 'titanium hangat', 'RubberTyre': 'karet ban / jok',
               'RubberGrid': 'selang karet', 'PlasticCol': 'plastik hitam / windshield asap',
               'PlasticWhite': 'lensa bening', 'PlasticRed': 'lensa merah', 'Mirror': 'cermin',
               'Light': 'elemen lampu (mati)', 'Battery.001__0': 'casing baterai', 'SZH2I2': '— (LD dihapus)'}
    for m in glb['materials']:
        L.append('| `%s` | %s | %s | %s | %s | %s | %s |' % (
            m['name'], ', '.join('%.3f' % c for c in m.get('base_color', [0, 0, 0])[:3]), m.get('metallic', '-'),
            m.get('roughness', '-'), m.get('alpha', '-'), len(m['textures']) or '—', replace.get(m['name'], '')))
    L.append('')
    L.append('## Tulisan, logo, dan pelat\n')
    L.append('- `Text` dan `TextLight`: tulisan di pelat nomor. **Dihapus.**')
    L.append('- `BatteryLogo`: logo di atas baterai. **Dihapus.**')
    L.append('- `LicensePlate`: pelat dan rangkanya tanpa tulisan setelah `Text` dihapus. Dipertahankan, kosong.')
    L.append('- Tidak ada objek lain yang berisi merek dagang pihak ketiga. Bentuk lengkung di rongga lampu depan '
             'adalah braket penghubung kaca depan (`FrontCover*Link*`) beserta sekrupnya, bukan logo.\n')
    L.append('## Verifikasi komponen yang dilacak aplikasi\n')
    L.append('Diperiksa dari render ID dan render sorot dari kamera figure (posisi, bentuk, dan fungsi, bukan '
             'hanya nama):\n')
    L.append('| Rule sport | Objek di model | Hasil pemeriksaan |')
    L.append('|---|---|---|')
    L.append('| Engine Oil | `OilFillCap`, `OilFilter.001/.003/.004/.005`, `OilFilterDown`, `OilFilterPinDown`, '
             '`OilFillLineInspector` | Tutup pengisian + dipstick di atas crankcase kiri (terlihat tanpa membuka '
             'panel), kaca intip di dasar crankcase, cartridge filter di depan-bawah crankcase. Ada dan terlihat. |')
    L.append('| Air Filter | `AirFilter` | Kotak di depan rangka, di bawah kepala kemudi. Terlihat setelah fairing '
             'dan cover tangki dibuka. |')
    L.append('| Brake Pads | `FrontBreak` + `FrontBrakePin1/2` | Kaliper ganda di kedua sisi cakram depan dalam satu '
             'mesh; dipisah per sisi, hanya kaliper kiri yang bergerak. |')
    L.append('| Spark Plug | — | **Tidak ada objek busi.** Anchor diletakkan di puncak kepala silinder atas '
             '(`CylinderTop`). |')
    L.append('| Drive Chain | — | **Tidak ada rantai.** Penggerak akhir berupa belt (`TransmissionBelt*`). '
             'Tidak dianotasi. |')
    L.append('| Coolant | — | **Tidak ada radiator.** Mesin bersirip (pendingin udara); `TurboIntercooler` adalah '
             'intercooler turbo. Tidak dianotasi. |')
    L.append('')
    L.append('## Objek varian HD (%d)\n' % len(hd))
    L.append('Kolom *Grup layer* mengikuti `tools/welcome_render/common.py`. `FrontBreak` dan '
             '`FrontBrakePin1/2` dipisah per sisi: sisi kanan masuk `base`.\n')
    L.append('| Objek | Fungsi | Grup layer | Material | Segitiga | Bounding box |')
    L.append('|---|---|---|---|---|---|')
    for p in sorted(hd, key=lambda p: (function_of(p['name']), p['name'].lower())):
        L.append('| `%s` | %s | %s | %s | %s | %s |' % (
            p['name'], function_of(p['name']), groups[p['name']], ', '.join(p['materials']),
            f"{p['tris']:,}", fmt_box(p['lo'], p['hi'])))
    L.append('')
    L.append('## Objek varian LD (dihapus)\n')
    L.append('| Objek | Material | Segitiga | Bounding box |')
    L.append('|---|---|---|---|')
    for p in ld:
        L.append('| `%s` | %s | %s | %s |' % (p['name'], ', '.join(p['materials']), f"{p['tris']:,}",
                                              fmt_box(p['lo'], p['hi'])))
    os.makedirs(os.path.dirname(OUT_MD), exist_ok=True)
    with open(OUT_MD, 'w', encoding='utf-8', newline='\n') as f:
        f.write('\n'.join(L) + '\n')


def main():
    report = {}
    reset()
    bpy.ops.import_scene.gltf(filepath=C.GLB)
    report['glb'] = describe('glb')
    reset()
    bpy.ops.import_scene.fbx(filepath=os.path.join(C.SRC_DIR, 'SZH2I2HDAndLDExport.fbx'))
    report['fbx'] = describe('fbx')
    os.makedirs(C.BLEND_DIR, exist_ok=True)
    with open(OUT_JSON, 'w', encoding='utf-8') as f:
        json.dump(report, f, indent=1)
    write_md(report)
    for k, v in report.items():
        print('INV %s: objects=%d meshes=%d tris=%d materials=%d images=%d' % (
            k, v['object_count'], v['mesh_count'], sum(o['tris'] for o in v['objects']),
            len(v['materials']), len(v['images'])))


main()
