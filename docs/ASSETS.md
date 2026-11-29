# Aset Pihak Ketiga

## Model 3D motor (welcome screen)

| | |
|---|---|
| Judul | Motorcycle SZH2I2 Demo |
| Pembuat | ChamberSu |
| Sumber | https://skfb.ly/6RzN6 |
| Lisensi | Creative Commons Attribution 4.0 International (CC BY 4.0), https://creativecommons.org/licenses/by/4.0/ |
| File sumber | `design_source/scooter/` (tidak di-commit kecuali `LICENSE.txt`; checksum di `tools/welcome_render/source_checksums.sha256`) |
| Dipakai di | `assets/welcome/` (layer render, klip reveal, poster, fallback) dan welcome screen |

Atribusi tampil di bagian bawah welcome screen ("3D model "Motorcycle SZH2I2 Demo" by ChamberSu · CC BY 4.0 · modified"),
dan teks lisensi lengkap terdaftar di `LicenseRegistry` sehingga muncul di halaman lisensi aplikasi (ketuk baris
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

## Font

| Font | Lisensi | File |
|---|---|---|
| Plus Jakarta Sans (400, 500, 600, 700, 800) | SIL Open Font License 1.1 | `assets/fonts/PlusJakartaSans-*.ttf`, `assets/fonts/OFL-PlusJakartaSans.txt` |
| JetBrains Mono (400, 500) | SIL Open Font License 1.1 | `assets/fonts/JetBrainsMono-*.ttf`, `assets/fonts/OFL-JetBrainsMono.txt` |

File font sama dengan yang diunduh `google_fonts` saat runtime (hash SHA-256 di nama file Google Fonts cocok).
Karena dibundel, `google_fonts` memuat font dari aset dan tampilan tetap konsisten tanpa internet. Teks lisensi OFL
terdaftar di `LicenseRegistry`.
