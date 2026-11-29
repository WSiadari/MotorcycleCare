# Pipeline render welcome screen

Mengubah model 3D di `design_source/scooter/` menjadi aset `assets/welcome/` untuk welcome screen. Semua langkah
bisa dijalankan ulang dari nol; file sumber tidak pernah diubah.

## Prasyarat

- Blender 5.2 (diuji 5.2.1 LTS). GPU NVIDIA dengan CUDA disarankan; OptiX butuh driver yang lebih baru dari 566.07.
  Pilih perangkat dengan `MC_CYCLES_DEVICE=OPTIX|CUDA|CPU` (default `CUDA`).
- Python 3.12 dengan Pillow dan numpy (untuk `06_export.py`, `07_verify.py`, `preview_sheet.py`, `mock_phone.py`).
- File sumber di `design_source/scooter/` (lihat `docs/ASSETS.md`).

Contoh di bawah memakai variabel:

```bash
B="C:/Program Files/Blender Foundation/Blender 5.2/blender.exe"
BL=design_source/blender/motorcyclecare_hero.blend
```

## Urutan

| Langkah | Perintah | Hasil |
|---|---|---|
| 0 | `"$B" -b --factory-startup -P tools/welcome_render/00_env_check.py` | versi, engine, GPU, input Principled BSDF |
| 1 | `"$B" -b --factory-startup -P tools/welcome_render/01_inventory.py` | `docs/design/asset-inventory.md`, `design_source/blender/inventory.json` |
| 2 | `"$B" -b --factory-startup -P tools/welcome_render/02_prepare.py -- --variant B2` | `.blend`: HD saja, tanpa teks/logo, grup layer, lookdev |
| 3 | `"$B" -b $BL -P tools/welcome_render/03_scene.py` | studio, shadow catcher, kamera figure, kamera reveal |
| 4 | `"$B" -b $BL -P tools/welcome_render/04_explode.py -- --pose B --occlusion` | `explode.json`: pose A/B/C, anchor, z-order, holdout |
| 5a | `"$B" -b $BL -P tools/welcome_render/05_render.py -- --layers --final` | pass per layer di `design_source/renders/final/` |
| 5b | `"$B" -b $BL -P tools/welcome_render/05_render.py -- --reveal --final` | 144 frame reveal (60 fps × 2,4 s) |
| 6 | `python tools/welcome_render/06_export.py --blender "$B"` | `assets/welcome/` (WebP 2.0x + `3.0x/`, `reveal.mp4` H.264 CRF 20, manifest); bayangan lantai dibatasi menjadi bayangan kontak, sisa alpha denoiser dibuang |
| 7 | `python tools/welcome_render/07_verify.py --blender "$B"` | manifest, anchor, halo, budget, handoff PSNR, checksum sumber |

Render final bisa dipecah supaya tiap proses pendek (berguna bila RAM sempit; satu proses Blender memakai ± 2,3 GB):
`05_render.py -- --layers --final --only beauty,base,fairing` dan `05_render.py -- --reveal --final --frames 1-48`.

Tanpa `--final`, langkah 5 merender preview (800 px, sampel rendah) ke `design_source/renders/preview/`, dan
`06_export.py --preview` mengekspor dari sana. Selalu periksa preview sebelum render final.

## Preview dan QA

- `05_render.py -- --lookdev B,B2` : perbandingan varian lookdev.
- `05_render.py -- --exploded --pose A|B|C [--lift 0.5]` : pose exploded 3D dengan overscan 25 %.
- `mock_phone.py <out.png> 1.25 <render.png>=label ...` : render ditempatkan di layout ponsel 360 × 780 dp (1 px = 1 dp).
- `preview_sheet.py <out.png> <render.png>=label ...` : lembar perbandingan di atas warna studio.
- `06_export.py` juga menulis komposit QA di `design_source/renders/qa/` (assembled vs beauty, final, exploded).

## Struktur

- `common.py` : path, grup layer, import GLB (hapus LD/teks/logo, ratakan hierarki).
- `lookdev.py` : material prosedural dan varian lookdev.
- `studio.py` : lighting, render settings, kamera figure (fit otomatis), proyeksi ke frame.
- `encode_video.py`, `decode_frame.py` : encode/decode H.264 dengan FFmpeg bawaan Blender.
- `source_checksums.sha256` : SHA-256 file sumber, diperiksa oleh `07_verify.py`.

## Catatan teknis

- Setiap layer bergerak punya dua pass. **Context**: objek lain tidak terlihat kamera tetapi tetap memberi bayangan
  dan pantulan, sedangkan objek yang menutupi layer dari z-order di bawahnya dijadikan holdout. Akibatnya, menumpuk
  semua pass context sesuai z-order menghasilkan ulang render beauty (PSNR ± 43 dB). **Isolated**: layer sendirian,
  dipakai setelah layer bergeser dari dudukannya.
- Lantai (shadow catcher) selalu ada sebagai pemantul cahaya. Lantai hanya terlihat kamera di pass bayangan.
- Pergeseran exploded dihitung di 3D lalu diproyeksikan ke frame (`dx`, `dy`). Perubahan kedalaman menjadi skala
  (maksimal ± 3,6 %).
