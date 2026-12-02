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
| Dipakai di | `assets/welcome/` (layer render, klip reveal, poster, fallback) dan welcome screen; `assets/auth/auth_login.webp` (hero band Login, Create account, Reset password); `assets/bikes/sport.webp` (hero dashboard Owner untuk motor bertipe sport) |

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

### Turunan untuk dashboard Owner (gambar per tipe motor)

Hero dashboard Owner menampilkan gambar sesuai **tipe** motor di katalog (`MotorcycleCatalog.motorcycleType`), bukan
merek atau model: `assets/bikes/<type>.webp` (2.0x) dan `assets/bikes/3.0x/<type>.webp`, 270 × 259 dp. Pemetaan tipe ke
gambar ada di `BikeArt` (`lib/screens/owner/bike_art.dart`). Gambar hanya boleh berasal dari model 3D berlisensi milik
project; foto produk, gambar resmi merek, dan gambar motor yang digambar dengan kode tidak dipakai.

| Tipe | Gambar | Sumber |
|---|---|---|
| sport | `assets/bikes/sport.webp` (45 KB) dan `3.0x/sport.webp` (70 KB) | Model "Motorcycle SZH2I2 Demo" di atas (CC BY 4.0, ChamberSu), salinan kerja yang sama |
| matic | belum ada | Belum ada model berlisensi di `design_source/bikes/matic/` |
| underbone | belum ada | Belum ada model berlisensi di `design_source/bikes/underbone/` |
| trail | belum ada | Belum ada model berlisensi di `design_source/bikes/trail/` |

Gambar sport dibuat oleh `tools/auth_render/render_heroes.py` (shot `bike_sport`): kamera, lookdev (B2), studio dan look
sama dengan `auth_login`, dengan sedikit ruang lantai di bawah ban depan dan **bayangan kontak** lembut. Bayangan diambil
dari pass bayangan lantai (motor tidak terlihat kamera tetapi tetap membuat bayangan), lalu hanya bagian tepat di bawah
siluet motor yang dipakai (60 %), dan dipudarkan di tepi gambar. Tipe tanpa gambar menampilkan hero tanpa motor: lingkaran
peach tetap di kanan sebagai aksen dan kolom teks melebar. Gambar sport tidak dipakai untuk tipe lain.

Untuk menambah tipe: simpan model di `design_source/bikes/<type>/` beserta `LICENSE.txt` (URL sumber, pembuat, lisensi
CC0, CC BY, atau royalty-free yang mengizinkan pemakaian komersial), hapus tulisan dan logo merek, render dengan pipeline,
lookdev dan lighting yang sama, tambahkan tipenya ke `BikeArt.available`, catat modelnya di tabel ini, dan daftarkan
kreditnya di `LicenseRegistry`. Budget: tiap file ≤ 200 KB, total `assets/bikes/` ≤ 1 MB (sekarang 115 KB).

## Font

| Font | Lisensi | File |
|---|---|---|
| Plus Jakarta Sans (400, 500, 600, 700, 800) | SIL Open Font License 1.1 | `assets/fonts/PlusJakartaSans-*.ttf`, `assets/fonts/OFL-PlusJakartaSans.txt` |
| JetBrains Mono (400, 500) | SIL Open Font License 1.1 | `assets/fonts/JetBrainsMono-*.ttf`, `assets/fonts/OFL-JetBrainsMono.txt` |

File font sama dengan yang diunduh `google_fonts` saat runtime (hash SHA-256 di nama file Google Fonts cocok).
Karena dibundel, `google_fonts` memuat font dari aset dan tampilan tetap konsisten tanpa internet. Teks lisensi OFL
terdaftar di `LicenseRegistry`.
