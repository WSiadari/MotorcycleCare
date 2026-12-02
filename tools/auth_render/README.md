# Render motor untuk layar auth dan dashboard Owner

Membuat gambar motor dari model 3D yang sama dengan welcome screen (`design_source/scooter/`, CC BY 4.0, ChamberSu;
lihat `docs/ASSETS.md`), dirender dari salinan kerja `design_source/blender/motorcyclecare_hero.blend`. File sumber dan
`.blend` tidak pernah diubah atau disimpan.

| Shot | Hasil | Dipakai di |
|---|---|---|
| `auth_login` | `assets/auth/auth_login.webp` (2.0x) dan `assets/auth/3.0x/auth_login.webp`, 240 × 230 dp | Hero band Login, Create account, Reset password. Satu gambar untuk semua layar auth; layar-layar itu membagikannya sebagai Hero, jadi motor diam saat berpindah layar. |
| `bike_sport` | `assets/bikes/sport.webp` (2.0x) dan `assets/bikes/3.0x/sport.webp`, 270 × 259 dp | Hero dashboard Owner untuk motor bertipe sport (`BikeArt` di `lib/screens/owner/bike_art.dart`). |

Latar kedua gambar transparan.

## Prasyarat

Sama dengan `tools/welcome_render/README.md`: Blender 5.2 (GPU CUDA disarankan, `MC_CYCLES_DEVICE` untuk memilih
perangkat), Python 3.12 dengan Pillow dan numpy.

## Menjalankan

```bash
B="C:/Program Files/Blender Foundation/Blender 5.2/blender.exe"
python tools/auth_render/render_heroes.py --preview --blender "$B"                 # semua shot, 50 % resolusi, 64 sampel
python tools/auth_render/render_heroes.py --final --only bike_sport --blender "$B" # satu shot, 3.0x, 384 sampel
python tools/auth_render/render_heroes.py --final --export-only                    # ekspor ulang dari render yang ada
```

Script ini berjalan dengan Python biasa dan menjalankan Blender headless untuk render. Hasil render mentah dan
`render_times.json` disimpan di `design_source/renders/auth/<preview|final>/`. Lembar periksa ditulis ke
`.review/auth_render_sheet.png`: tiap gambar di atas warna studio dengan lingkaran hero, bagian yang terpotong tepi layar
(dan, untuk auth, di bawah garis hero) diredupkan, ditambah potongan piksel 1:1 yang diperbesar dua kali.

## Yang dilakukan

- **Scene:** memakai ulang `common.py`, lookdev `B2` (`lookdev.py`) dan pengaturan render (`studio.py`) dari
  `tools/welcome_render/`, termasuk studio high-key yang tersimpan di `.blend`. Lantai tetap memantulkan cahaya; kamera
  hanya melihatnya di pass bayangan.
- **Kontras lebih lembut daripada figure welcome** (yang memakai "Medium High Contrast"), khusus render ini: look AgX
  "Base Contrast", exposure +0,08, dan area light lembut di atas kamera. Highlight tetap di bawah putih penuh dan
  bayangan tidak hitam pekat. Lookdev welcome tidak diubah.
- **Kamera:** motor utuh 3/4 depan-kiri (yaw 45°, elevasi 10°, 70 mm), sama untuk kedua shot. Posisinya diatur otomatis
  dari proyeksi verteks motor: tepi kiri motor di 4 % lebar gambar. Di aplikasi hanya 67 % kiri gambar yang terlihat
  (sisanya terpotong tepi layar).
  - `auth_login`: roda depan di 5,5 % dari bawah; 7 % bawah gambar berada di bawah garis hero (`AuthHero` di
    `lib/screens/auth/auth_kit.dart`).
  - `bike_sport`: roda depan di 9 % dari bawah, supaya ada ruang lantai untuk bayangan. Dashboard menaruh titik itu
    (`BikeArt.groundLine`) di baris terakhir kolom teks.
- **Bayangan kontak** (`bike_sport`): pass kedua dengan motor tidak terlihat kamera (tetap membuat bayangan) dan lantai
  shadow catcher terlihat. Dari pass itu hanya bagian tepat di bawah siluet motor yang dipakai (siluet ditarik 5 % tinggi
  gambar ke bawah lalu dihaluskan), kekuatannya 60 %, dan dipudarkan di tepi gambar. Tanpa ini bayangan softbox atas
  menjadi pita abu-abu lebar.
- **Render:** Cycles GPU dengan denoise (OpenImageDenoise), film transparan.
- **Ekspor:** sisa alpha denoiser (< 4/255) dan bintik samar tanpa piksel padat di dekatnya dibuang, lalu WebP lossy
  q88 dengan alpha q100. Versi 2.0x diperkecil dengan alpha premultiplied supaya tepi tidak ber-halo.

## Pemeriksaan otomatis

- Semua permukaan memakai material lookdev (`MC_*`); tidak ada objek tulisan/logo dan tidak ada tekstur gambar.
- Ukuran tiap file ≤ 200 KB, total `assets/auth/` ≤ 1,4 MB dan `assets/bikes/` ≤ 1 MB, dimensi tepat 2.0x/3.0x.
- Tidak ada piksel magenta (tekstur hilang), tidak ada halo terang di tepi alpha, dan gambar tidak menyentuh tepi yang
  terlihat (atas dan kiri; untuk `bike_sport` juga bawah).

Waktu render terakhir (RTX 3050 Laptop, CUDA): `auth_login` final 15,1 s; `bike_sport` final 90,4 s (dua pass: motor
dan bayangan lantai); preview ± 3–7 s per shot.
