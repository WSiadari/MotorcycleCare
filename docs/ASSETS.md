# Aset

## Logo MotorcycleCare

| | |
|---|---|
| Bentuk | Lettermark gauge C + M: huruf C berupa busur gauge dengan segmen oranye (`#E2622B`), huruf M di dalamnya, tinta `#1E1A17` |
| Asal | Aset milik proyek MotorcycleCare |
| File sumber | `design_source/brand/`: `logo_mark.svg` (utama), `logo_mark_mono.svg`, `logo_mark_reversed.svg`, `logo_mark_1024.png`, `app_icon.svg`, `app_icon_square.svg`, `app_icon_1024.png`, `logo_presentation.png`, dan `android/` (ikon launcher siap pakai beserta sumber foreground `ic_launcher_foreground.svg`) |
| Dipakai di | `assets/brand/logo_mark.svg` (salinan identik `logo_mark.svg`): logo 24 dp di header welcome screen. `android/app/src/main/res/`: ikon launcher (`mipmap-*/ic_launcher.png`, `mipmap-*/ic_launcher_foreground.png`, adaptive icon `mipmap-anydpi-v26/ic_launcher.xml`, latar `values/ic_launcher_background.xml` `#1E1A17`), disalin apa adanya dari `design_source/brand/android/` |

File di `design_source/brand/` adalah sumber; perubahan logo dilakukan di sana lalu disalin ulang ke `assets/brand/` dan
`android/app/src/main/res/`. `ic_launcher_foreground.svg` tidak ikut disalin karena folder `res/` Android tidak menerima
file SVG.

## Model 3D motor (welcome screen)

| | |
|---|---|
| Judul | Motorcycle SZH2I2 Demo |
| Pembuat | ChamberSu |
| Sumber | https://skfb.ly/6RzN6 |
| Lisensi | Creative Commons Attribution 4.0 International (CC BY 4.0), https://creativecommons.org/licenses/by/4.0/ |
| File sumber | `design_source/scooter/` (tidak di-commit kecuali `LICENSE.txt`; checksum di `tools/welcome_render/source_checksums.sha256`) |
| Dipakai di | `assets/welcome/` (layer render, klip reveal, poster, fallback) dan welcome screen; `assets/auth/auth_login.webp` (hero band Login, Create account, Reset password); `assets/bikes/sport.webp` (hero gelap dashboard Owner untuk motor bertipe sport) |

Atribusi tampil di bagian bawah welcome screen dalam dua baris ("3D model "Motorcycle SZH2I2 Demo" by ChamberSu" /
"CC BY 4.0 · modified"), dan teks lisensi lengkap terdaftar di `LicenseRegistry` sehingga muncul di halaman lisensi aplikasi (ketuk baris
atribusi).

### Perubahan yang dilakukan

Semua perubahan dilakukan pada salinan kerja (`design_source/blender/motorcyclecare_hero.blend`) oleh script di
`tools/welcome_render/`. File sumber asli tidak diubah.

1. **Sumber import:** GLB (bukan FBX), karena FBX merujuk tekstur eksternal yang tidak tersedia. Lihat
   `docs/design/asset-inventory.md`.
2. **Varian LD dihapus** (`SZH2I2Cover`, `SZH2I2FrontFork`); hanya varian HD yang dipakai.
3. **Tulisan dan logo dihapus:** `Text`, `TextLight` (tulisan pelat nomor) dan `BatteryLogo`. Pelat nomor tetap ada
   dalam keadaan kosong.
4. **Pemisahan objek:** hierarki diratakan, objek dikelompokkan menjadi 11 layer bergerak (7 panel bodi, 4 komponen
   terlacak) dan satu base. Mesh `FrontBreak`, `FrontBrakePin1`, `FrontBrakePin2` (kaliper ganda dalam satu mesh)
   dipisah per sisi; hanya sisi kiri yang bergerak.
5. **Lookdev material:** semua material HD diganti material prosedural (cat graphite semi-gloss, alloy gunmetal
   brushed, alloy gelap untuk swingarm/rangka/trim panel, baja, cakram, titanium knalpot, kaliper satin dengan tepi
   machined, karet ban, jok, selang, plastik, lensa, windshield asap). Tekstur asli tidak dipakai.
6. **Lighting dan kamera:** studio high-key (softbox atas, dua strip vertikal, fill rendah, kartu negative fill,
   world abu-abu hangat, shadow catcher), kamera figure sisi kiri (yaw 17°, elevasi 6°, 90 mm) dan kamera orbit reveal (yaw 50° → 17°).
7. **Animasi:** pose exploded per grup sepanjang arah pemasangan, ditambah orbit kamera 2,4 detik.
8. **Render:** Cycles (CUDA), layer per grup (pass context dan isolated), base, sorotan kepala silinder, bayangan
   lantai (dibatasi menjadi bayangan kontak di bawah ban dan dipudarkan di tepi frame), klip reveal H.264, poster dan
   gambar fallback. Ekspor WebP 2.0x/3.0x.

Model tidak dicerminkan; sisi kiri motor (tutup oli, belt, kopling) dirender apa adanya.

### Turunan untuk layar auth

