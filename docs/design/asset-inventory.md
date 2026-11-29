# Inventaris Aset 3D: Motorcycle SZH2I2 Demo

Dihasilkan oleh `tools/welcome_render/01_inventory.py` dari `design_source/scooter/`. Aset: "Motorcycle SZH2I2 Demo" oleh ChamberSu, CC BY 4.0 (lihat `docs/ASSETS.md`).

Sumbu yang dipakai di tabel adalah sumbu Blender setelah import: **X** lateral (+X = sisi kiri pengendara), **Y** panjang motor (−Y = depan), **Z** atas. Satuan meter.

## Ringkasan

| | GLB (`motorcycle_szh2i2_demo.glb`) | FBX (`SZH2I2HDAndLDExport.fbx`) |
|---|---|---|
| Objek | 472 (276 mesh, 196 empty), 190 objek top-level di `RootNode` | 193 mesh, tanpa hierarki |
| Segitiga | 1,166,458 | 1,168,704 |
| Material | 13 | 12 |
| Gambar | 4 tertanam (PNG 2048²) | 17 rujukan eksternal, **semuanya tidak ditemukan** |
| Unit scale | 1.0 | 1.0 |

**Varian HD:** 188 objek top-level, 1,148,100 segitiga. **Varian LD:** 2 objek (SZH2I2Cover, SZH2I2FrontFork), 18,358 segitiga, diletakkan di belakang varian HD (Y 1.39…3.82). LD berupa satu shell bodi sehingga tidak bisa dibongkar; LD dihapus dan tidak dipakai sama sekali.

## GLB vs FBX: sumber yang dipakai

Sumber import untuk varian HD adalah **GLB**:

- **Material.** FBX merujuk tekstur di folder `Tex/` yang tidak ikut terunduh: versi 8K (`SZh2I2Col8K.png`, `SZH2I2Nor8K.png`, `SZH2I2Rough8k.png`, `SZH2I2Metal8K.png`) dan paket tekstur Unreal (`Aluminum-Scuffed`, `plasticpattern1`, `synth-rubber`, dst.). Tekstur yang ada di `textures/` hanya versi 2K. Inilah penyebab warna magenta saat FBX dibuka. Di FBX semua material HD jatuh ke abu-abu seragam (base 0,138, metallic 1, roughness 0,7), sedangkan GLB menyimpan faktor warna per material.
- **Hierarki dan transform.** GLB menyimpan nama objek yang sama dengan FBX, plus satu node induk per objek. Setelah import keduanya Z ke atas dengan unit scale 1, tetapi **skalanya berbeda**: objek GLB 4/3 kali objek FBX (tabel di bawah). Rotasi dan skala lokal per objek tersimpan di kedua sumber (FBX dalam cm, skala objek ×0,01); GLB menambah node `Sketchfab_model` berskala 1/75 sehingga hasilnya 4/3 FBX. Ukuran FBX cocok dengan motor sungguhan (ban depan ± 0,61 m). Untuk render, skala tidak berpengaruh (kamera menyesuaikan); jarak exploded di `04_explode.py` dinyatakan dalam satuan GLB.
- **Material GLB.** Tekstur hanya dipakai material `SZH2I2` (varian LD): base color, metallic-roughness, normal, dan clearcoat. Keempat gambar tertanam dipakai; gambar ke-4 (± 183 KB) adalah tekstur clearcoat, bukan gambar yang tidak terpakai.

| Objek | Ukuran GLB (m) | Ukuran FBX (m) |
|---|---|---|
| `FrontTyre.001` | 0.145 × 0.817 × 0.817 | 0.109 × 0.613 × 0.613 |
| `RearTyre` | 0.170 × 0.917 × 0.916 | 0.127 × 0.687 × 0.687 |
| `SideCover` | 0.501 × 0.899 × 0.653 | 0.376 × 0.674 × 0.490 |
| `AirFilter` | 0.152 × 0.263 × 0.267 | 0.114 × 0.197 × 0.201 |

Rujukan tekstur FBX yang hilang:

- `Tex/Aluminum-Scuffed_Unreal-Engine/Aluminum-Scuffed_metallic.png`
- `Tex/Iron-Scuffed_Unreal-Engine/Iron-Scuffed_metallic.png`
- `Tex/SZH2I2Metal8K.png`
- `Tex/SZH2I2Nor8K.png`
- `Tex/SZH2I2Rough8k.png`
- `Tex/SZh2I2Col8K.png`
- `Tex/Titanium-Scuffed-Unreal-Engine/Titanium-Scuffed_metallic.png`
- `Tex/foam-grip1-ue/foam-grip1-metallic.png`
- `Tex/foam-grip1-ue/foam-grip1-normal-dx1.png`
- `Tex/foam-grip1-ue/foam-grip1-roughness.png`
- `Tex/plasticpattern1-ue/plasticpattern1-metalness.png`
- `Tex/plasticpattern1-ue/plasticpattern1-normal2b.png`
- `Tex/plasticpattern1-ue/plasticpattern1-roughness2.png`
- `Tex/streakedmetal-ue/streakedmetal-metalness.png`
- `Tex/synth-rubber-unreal-engine/synth-rubber-metalness.png`
- `Tex/synth-rubber-unreal-engine/synth-rubber-normal.png`
- `Tex/synth-rubber-unreal-engine/synth-rubber-roughness.png`

## Material GLB

