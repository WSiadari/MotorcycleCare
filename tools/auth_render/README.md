# Render hero layar auth

Membuat gambar motor di hero band layar Login, Create account, dan Reset password: `assets/auth/auth_login.webp`
(2.0x) dan `assets/auth/3.0x/auth_login.webp` (3.0x), 240 × 230 dp, latar transparan. Satu gambar dipakai di semua
layar auth; layar-layar itu membagikannya sebagai Hero, jadi motor diam di tempatnya saat berpindah layar.

Gambar berasal dari model 3D yang sama dengan welcome screen (`design_source/scooter/`, CC BY 4.0, ChamberSu; lihat
`docs/ASSETS.md`), dirender dari salinan kerja `design_source/blender/motorcyclecare_hero.blend`. File sumber dan
`.blend` tidak pernah diubah atau disimpan.

## Prasyarat

Sama dengan `tools/welcome_render/README.md`: Blender 5.2 (GPU CUDA disarankan, `MC_CYCLES_DEVICE` untuk memilih
perangkat), Python 3.12 dengan Pillow dan numpy.

## Menjalankan

```bash
B="C:/Program Files/Blender Foundation/Blender 5.2/blender.exe"
python tools/auth_render/render_heroes.py --preview --blender "$B"   # 50 % resolusi, 64 sampel
python tools/auth_render/render_heroes.py --final --blender "$B"     # 3.0x (720 × 690), 384 sampel
python tools/auth_render/render_heroes.py --final --export-only      # ekspor ulang dari render yang ada
```

Script ini berjalan dengan Python biasa dan menjalankan Blender headless untuk render. Hasil render mentah dan
`render_times.json` disimpan di `design_source/renders/auth/<preview|final>/`. Lembar periksa ditulis ke
`.review/auth_render_sheet.png`: gambar di atas warna studio dengan lingkaran hero, bagian yang terpotong tepi layar
dan garis hero diredupkan, ditambah potongan piksel 1:1 yang diperbesar dua kali.

## Yang dilakukan

- **Scene:** memakai ulang `common.py`, lookdev `B2` (`lookdev.py`) dan pengaturan render (`studio.py`) dari
  `tools/welcome_render/`, termasuk studio high-key yang tersimpan di `.blend`. Lantai tetap memantulkan cahaya tetapi
  tidak terlihat kamera: tidak ada bayangan lantai.
- **Kontras lebih lembut daripada figure welcome** (yang memakai "Medium High Contrast"), khusus render ini: look AgX
  "Base Contrast", exposure +0,08, dan area light lembut di atas kamera. Highlight tetap di bawah putih penuh dan
  bayangan tidak hitam pekat. Lookdev welcome tidak diubah.
- **Kamera:** motor utuh 3/4 depan-kiri (yaw 45°, elevasi 10°, 70 mm). Posisinya diatur otomatis dari proyeksi
  verteks motor: tepi kiri motor di 4 % lebar gambar, roda depan sedikit di bawah garis hero. Di aplikasi hanya 67 %
  kiri gambar yang terlihat (sisanya terpotong tepi layar) dan 7 % bawahnya berada di bawah garis hero; konstanta yang
  sama ada di `AuthHero` (`lib/screens/auth/auth_kit.dart`).
- **Render:** Cycles GPU dengan denoise (OpenImageDenoise), film transparan.
- **Ekspor:** sisa alpha denoiser (< 4/255) dan bintik samar tanpa piksel padat di dekatnya dibuang, lalu WebP lossy
  q88 dengan alpha q100. Versi 2.0x diperkecil dengan alpha premultiplied supaya tepi tidak ber-halo.

## Pemeriksaan otomatis

- Semua permukaan memakai material lookdev (`MC_*`); tidak ada objek tulisan/logo dan tidak ada tekstur gambar.
- Ukuran tiap file ≤ 200 KB, total `assets/auth/` ≤ 1,4 MB, dimensi tepat 2.0x/3.0x.
- Tidak ada piksel magenta (tekstur hilang), tidak ada halo terang di tepi alpha, dan gambar tidak menyentuh tepi
  atas atau kiri di bagian yang terlihat.

Waktu render terakhir (RTX 3050 Laptop, CUDA): final 15,1 s, preview ± 3 s.