`assets/auth/auth_login.webp` (2.0x) dan `assets/auth/3.0x/auth_login.webp` adalah turunan model yang sama, dengan
perubahan berupa **render potongan kamera tambahan**: motor utuh dari sudut 3/4 depan-kiri (yaw 45°, elevasi 10°,
70 mm), dibuat oleh `tools/auth_render/render_heroes.py` dari salinan kerja yang sama. Lookdev (B2) dan studio sama
dengan welcome screen; hanya untuk render ini dipakai look AgX "Base Contrast", exposure +0,08 dan fill lembut
dari arah kamera, tanpa bayangan lantai (motor dipotong garis hero). Satu gambar dipakai di semua layar auth (Login,
Create account, Reset password). Kredit model tetap tampil di welcome screen dan di halaman lisensi aplikasi.

### Gambar motor di hero gelap dashboard Owner (per tipe motor)

Hero dashboard Owner (latar `#1D1E1C`) menampilkan gambar sesuai **tipe** motor di katalog
(`MotorcycleCatalog.motorcycleType`), bukan merek atau model. Pemetaan tipe ke gambar, dan letak motor di dalam
gambarnya (rasio, tepi kiri/kanan/atas motor, garis lantai di bawah ban depan), ada di `BikeArt`
(`lib/screens/owner/bike_art.dart`). Tipe tanpa gambar menampilkan cahaya lembut (glow) hero saja.

| Tipe | Gambar | Sumber |
|---|---|---|
| sport | `assets/bikes/sport.webp` (2.0x, 32 KB) dan `3.0x/sport.webp` (48 KB), 208 × 216 dp | Render model "Motorcycle SZH2I2 Demo" di atas (CC BY 4.0, ChamberSu) |
| matic | `assets/bikes/matic.webp` (25 KB, satu file 384 × 378 px) | Foto dari pemilik proyek, dipakai apa adanya (lihat di bawah); bukan render |
| underbone | belum ada | — |
| trail | belum ada | — |

**Sport** dibuat oleh `tools/auth_render/render_heroes.py` (shot `dash_sport`) dari salinan kerja yang sama dengan
welcome screen. Perubahan terhadap model, hanya di render ini: cat bodi diganti perak metalik mengilap (lookdev B2 untuk bagian lain),
lampu depan menyala lembut, plat nomor belakang disembunyikan (tulisan dan logo memang sudah dihapus dari salinan
kerja), dan cahaya untuk latar gelap: key lembut dari depan-kiri, rim putih kebiruan yang kuat dari belakang-kanan,
fill tipis. Kamera 3/4 depan-kanan (motor menghadap kanan, roda depan lebih dekat), sedikit dari atas. Latar
transparan dengan **bayangan kontak** dari pass shadow catcher (hanya tepat di bawah siluet, 60 %). Kredit model tetap
tampil di welcome screen dan di halaman lisensi aplikasi.

**Matic** adalah foto yang diserahkan pemilik proyek pada 3 Desember 2026 dengan permintaan dipakai apa adanya (tidak
dirender, tidak diubah). Foto ini memperlihatkan motor nyata (bentuk Honda Vario 160) dengan emblem kecil di panel
samping, berlatar gelap yang memudar ke transparan di tepinya; karena latarnya sendiri, hero tidak menggambar glow di
belakangnya. **Sumber, pembuat, dan lisensi foto belum tercatat**: lengkapi baris ini (URL sumber, pembuat, lisensi)
sebelum aplikasi dirilis, atau ganti dengan render dari model berlisensi (di bawah). Resolusinya 384 px, sedikit
diperbesar di layar 3x.

Untuk menambah atau mengganti tipe dengan render: simpan model di `design_source/<type>/` (misalnya
`design_source/matic/`) beserta `LICENSE.txt` yang memuat URL sumber, pembuat, dan lisensi (CC0, CC BY, atau
royalty-free yang mengizinkan pemakaian komersial); `.gitignore` hanya meloloskan `LICENSE.txt`. Hapus tulisan, logo, dan
plat, render dengan pipeline dan lighting yang sama (tambahkan shot `dash_<type>` di `render_heroes.py`), isi
`BikeArt.shots`, catat modelnya di tabel ini, dan daftarkan kreditnya di `LicenseRegistry`. Budget: tiap file ≤ 120 KB
(sekarang 25–48 KB), total `assets/bikes/` ≤ 1 MB (sekarang 104 KB).

## Font

| Font | Lisensi | File |
|---|---|---|
| Plus Jakarta Sans (400, 500, 600, 700, 800) | SIL Open Font License 1.1 | `assets/fonts/PlusJakartaSans-*.ttf`, `assets/fonts/OFL-PlusJakartaSans.txt` |
| JetBrains Mono (400, 500) | SIL Open Font License 1.1 | `assets/fonts/JetBrainsMono-*.ttf`, `assets/fonts/OFL-JetBrainsMono.txt` |

File font sama dengan yang diunduh `google_fonts` saat runtime (hash SHA-256 di nama file Google Fonts cocok).
Karena dibundel, `google_fonts` memuat font dari aset dan tampilan tetap konsisten tanpa internet. Teks lisensi OFL
terdaftar di `LicenseRegistry`.