| Material | Base color (linear) | Metallic | Roughness | Alpha | Tekstur | Pengganti (lookdev) |
|---|---|---|---|---|---|---|
| `Aluminum` | 0.080, 0.080, 0.080 | 1.0 | 0.0 | 1.0 | — | cat (panel) / alloy cor |
| `Battery.001__0` | 1.000, 1.000, 1.000 | 1.0 | 0.6 | 1.0 | — | casing baterai |
| `Iron` | 0.069, 0.069, 0.069 | 1.0 | 0.15 | 1.0 | — | baja / kaliper |
| `Light` | 0.000, 0.000, 0.000 | 0.0 | 0.945 | 1.0 | — | elemen lampu (mati) |
| `Mirror` | 1.000, 1.000, 1.000 | 0.0 | 0.684 | 0.25 | — | cermin |
| `PlasticCol` | 0.000, 0.025, 0.050 | 0.0 | 0.2 | 0.4 | — | plastik hitam / windshield asap |
| `PlasticRed` | 1.000, 0.000, 0.000 | 0.0 | 0.2 | 0.25 | — | lensa merah |
| `PlasticWhite` | 0.138, 0.138, 0.138 | 0.0 | 0.2 | 0.25 | — | lensa bening |
| `RubberGrid` | 0.007, 0.007, 0.007 | 0.0 | 0.5 | 1.0 | — | selang karet |
| `RubberTyre` | 0.007, 0.007, 0.007 | 0.0 | 0.5 | 1.0 | — | karet ban / jok |
| `StreakedMetal` | 0.055, 0.055, 0.055 | 1.0 | 0.2 | 1.0 | — | alloy brushed / cakram / titanium / kaliper |
| `SZH2I2` | 0.800, 0.800, 0.800 | 0.0 | 0.5 | 1.0 | 5 | — (LD dihapus) |
| `Titanium` | 0.138, 0.138, 0.138 | 1.0 | 0.0 | 1.0 | — | titanium hangat |

## Tulisan, logo, dan pelat

- `Text` dan `TextLight`: tulisan di pelat nomor. **Dihapus.**
- `BatteryLogo`: logo di atas baterai. **Dihapus.**
- `LicensePlate`: pelat dan rangkanya tanpa tulisan setelah `Text` dihapus. Dipertahankan, kosong.
- Tidak ada objek lain yang berisi merek dagang pihak ketiga. Bentuk lengkung di rongga lampu depan adalah braket penghubung kaca depan (`FrontCover*Link*`) beserta sekrupnya, bukan logo.

## Verifikasi komponen yang dilacak aplikasi

Diperiksa dari render ID dan render sorot dari kamera figure (posisi, bentuk, dan fungsi, bukan hanya nama):

| Rule sport | Objek di model | Hasil pemeriksaan |
|---|---|---|
| Engine Oil | `OilFillCap`, `OilFilter.001/.003/.004/.005`, `OilFilterDown`, `OilFilterPinDown`, `OilFillLineInspector` | Tutup pengisian + dipstick di atas crankcase kiri (terlihat tanpa membuka panel), kaca intip di dasar crankcase, cartridge filter di depan-bawah crankcase. Ada dan terlihat. |
| Air Filter | `AirFilter` | Kotak di depan rangka, di bawah kepala kemudi. Terlihat setelah fairing dan cover tangki dibuka. |
| Brake Pads | `FrontBreak` + `FrontBrakePin1/2` | Kaliper ganda di kedua sisi cakram depan dalam satu mesh; dipisah per sisi, hanya kaliper kiri yang bergerak. |
| Spark Plug | — | **Tidak ada objek busi.** Anchor diletakkan di puncak kepala silinder atas (`CylinderTop`). |
| Drive Chain | — | **Tidak ada rantai.** Penggerak akhir berupa belt (`TransmissionBelt*`). Tidak dianotasi. |
| Coolant | — | **Tidak ada radiator.** Mesin bersirip (pendingin udara); `TurboIntercooler` adalah intercooler turbo. Tidak dianotasi. |

## Objek varian HD (188)

Kolom *Grup layer* mengikuti `tools/welcome_render/common.py`. `FrontBreak` dan `FrontBrakePin1/2` dipisah per sisi: sisi kanan masuk `base`.

