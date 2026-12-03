# Render motor untuk layar auth dan dashboard Owner

Membuat gambar motor dari model 3D yang sama dengan welcome screen (`design_source/scooter/`, CC BY 4.0, ChamberSu;
lihat `docs/ASSETS.md`), dirender dari salinan kerja `design_source/blender/motorcyclecare_hero.blend`. File sumber dan
`.blend` tidak pernah diubah atau disimpan.

| Shot | Hasil | Dipakai di |
|---|---|---|
| `auth_login` | `assets/auth/auth_login.webp` (2.0x) dan `assets/auth/3.0x/auth_login.webp`, 240 × 230 dp | Hero band Login, Create account, Reset password. Satu gambar untuk semua layar auth; layar-layar itu membagikannya sebagai Hero, jadi motor diam saat berpindah layar. |
| `dash_sport` | `assets/bikes/sport.webp` (2.0x) dan `assets/bikes/3.0x/sport.webp`, 208 × 216 dp | Hero gelap dashboard Owner untuk motor bertipe sport (`BikeArt` di `lib/screens/owner/bike_art.dart`). |

Latar kedua gambar transparan. Gambar matic (`assets/bikes/matic.webp`) tidak dibuat di sini: itu foto dari pemilik
proyek (lihat `docs/ASSETS.md`).

## Prasyarat

Sama dengan `tools/welcome_render/README.md`: Blender 5.2 (GPU CUDA disarankan, `MC_CYCLES_DEVICE` untuk memilih
perangkat), Python 3.12 dengan Pillow dan numpy.

## Menjalankan

```bash
B="C:/Program Files/Blender Foundation/Blender 5.2/blender.exe"
python tools/auth_render/render_heroes.py --preview --blender "$B"                 # semua shot, 50 % resolusi, 64 sampel
python tools/auth_render/render_heroes.py --final --only dash_sport --blender "$B" # satu shot, 3.0x, 384 sampel
python tools/auth_render/render_heroes.py --final --export-only                    # ekspor ulang dari render yang ada
```

Script ini berjalan dengan Python biasa dan menjalankan Blender headless untuk render. Hasil render mentah dan
`render_times.json` disimpan di `design_source/renders/auth/<preview|final>/`. Lembar periksa ditulis ke
`.review/auth_render_sheet.png`: `auth_login` di atas warna studio dengan lingkaran hero (bagian yang terpotong tepi
layar dan garis hero diredupkan), `dash_sport` di atas warna hero gelap dengan glow-nya, masing-masing dengan potongan
piksel 1:1 yang diperbesar dua kali.

## Yang dilakukan

- **Scene:** memakai ulang `common.py`, lookdev `B2` (`lookdev.py`) dan pengaturan render (`studio.py`) dari
  `tools/welcome_render/`.
- **`auth_login`:** studio high-key yang tersimpan di `.blend`, dengan kontras lebih lembut daripada figure welcome:
  look AgX "Base Contrast", exposure +0,08, dan area light lembut di atas kamera. Kamera: motor utuh 3/4 depan-kiri
  (yaw 45°, elevasi 10°, 70 mm); tepi kiri motor di 4 % lebar gambar, roda depan di 5,5 % dari bawah; di aplikasi
  hanya 67 % kiri gambar yang terlihat dan 7 % bawahnya berada di bawah garis hero (`AuthHero` di
  `lib/screens/auth/auth_kit.dart`).
- **`dash_sport` (hero gelap):**
  - Studio `.blend` dimatikan untuk shot ini dan diganti rig sendiri yang ditempatkan relatif terhadap kamera: key
    lembut dari depan-kiri gambar (130 W), rim putih kebiruan yang kuat dari belakang-kanan (420 W), fill tipis dari
    arah kamera (12 W), world diredupkan ke 0,02. Look AgX "Medium High Contrast", exposure 0.
  - Cat bodi perak metalik mengilap (sRGB 0,62; metallic 0,6; roughness 0,18–0,26; clear coat penuh), lampu depan
    menyala lembut (emission 3), plat nomor belakang disembunyikan. Semua hanya selama render; tidak ada yang
    disimpan.
  - Kamera dari sisi kanan motor: 3/4 depan-kanan, motor menghadap kanan, roda depan lebih dekat (yaw 50°, elevasi
    16°, 60 mm). Motor utuh di dalam gambar: tepi kiri 3 %, kanan 92 %, roda depan 7,5 % dari bawah. Dashboard
    menaruh titik itu di garis tanggal pembacaan odometer (`BikeShot.bike` di `BikeArt`).
  - **Bayangan kontak:** pass kedua dengan motor tidak terlihat kamera (tetap membuat bayangan) dan lantai shadow
    catcher terlihat. Dari pass itu hanya bagian tepat di bawah siluet motor yang dipakai (siluet ditarik 5 % tinggi
    gambar ke bawah lalu dihaluskan), kekuatannya 60 %, dan dipudarkan di tepi gambar.
- **Render:** Cycles GPU dengan denoise (OpenImageDenoise), film transparan.
- **Ekspor:** sisa alpha denoiser (< 4/255) dan bintik samar tanpa piksel padat di dekatnya dibuang, lalu WebP lossy
  q88 dengan alpha q100. Versi 2.0x diperkecil dengan alpha premultiplied supaya tepi tidak ber-halo.

## Pemeriksaan otomatis

- Semua permukaan memakai material lookdev (`MC_*`); tidak ada objek tulisan/logo dan tidak ada tekstur gambar.
- Ukuran tiap file ≤ 200 KB (dashboard meminta ≤ 120 KB; sekarang 32 dan 48 KB), total `assets/auth/` ≤ 1,4 MB dan
  `assets/bikes/` ≤ 1 MB, dimensi tepat 2.0x/3.0x.
- Tidak ada piksel magenta (tekstur hilang) dan gambar tidak menyentuh tepi yang terlihat (`auth_login`: atas dan
  kiri; `dash_sport`: keempat tepi). Pemeriksaan halo terang di tepi alpha hanya untuk `auth_login`: pada shot gelap,
  tepi yang terang memang dari rim light.

Waktu render terakhir (RTX 3050 Laptop, CUDA): `auth_login` final 15,1 s; `dash_sport` final 26,5 s (dua pass: motor
dan bayangan lantai); preview ± 3–8 s per shot. Kadang Cycles gagal membuka konteks CUDA ("Failed to retain CUDA
context"); menjalankan ulang biasanya cukup.