| Objek | Fungsi | Grup layer | Material | Segitiga | Bounding box |
|---|---|---|---|---|---|
| `Bolt.001` | Baut & pin | base | Iron | 7,664 | X 0.05…0.15 · Y 0.12…0.32 · Z 0.58…0.75 |
| `FrontTyreBrakeDish` | Cakram rem | base | PlasticCol, RubberGrid, StreakedMetal | 13,820 | X -0.06…0.06 · Y -1.07…-0.71 · Z 0.11…0.47 |
| `RearTyreBrakeDish` | Cakram rem | base | PlasticCol, RubberGrid, StreakedMetal | 3,008 | X -0.07…-0.04 · Y 0.64…0.97 · Z 0.18…0.50 |
| `AirFilter` | Intake: kotak air filter | air_filter | RubberGrid | 6,080 | X -0.08…0.08 · Y -0.60…-0.34 · Z 0.72…0.99 |
| `AirIntakeTube` | Intake: selang & manifold | base | RubberGrid | 78,192 | X -0.23…0.18 · Y -0.59…0.36 · Z 0.15…0.86 |
| `AirIntakeTubePort` | Intake: selang & manifold | base | StreakedMetal | 7,536 | X -0.22…-0.17 · Y -0.04…0.02 · Z 0.58…0.65 |
| `DownMAPLink` | Intake: selang & manifold | base | RubberGrid | 512 | X -0.02…0.02 · Y -0.54…-0.50 · Z 0.24…0.28 |
| `IntakeMainfoldDown` | Intake: selang & manifold | base | StreakedMetal, Titanium | 7,064 | X -0.10…0.10 · Y -0.55…-0.47 · Z 0.24…0.35 |
| `IntakeMainfoldPortDown` | Intake: selang & manifold | base | Titanium | 920 | X 0.08…0.09 · Y -0.52…-0.48 · Z 0.24…0.26 |
| `IntakeMainfoldPortUp` | Intake: selang & manifold | base | Titanium | 920 | X 0.08…0.09 · Y -0.29…-0.27 · Z 0.80…0.84 |
| `IntakeMainfoldUp` | Intake: selang & manifold | base | StreakedMetal, Titanium | 7,064 | X -0.10…0.10 · Y -0.29…-0.18 · Z 0.79…0.87 |
| `IntakeValueDown` | Intake: selang & manifold | base | StreakedMetal | 5,620 | X -0.07…0.07 · Y -0.54…-0.46 · Z 0.23…0.31 |
| `IntakeValuePort` | Intake: selang & manifold | base | Iron | 164 | X -0.02…0.02 · Y -0.31…-0.27 · Z 0.73…0.79 |
| `IntakeValueUp` | Intake: selang & manifold | base | StreakedMetal | 5,620 | X -0.07…0.07 · Y -0.31…-0.22 · Z 0.78…0.86 |
| `MassAirFlowMeter.001` | Intake: selang & manifold | base | RubberGrid | 1,096 | X -0.02…0.02 · Y -0.40…-0.33 · Z 0.75…0.83 |
| `MassAirFlowMeter.002` | Intake: selang & manifold | base | RubberGrid | 404 | X -0.02…0.04 · Y -0.57…-0.51 · Z 0.21…0.28 |
| `Seat` | Jok & dudukan jok | seat | RubberTyre | 2,304 | X -0.13…0.13 · Y 0.16…0.44 · Z 0.93…1.07 |
| `UnderSeatBack` | Jok & dudukan jok | tail | Aluminum | 1,920 | X -0.15…0.15 · Y 0.28…0.54 · Z 0.88…1.12 |
| `UnderSeatFront` | Jok & dudukan jok | tail | Aluminum | 1,536 | X -0.16…0.16 · Y 0.14…0.44 · Z 0.91…1.05 |
| `Battery` | Kelistrikan: baterai (tidak dilacak) | base | PlasticCol, StreakedMetal, Titanium | 656 | X -0.07…0.07 · Y 0.24…0.36 · Z 0.79…0.87 |
| `Battery.001` | Kelistrikan: baterai (tidak dilacak) | base | Battery.001__0 | 8,712 | X -0.06…0.06 · Y 0.24…0.26 · Z 0.81…0.84 |
| `Battery.002` | Kelistrikan: baterai (tidak dilacak) | base | Iron | 1,024 | X -0.15…0.15 · Y 0.07…0.47 · Z 0.77…0.88 |
| `Bolt.009` | Kelistrikan: baterai (tidak dilacak) | base | StreakedMetal | 564 | X -0.02…0.02 · Y 0.39…0.41 · Z 0.84…0.86 |
| `HandleBar` | Kemudi & kontrol | base | Iron, RubberGrid, StreakedMetal | 114,136 | X -0.39…0.39 · Y -0.76…-0.32 · Z 0.73…1.14 |
| `HandleCableLink` | Kemudi & kontrol | base | Iron | 2,288 | X -0.12…0.12 · Y -0.70…-0.57 · Z 0.88…1.02 |
| `HandleCtrl` | Kemudi & kontrol | base | Iron | 28,560 | X -0.30…0.31 · Y -0.81…-0.39 · Z 0.70…1.12 |
| `Mirror` | Kemudi & kontrol | fairing | Mirror, PlasticCol | 1,856 | X -0.28…0.28 · Y -1.06…-0.56 · Z 0.83…1.16 |
| `ThrottleCable` | Kemudi & kontrol | base | RubberGrid | 5,920 | X -0.00…0.27 · Y -0.69…-0.26 · Z 0.73…1.01 |
| `ExhaustMainfoldDown` | Knalpot | base | StreakedMetal, Titanium | 7,064 | X -0.10…0.10 · Y -0.56…-0.48 · Z 0.50…0.61 |
| `ExhaustMainfoldPortDown` | Knalpot | base | Iron, Titanium | 82 | X -0.10…-0.09 · Y -0.53…-0.49 · Z 0.56…0.60 |
| `ExhaustMainfoldPortUp` | Knalpot | base | Iron, Titanium | 82 | X 0.09…0.10 · Y 0.03…0.07 · Z 0.81…0.85 |
| `ExhaustMainfoldUp` | Knalpot | base | StreakedMetal, Titanium | 7,064 | X -0.10…0.10 · Y -0.04…0.08 · Z 0.80…0.87 |
| `ExhaustTubePipe` | Knalpot | base | StreakedMetal | 13,308 | X -0.11…0.11 · Y 0.00…0.47 · Z 0.18…0.38 |
| `FrontLightStand` | Lampu & instrumen | fairing | Aluminum | 1,104 | X -0.17…0.17 · Y -1.04…-0.32 · Z 0.69…0.89 |
| `FrontSideLightHolder` | Lampu & instrumen | fairing | PlasticWhite | 2,048 | X -0.17…0.17 · Y -1.06…-0.76 · Z 0.74…0.86 |
| `Gauges` | Lampu & instrumen | base | Iron, Light, PlasticCol, RubberGrid, StreakedMetal | 4,989 | X -0.11…0.11 · Y -0.71…-0.53 · Z 0.99…1.12 |
| `Gauges.001` | Lampu & instrumen | base | Light, PlasticCol, RubberGrid, StreakedMetal | 1,064 | X -0.02…0.02 · Y -0.63…-0.54 · Z 0.94…1.08 |
| `HeadLight` | Lampu & instrumen | fairing | Light, RubberGrid | 350 | X -0.05…0.05 · Y -0.98…-0.91 · Z 0.90…1.00 |
| `SideLight1` | Lampu & instrumen | fairing | Light, RubberGrid | 700 | X -0.12…0.13 · Y -1.03…-0.83 · Z 0.75…0.84 |
| `SideLight2` | Lampu & instrumen | fairing | Light, RubberGrid | 700 | X -0.15…0.16 · Y -1.01…-0.73 · Z 0.76…0.86 |
| `SideLight3` | Lampu & instrumen | fairing | Light, RubberGrid | 700 | X -0.09…0.10 · Y -1.07…-0.88 · Z 0.73…0.84 |
| `TailLight` | Lampu & instrumen | tail | PlasticRed | 336 | X -0.08…0.08 · Y 1.04…1.15 · Z 0.97…1.06 |
| `TailLight.001` | Lampu & instrumen | tail | Light, RubberGrid | 700 | X -0.06…0.06 · Y 1.00…1.13 · Z 0.97…1.08 |
| `BatteryLogo` | Logo baterai (dihapus) | base | RubberGrid | 68 | X -0.06…0.06 · Y 0.26…0.27 · Z 0.86…0.86 |
| `Cylinder.004` | Mesin: blok, ruang bakar, injektor | base | StreakedMetal | 3,626 | X 0.05…0.16 · Y -0.02…0.39 · Z 0.54…0.84 |
| `EngineChamber` | Mesin: blok, ruang bakar, injektor | base | StreakedMetal | 376 | X -0.07…0.07 · Y -0.19…0.26 · Z 0.18…0.64 |
| `EngineChamberTop` | Mesin: blok, ruang bakar, injektor | base | StreakedMetal | 524 | X -0.09…0.14 · Y -0.25…-0.14 · Z 0.35…0.55 |
| `EnginePart` | Mesin: blok, ruang bakar, injektor | base | Iron, StreakedMetal | 2,172 | X -0.04…0.04 · Y 0.01…0.08 · Z 0.55…0.68 |
| `EnginePipe.001` | Mesin: blok, ruang bakar, injektor | base | Iron | 2,630 | X 0.05…0.14 · Y -0.42…0.03 · Z 0.26…0.72 |
| `EnngineChamber` | Mesin: blok, ruang bakar, injektor | base | StreakedMetal | 1,292 | X -0.09…0.14 · Y -0.29…-0.15 · Z 0.43…0.58 |
| `FuelInjectorDown` | Mesin: blok, ruang bakar, injektor | base | Iron, RubberGrid, Titanium | 17,480 | X -0.07…0.07 · Y -0.58…-0.52 · Z 0.23…0.30 |
| `FuelInjectorUp` | Mesin: blok, ruang bakar, injektor | base | Iron, RubberGrid, Titanium | 17,480 | X -0.07…0.07 · Y -0.30…-0.23 · Z 0.83…0.90 |
| `CylinderTop` | Mesin: silinder atas + kepala silinder | base | StreakedMetal, Titanium | 18,100 | X -0.09…0.09 · Y -0.22…0.02 · Z 0.54…0.87 |
| `CylinderDown` | Mesin: silinder bawah + kepala silinder | base | StreakedMetal, Titanium | 18,100 | X -0.09…0.09 · Y -0.55…-0.23 · Z 0.31…0.55 |
| `OilFilter.001` | Oli mesin: filter & saluran oli | engine_oil | StreakedMetal | 968 | X -0.03…0.03 · Y -0.29…-0.18 · Z 0.26…0.36 |
| `OilFilter.003` | Oli mesin: filter & saluran oli | engine_oil | StreakedMetal | 968 | X -0.02…0.02 · Y -0.22…-0.16 · Z 0.24…0.30 |
| `OilFilter.004` | Oli mesin: filter & saluran oli | engine_oil | StreakedMetal | 968 | X -0.03…0.03 · Y -0.19…-0.12 · Z 0.22…0.28 |
| `OilFilter.005` | Oli mesin: filter & saluran oli | engine_oil | StreakedMetal | 968 | X 0.05…0.10 · Y -0.18…-0.13 · Z 0.24…0.29 |
| `OilFilterDown` | Oli mesin: filter & saluran oli | engine_oil | Iron, PlasticCol | 1,322 | X 0.01…0.07 · Y -0.04…0.00 · Z 0.20…0.24 |
| `OilFilterPinDown` | Oli mesin: filter & saluran oli | engine_oil | Iron | 336 | X 0.05…0.07 · Y -0.03…-0.00 · Z 0.20…0.23 |
| `OilFilterPinUp` | Oli mesin: filter & saluran oli | base | Iron | 336 | X 0.05…0.07 · Y 0.14…0.18 · Z 0.52…0.56 |
| `OilFilterUp` | Oli mesin: filter & saluran oli | base | Iron, PlasticCol | 1,322 | X 0.01…0.07 · Y 0.14…0.19 · Z 0.52…0.57 |
| `OilFillLineInspector` | Oli mesin: kaca intip level oli | base | Iron, Light, PlasticCol | 2,586 | X 0.05…0.06 · Y -0.09…-0.05 · Z 0.20…0.24 |
| `OilFillCap` | Oli mesin: tutup pengisian + dipstick | oil_cap | Iron, RubberGrid | 3,064 | X 0.05…0.13 · Y 0.03…0.07 · Z 0.29…0.37 |
| `Ear` | Panel bodi | fairing | Aluminum | 1,072 | X -0.29…0.29 · Y -0.99…-0.44 · Z 0.84…1.17 |
| `FrontCoverGlassLinkL11` | Panel bodi | fairing | PlasticWhite | 536 | X -0.14…0.14 · Y -0.92…-0.74 · Z 0.98…1.17 |
| `FrontCoverGlassLinkL3` | Panel bodi | fairing | PlasticWhite | 536 | X -0.10…0.10 · Y -1.05…-0.87 · Z 0.84…0.97 |
| `FrontCoverGlassLinkL4` | Panel bodi | fairing | PlasticWhite | 536 | X -0.08…0.08 · Y -1.07…-0.93 · Z 0.81…0.87 |
| `FrontCoverGlassLinkL7` | Panel bodi | fairing | PlasticWhite | 536 | X -0.16…0.16 · Y -1.03…-0.77 · Z 0.83…0.97 |
| `FrontCoverGlassLinkL9` | Panel bodi | fairing | PlasticWhite | 536 | X -0.15…0.15 · Y -0.93…-0.77 · Z 0.82…0.93 |
| `FrontCoverRobeLinkL11` | Panel bodi | fairing | RubberGrid | 1,152 | X -0.14…0.14 · Y -0.92…-0.75 · Z 0.98…1.17 |
| `FrontCoverRobeLinkL3` | Panel bodi | fairing | RubberGrid | 1,152 | X -0.10…0.10 · Y -1.04…-0.87 · Z 0.84…0.96 |
| `FrontCoverRobeLinkL4` | Panel bodi | fairing | RubberGrid | 1,152 | X -0.08…0.08 · Y -1.07…-0.93 · Z 0.80…0.87 |
| `FrontCoverRobeLinkL7` | Panel bodi | fairing | RubberGrid | 1,152 | X -0.15…0.15 · Y -1.03…-0.77 · Z 0.84…0.97 |
| `FrontCoverRobeLinkL9` | Panel bodi | fairing | RubberGrid | 1,152 | X -0.14…0.14 · Y -0.93…-0.77 · Z 0.82…0.93 |
| `FrontCoverSteelScrewLinkL11` | Panel bodi | fairing | Iron | 1,016 | X -0.14…0.14 · Y -0.92…-0.75 · Z 0.98…1.17 |
| `FrontCoverSteelScrewLinkL3` | Panel bodi | fairing | Iron | 1,016 | X -0.10…0.10 · Y -1.04…-0.87 · Z 0.84…0.96 |
| `FrontCoverSteelScrewLinkL4` | Panel bodi | fairing | Iron | 1,016 | X -0.08…0.08 · Y -1.07…-0.93 · Z 0.81…0.87 |
| `FrontCoverSteelScrewLinkL7` | Panel bodi | fairing | Iron | 1,016 | X -0.15…0.15 · Y -1.03…-0.77 · Z 0.84…0.97 |
| `FrontCoverSteelScrewLinkL9` | Panel bodi | fairing | Iron | 1,016 | X -0.15…0.14 · Y -0.93…-0.77 · Z 0.82…0.93 |
| `FrontCoverTop` | Panel bodi | fairing | Aluminum | 1,520 | X -0.17…0.17 · Y -1.06…-0.66 · Z 0.76…1.06 |
| `FrontCoverUnder` | Panel bodi | fairing | Aluminum | 1,320 | X -0.16…0.16 · Y -1.05…-0.66 · Z 0.77…1.05 |
| `FrontDownPlane` | Panel bodi | belly | Aluminum | 11,520 | X -0.19…0.19 · Y -1.06…-0.53 · Z 0.33…0.77 |
| `FuelTankCover` | Panel bodi | tank | Aluminum, PlasticCol | 20,032 | X -0.16…0.16 · Y -0.44…0.30 · Z 0.86…1.09 |
| `FuelTankCover.001` | Panel bodi | tank | Aluminum | 360 | X -0.15…0.15 · Y -0.50…-0.28 · Z 0.82…0.99 |
| `RareSideCover` | Panel bodi | base | Aluminum, Iron, PlasticCol | 7,144 | X -0.17…0.17 · Y 0.29…0.87 · Z 0.27…0.47 |
| `SideCover` | Panel bodi | side_cover | Aluminum, PlasticCol | 18,736 | X -0.25…0.25 · Y -0.86…0.04 · Z 0.14…0.79 |
| `SideUpCover` | Panel bodi | fairing | Aluminum, PlasticCol | 1,808 | X -0.23…0.23 · Y -0.96…-0.33 · Z 0.69…0.88 |
| `SideUpCoverGrid` | Panel bodi | fairing | Aluminum | 1,920 | X -0.21…0.21 · Y -0.84…-0.46 · Z 0.70…0.82 |
| `TailDown` | Panel bodi | tail | Aluminum, StreakedMetal | 2,880 | X -0.19…0.19 · Y 0.30…1.17 · Z 0.57…1.14 |
| `TailDownSideCover` | Panel bodi | tail | Aluminum | 1,856 | X -0.19…0.19 · Y -0.31…0.36 · Z 0.62…0.84 |
| `TailSideMidCover` | Panel bodi | tail | Aluminum | 1,504 | X -0.18…0.18 · Y -0.12…0.53 · Z 0.76…0.98 |
| `TailUpSideCover` | Panel bodi | tail | Aluminum, PlasticCol | 3,200 | X -0.19…0.19 · Y -0.42…0.29 · Z 0.77…0.95 |
| `TopTail` | Panel bodi | tail | Aluminum | 3,840 | X -0.13…0.13 · Y 0.31…0.95 · Z 0.85…1.27 |
| `WindShieldLink` | Panel bodi | fairing | Aluminum | 200 | X -0.11…0.11 · Y -1.04…-0.93 · Z 0.83…0.92 |
| `WindShieldUnder` | Panel bodi | fairing | Aluminum | 2,152 | X -0.17…0.17 · Y -1.06…-0.50 · Z 0.92…1.33 |
| `WindShieldUp` | Panel bodi | fairing | Aluminum, PlasticCol | 3,360 | X -0.18…0.18 · Y -1.06…-0.50 · Z 0.92…1.33 |
| `LicensePin` | Pelat nomor (kosong) | tail | StreakedMetal | 272 | X -0.08…0.08 · Y 0.79…0.85 · Z 0.71…0.80 |
| `LicensePlate` | Pelat nomor (kosong) | tail | PlasticCol, RubberGrid, StreakedMetal | 2,824 | X -0.09…0.09 · Y 0.80…0.85 · Z 0.70…0.80 |
| `BeltTransmission` | Penggerak akhir: belt | base | StreakedMetal | 9,952 | X 0.01…0.18 · Y 0.12…0.18 · Z 0.41…0.48 |
| `TransmissionBelt` | Penggerak akhir: belt | base | RubberGrid | 9,670 | X 0.12…0.14 · Y 0.10…0.99 · Z 0.14…0.53 |
| `TransmissionBeltDown` | Penggerak akhir: belt | base | RubberGrid | 3,264 | X -0.10…-0.09 · Y -0.53…-0.13 · Z 0.31…0.55 |
| `TransmissionBeltRearTyre` | Penggerak akhir: belt | base | RubberGrid | 5,348 | X 0.11…0.13 · Y 0.65…0.98 · Z 0.18…0.51 |
| `TransmissionBeltUp` | Penggerak akhir: belt | base | RubberGrid | 7,282 | X -0.11…-0.10 · Y -0.23…0.02 · Z 0.42…0.86 |
| `FeetStand` | Rangka, garpu, standar, footstep | base | StreakedMetal | 4,937 | X -0.29…0.29 · Y 0.05…0.16 · Z 0.22…0.28 |
| `FrontFork` | Rangka, garpu, standar, footstep | base | Iron, StreakedMetal | 12,816 | X -0.11…0.11 · Y -0.92…-0.80 · Z 0.25…0.44 |
| `FrontForkStick` | Rangka, garpu, standar, footstep | base | PlasticCol, RubberGrid, StreakedMetal | 12,224 | X -0.12…0.12 · Y -0.86…-0.52 · Z 0.41…1.06 |
| `FrontFrame` | Rangka, garpu, standar, footstep | base | StreakedMetal | 8,150 | X -0.14…0.14 · Y -0.72…-0.16 · Z 0.39…1.00 |
| `KickStabdSpringPin` | Rangka, garpu, standar, footstep | base | StreakedMetal | 5,032 | X -0.23…-0.21 · Y 0.41…0.43 · Z 0.29…0.31 |
| `KickStabdSpringPinNut` | Rangka, garpu, standar, footstep | base | Aluminum | 2,758 | X -0.22…-0.21 · Y 0.41…0.43 · Z 0.29…0.31 |
| `KickStandPin` | Rangka, garpu, standar, footstep | base | StreakedMetal | 2,952 | X -0.16…-0.15 · Y 0.21…0.32 · Z 0.26…0.39 |
| `KickStandPinNut` | Rangka, garpu, standar, footstep | base | StreakedMetal | 2,758 | X -0.16…-0.16 · Y 0.24…0.26 · Z 0.26…0.29 |
| `KickStandStick` | Rangka, garpu, standar, footstep | base | Aluminum | 4,768 | X -0.33…-0.14 · Y 0.22…0.71 · Z 0.19…0.45 |
| `MidFrame` | Rangka, garpu, standar, footstep | base | StreakedMetal | 10,224 | X -0.14…0.13 · Y -0.16…0.41 · Z 0.19…0.87 |
| `MidFramePin` | Rangka, garpu, standar, footstep | base | StreakedMetal | 3,592 | X -0.14…0.12 · Y -0.15…0.28 · Z 0.35…0.86 |
| `PinOfKickStandPin` | Rangka, garpu, standar, footstep | base | StreakedMetal | 5,032 | X -0.16…-0.14 · Y 0.24…0.26 · Z 0.27…0.29 |
| `SteeringStem` | Rangka, garpu, standar, footstep | base | Iron | 12,382 | X -0.13…0.13 · Y -0.71…-0.52 · Z 0.75…1.03 |
| `SteeringStem.001` | Rangka, garpu, standar, footstep | base | Iron | 1,172 | X -0.04…0.04 · Y -0.70…-0.55 · Z 0.79…0.99 |
| `FrontBrakeCable` | Rem belakang / kabel rem | base | RubberGrid | 7,832 | X -0.13…0.16 · Y -0.86…-0.60 · Z 0.26…0.96 |
| `RareBrakePedal` | Rem belakang / kabel rem | base | StreakedMetal | 29,600 | X -0.16…-0.11 · Y -0.14…0.27 · Z 0.17…0.37 |
| `RareBrakePedalLargeSpring` | Rem belakang / kabel rem | base | Iron | 16,176 | X -0.15…-0.11 · Y 0.16…0.24 · Z 0.21…0.30 |
| `RareBrakePedalSmallSpring` | Rem belakang / kabel rem | base | Iron | 6,736 | X -0.16…-0.14 · Y -0.13…-0.11 · Z 0.25…0.26 |
| `RareBrakePedalTail` | Rem belakang / kabel rem | base | Iron | 3,008 | X -0.19…-0.13 · Y -0.15…-0.09 · Z 0.23…0.28 |
| `RareBrakePin` | Rem belakang / kabel rem | base | Iron, StreakedMetal | 12,684 | X -0.15…-0.11 · Y 0.20…0.48 · Z 0.33…0.54 |
| `RearBreak` | Rem belakang / kabel rem | base | Iron, RubberGrid, StreakedMetal | 14,230 | X -0.13…-0.04 · Y 0.68…0.83 · Z 0.37…0.51 |
| `RearBreakCable` | Rem belakang / kabel rem | base | RubberGrid | 884 | X -0.15…-0.08 · Y 0.25…0.71 · Z 0.37…0.62 |
| `FrontBrakePin1` | Rem depan: kaliper + pin | brake_front | StreakedMetal | 3,916 | X -0.08…0.08 · Y -0.87…-0.82 · Z 0.26…0.32 |
| `FrontBrakePin2` | Rem depan: kaliper + pin | brake_front | StreakedMetal | 744 | X -0.08…0.08 · Y -0.85…-0.79 · Z 0.26…0.31 |
| `FrontBreak` | Rem depan: kaliper + pin | brake_front | Iron, RubberGrid, StreakedMetal | 24,140 | X -0.09…0.09 · Y -0.86…-0.71 · Z 0.24…0.41 |
| `FrontTypeBeadMix` | Roda, ban, pelek | base | Light, PlasticCol, RubberGrid, StreakedMetal | 20,024 | X -0.05…0.05 · Y -1.04…-0.73 · Z 0.14…0.45 |
| `FrontTyre.001` | Roda, ban, pelek | base | RubberTyre | 4,704 | X -0.07…0.07 · Y -1.29…-0.48 · Z -0.12…0.70 |
| `FrontTyreBead` | Roda, ban, pelek | base | StreakedMetal | 14,812 | X -0.06…0.06 · Y -1.20…-0.57 · Z -0.02…0.61 |
| `FrontTyrePin` | Roda, ban, pelek | base | StreakedMetal | 4,388 | X -0.09…0.09 · Y -0.91…-0.86 · Z 0.27…0.32 |
| `FrontTyreSeal` | Roda, ban, pelek | base | PlasticCol, RubberGrid | 6,144 | X -0.07…0.07 · Y -1.21…-0.56 · Z -0.03…0.62 |
| `PinOfRareTyreSideCoverPinDown` | Roda, ban, pelek | base | StreakedMetal | 5,032 | X -0.17…-0.11 · Y 0.23…0.25 · Z 0.35…0.38 |
| `PinOfRareTyreSideCoverPinUp` | Roda, ban, pelek | base | StreakedMetal | 10,064 | X -0.16…0.16 · Y 0.23…0.26 · Z 0.41…0.43 |
| `RareTyreSideCoverPin` | Roda, ban, pelek | base | Aluminum | 4,562 | X -0.16…0.16 · Y 0.22…0.32 · Z 0.32…0.49 |
| `ReadTirePin1` | Roda, ban, pelek | base | StreakedMetal | 1,384 | X -0.05…0.05 · Y 0.80…0.81 · Z 0.26…0.27 |
| `ReadTirePin1.001` | Roda, ban, pelek | base | StreakedMetal | 1,407 | X -0.05…0.05 · Y -0.89…-0.88 · Z 0.22…0.23 |
| `ReadTirePin12` | Roda, ban, pelek | base | StreakedMetal | 1,384 | X -0.05…0.05 · Y 0.86…0.88 · Z 0.29…0.31 |
| `ReadTirePin12.001` | Roda, ban, pelek | base | StreakedMetal | 1,408 | X -0.05…0.05 · Y -0.83…-0.82 · Z 0.25…0.27 |
| `ReadTirePin3` | Roda, ban, pelek | base | StreakedMetal | 1,384 | X -0.05…0.05 · Y 0.86…0.88 · Z 0.37…0.39 |
| `ReadTirePin3.001` | Roda, ban, pelek | base | StreakedMetal | 1,408 | X -0.05…0.05 · Y -0.83…-0.82 · Z 0.32…0.34 |
| `ReadTirePin4` | Roda, ban, pelek | base | StreakedMetal | 1,384 | X -0.05…0.05 · Y 0.80…0.81 · Z 0.41…0.43 |
| `ReadTirePin4.001` | Roda, ban, pelek | base | StreakedMetal | 1,408 | X -0.05…0.05 · Y -0.89…-0.88 · Z 0.36…0.37 |
| `ReadTirePin5` | Roda, ban, pelek | base | StreakedMetal | 1,384 | X -0.05…0.05 · Y 0.73…0.75 · Z 0.37…0.39 |
| `ReadTirePin5.001` | Roda, ban, pelek | base | StreakedMetal | 1,408 | X -0.05…0.05 · Y -0.96…-0.94 · Z 0.32…0.34 |
| `ReadTirePin6` | Roda, ban, pelek | base | StreakedMetal | 1,384 | X -0.05…0.05 · Y 0.73…0.75 · Z 0.29…0.31 |
| `ReadTirePin6.001` | Roda, ban, pelek | base | StreakedMetal | 1,408 | X -0.05…0.05 · Y -0.96…-0.94 · Z 0.25…0.27 |
| `RearTyre` | Roda, ban, pelek | base | RubberTyre | 2,404 | X -0.08…0.08 · Y 0.35…1.27 · Z -0.12…0.80 |
| `RearTyreBead` | Roda, ban, pelek | base | StreakedMetal | 14,812 | X -0.07…0.06 · Y 0.49…1.12 · Z 0.03…0.66 |
| `RearTyreBeadMix` | Roda, ban, pelek | base | Light, PlasticCol, StreakedMetal | 20,036 | X -0.05…0.04 · Y 0.63…0.98 · Z 0.16…0.52 |
| `RearTyreBeltHolderIn` | Roda, ban, pelek | base | PlasticCol, RubberGrid, StreakedMetal | 3,000 | X 0.04…0.12 · Y 0.65…0.97 · Z 0.18…0.50 |
| `RearTyreDistanceMarking` | Roda, ban, pelek | base | Aluminum | 968 | X -0.14…0.14 · Y 0.81…0.84 · Z 0.31…0.33 |
| `RearTyrePin` | Roda, ban, pelek | base | StreakedMetal | 5,252 | X -0.14…0.13 · Y 0.78…0.83 · Z 0.31…0.37 |
| `RearTyreSeal` | Roda, ban, pelek | base | PlasticCol, RubberGrid | 6,144 | X -0.08…0.08 · Y 0.47…1.15 · Z 0.00…0.68 |
| `RearTyreSideCoverCtrl` | Roda, ban, pelek | base | StreakedMetal | 35,436 | X -0.16…0.16 · Y 0.74…0.82 · Z 0.32…0.37 |
| `RearTyreSideCoverPins` | Roda, ban, pelek | base | StreakedMetal | 20,128 | X -0.16…0.16 · Y 0.49…0.63 · Z 0.36…0.48 |
| `FrontTyreUnderCover` | Spakbor | front_fender | Aluminum | 608 | X -0.12…0.12 · Y -1.16…-0.77 · Z 0.52…0.66 |
| `FrontTyreUpCover` | Spakbor | front_fender | PlasticCol | 1,696 | X -0.08…0.08 · Y -1.19…-0.93 · Z 0.52…0.67 |
| `RearTiyeCover` | Spakbor | base | PlasticCol, StreakedMetal | 5,672 | X -0.16…0.16 · Y 0.45…0.74 · Z 0.40…0.73 |
| `FuelTank.000` | Tangki bahan bakar | tank | Iron | 2,400 | X -0.02…0.02 · Y -0.06…-0.02 · Z 1.07…1.08 |
| `FuelTank.001` | Tangki bahan bakar | tank | Iron | 16,128 | X -0.14…0.14 · Y -0.32…0.14 · Z 0.86…1.06 |
| `CluchBox` | Transmisi, kopling, pedal gigi | base | Iron, Light, PlasticCol | 5,428 | X -0.00…0.13 · Y -0.23…0.04 · Z 0.28…0.54 |
| `CluthCable` | Transmisi, kopling, pedal gigi | base | RubberGrid | 2,060 | X -0.10…0.11 · Y -0.66…-0.01 · Z 0.48…0.97 |
| `CluthCableLinkPort` | Transmisi, kopling, pedal gigi | base | StreakedMetal | 636 | X 0.08…0.09 · Y -0.02…-0.01 · Z 0.49…0.54 |
| `EnginrTransmission` | Transmisi, kopling, pedal gigi | base | Iron | 13,584 | X 0.10…0.14 · Y 0.12…0.19 · Z 0.41…0.48 |
| `MainTransmission` | Transmisi, kopling, pedal gigi | base | PlasticCol, StreakedMetal | 18,550 | X -0.15…0.10 · Y -0.26…0.32 · Z 0.24…0.65 |
| `ShiftLever.001` | Transmisi, kopling, pedal gigi | base | StreakedMetal | 11,264 | X -0.03…0.24 · Y -0.08…0.10 · Z 0.25…0.36 |
| `ShiftLeverPin` | Transmisi, kopling, pedal gigi | base | Iron, StreakedMetal | 10,208 | X 0.02…0.10 · Y -0.07…0.10 · Z 0.23…0.36 |
| `TransmissionDR` | Transmisi, kopling, pedal gigi | base | Iron | 5,056 | X -0.11…-0.07 · Y -0.53…-0.34 · Z 0.32…0.41 |
| `TransmissionM` | Transmisi, kopling, pedal gigi | base | Iron | 1,652 | X -0.11…-0.08 · Y -0.22…-0.14 · Z 0.43…0.51 |
| `TransmissionM.001` | Transmisi, kopling, pedal gigi | base | Iron | 1,652 | X -0.11…-0.07 · Y -0.53…-0.44 · Z 0.44…0.53 |
| `TransmissionM.002` | Transmisi, kopling, pedal gigi | base | Iron | 1,076 | X -0.11…-0.08 · Y -0.41…-0.35 · Z 0.45…0.51 |
| `TransmissionTL` | Transmisi, kopling, pedal gigi | base | Iron | 2,728 | X -0.11…-0.07 · Y -0.09…0.01 · Z 0.67…0.86 |
| `TransmissionTR` | Transmisi, kopling, pedal gigi | base | Iron | 2,728 | X -0.11…-0.07 · Y -0.22…-0.12 · Z 0.67…0.85 |
| `Text` | Tulisan pelat (dihapus) | base | PlasticCol | 4,080 | X -0.07…0.07 · Y 0.81…0.84 · Z 0.73…0.77 |
| `TextLight` | Tulisan pelat (dihapus) | base | Light | 295 | X -0.07…0.07 · Y 0.82…0.84 · Z 0.73…0.77 |
| `CompressorHousing` | Turbo & intercooler (tidak dilacak) | base | Aluminum, PlasticCol | 9,088 | X -0.24…-0.10 · Y 0.06…0.28 · Z 0.54…0.76 |
| `CompressorWheel` | Turbo & intercooler (tidak dilacak) | base | Light, PlasticCol, StreakedMetal | 2,330 | X -0.22…-0.12 · Y 0.09…0.20 · Z 0.60…0.72 |
| `DownIntercoolerFrontLink` | Turbo & intercooler (tidak dilacak) | base | RubberGrid | 680 | X -0.02…0.02 · Y -0.50…-0.46 · Z 0.17…0.22 |
| `DownInterCoolerLeftLink` | Turbo & intercooler (tidak dilacak) | base | RubberGrid | 680 | X 0.08…0.10 · Y -0.19…-0.15 · Z 0.16…0.20 |
| `TurbineHousing` | Turbo & intercooler (tidak dilacak) | base | PlasticCol, StreakedMetal | 5,760 | X -0.23…-0.10 · Y 0.18…0.34 · Z 0.54…0.70 |
| `TurbineWheel` | Turbo & intercooler (tidak dilacak) | base | Light, PlasticCol, StreakedMetal | 2,330 | X -0.22…-0.12 · Y 0.20…0.31 · Z 0.56…0.68 |
| `TurboIntercooler` | Turbo & intercooler (tidak dilacak) | base | Aluminum, PlasticCol, RubberGrid, StreakedMetal | 18,400 | X -0.27…0.27 · Y -0.51…-0.25 · Z 0.46…0.66 |
| `TurboIntercooler.001` | Turbo & intercooler (tidak dilacak) | base | Aluminum, PlasticCol | 7,888 | X -0.12…0.12 · Y -0.49…-0.10 · Z 0.12…0.30 |
| `TurboLink` | Turbo & intercooler (tidak dilacak) | base | Iron | 394 | X -0.22…-0.12 · Y 0.17…0.23 · Z 0.59…0.69 |
| `ABS` | Unit ABS | base | RubberGrid, Titanium | 2,948 | X -0.06…0.09 · Y -0.74…-0.65 · Z 0.87…0.96 |

## Objek varian LD (dihapus)

| Objek | Material | Segitiga | Bounding box |
|---|---|---|---|
| `SZH2I2Cover` | SZH2I2 | 13,624 | X -0.33…0.29 · Y 1.61…3.82 · Z -0.00…1.27 |
| `SZH2I2FrontFork` | SZH2I2 | 4,734 | X -0.38…0.38 · Y 1.39…2.36 · Z -0.01…1.46 |
