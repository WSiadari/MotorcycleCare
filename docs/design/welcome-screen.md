# Welcome Screen: "Living Service Manual"

Welcome screen adalah satu halaman buku manual servis yang hidup. Motor sport demo tampil sebagai "Fig. 1" di
latar studio terang. Odometer berjalan, komponen yang mendekati jadwal servis mulai terangkat dari dudukannya,
inspeksi singkat membuka body panel, lalu motor menyatu kembali dan **hanya komponen yang butuh perhatian yang
tetap terbuka**. Setelah intro, **Showcase** berjalan sendiri dan berulang: satu per satu komponen ditampilkan menurut
prioritas servis, lengkap dengan aturan interval dan batang interval di pita km.

Rantai cerita: motor → komponen → kilometer → kebutuhan servis → tindakan (Get started).

## File

| File | Isi |
|---|---|
| `lib/screens/auth/welcome_screen.dart` | `WelcomeScreen` (API tetap): halaman, controller timeline, skip, scrub, fokus, lifecycle, reduced motion, pin debug, registrasi lisensi |
| `lib/screens/auth/welcome/figure_manifest.dart` | model + parser `assets/welcome/manifest.json` |
| `lib/screens/auth/welcome/figure_timeline.dart` | fungsi murni: babak, `t → km`, keausan → lift, progres panel, callout, transform layer, posisi anchor, layout zona |
| `lib/screens/auth/welcome/figure_stage.dart` | loader aset (decode seukuran tampilan), `FigurePainter`, video reveal, fallback |
| `lib/screens/auth/welcome/figure_callouts.dart` | teks dan ukuran label, solver rel, painter leader/glyph, widget label |
| `lib/screens/auth/welcome/odometer_strip.dart` | digit bergulir, pita km (termasuk jendela overview dan batang interval Showcase), readout, gesture scrub |
| `lib/screens/auth/welcome/showcase.dart` | `ShowcaseSequencer` (urutan, `next`/`pause`/`resumeAfterIdle`/`reset`, murni) dan `ShowcasePhase` (fase per langkah) |
| `lib/screens/auth/welcome/welcome_demo.dart` | skenario demo dan `ComponentStatus.calculate` (tanggal beku) |
| `lib/screens/auth/welcome/welcome_route.dart` | transisi ke Register/Login |
| `lib/theme/motion.dart` | token motion |
| `tools/welcome_render/` | pipeline Blender (lihat README di folder itu) |

## Data demo

Rule tipe sport diambil dari `MockData` (katalog bertipe sport, tanpa menyebut model atau merek). Tanggal referensi
beku 21 Nov 2026. Semua status dihitung dengan `ComponentStatus.calculate`.

| # | Komponen | Anchor di model | Servis terakhir | Di 12.750 km |
|---|---|---|---|---|
| 01 | Brake pads | kaliper depan kiri (`FrontBreak`) | 2.500 km, 10 Mar 2026 | overdue, lewat 250 km (12.500) |
| 02 | Engine oil | tutup pengisian + dipstick (`OilFillCap`); cartridge filter ikut keluar | 10.000 km, 2 Sep 2026 | due soon, 250 km lagi (13.000) |
| 03 | Air filter | kotak air filter (`AirFilter`) | 5.000 km, 15 Jun 2026 | on track, 2.250 km lagi |
| 04 | Spark plug | puncak kepala silinder atas (`CylinderTop`) | 6.000 km, 20 Mei 2026 | on track, 3.250 km lagi |

Indeks diurutkan menurut urgensi, yang pada tampak kiri (motor menghadap kiri) juga berarti kiri ke kanan.
Busi tidak ada di model, jadi labelnya "Spark plug, cylinder head".
Kepala silinder hanya diberi sorotan; tidak ada objek yang dikesankan sebagai busi. Drive chain (model memakai belt),
coolant (tidak ada radiator), baterai dan turbo tidak diberi status.

## Storyboard intro (9,0 detik, sekali per sesi)

| Waktu | Babak | Yang terjadi |
|---|---|---|
| 0,0–2,4 s | Reveal | Klip 60 fps: orbit dari 3/4 depan rendah (yaw 50°, elevasi 3°) ke kamera figure (yaw 17°, elevasi 6°), soft start dan settle panjang. Pita km tergambar kiri → kanan (1,6–2,2 s). Crossfade 150 ms ke layer di 2,25–2,4 s. |
| 2,4–4,6 s | Kilometres | Odometer 0 → 12.750 (kurva odometer). Pada ≥ 80 % sebuah komponen terangkat 25 %, pada ≥ 100 % lepas penuh. Penanda jatuh tempo di pita berganti warna saat jarum melewatinya. |
| 4,6–7,2 s | Inspection | Panel terbuka berurutan (fairing → spakbor → tangki → belly → side cover → jok → tail, stagger 80 ms, spring tanpa pantulan). Tangki terangkat bersama cover-nya, membuka air box dan kepala silinder (sorotan). Fokus berurutan 01 → 04 (360 ms per komponen; urutan menurut urgensi): label penuh, cincin oranye di anchor, veil tipis di bagian lain, readout di bawah pita, dan segmen jarak tersisa di pita. |
| 7,2–8,4 s | Focus | Panel menyatu kembali (stagger terbalik 60 ms). Komponen sehat kembali ke dudukan dan labelnya menciut menjadi indeks. Brake pads dan engine oil tetap keluar dengan label penuh. Readout: "Brake pads overdue · next: Engine oil in 250 km". |
| 8,4–9,0 s | Rest | Jarum bergoyang sekali (±300 km, visual saja), petunjuk "Drag the ruler" memudar setelah 1,5 s. Tombol Replay muncul. Showcase dimulai. |

Perubahan terhadap spesifikasi awal (8,4 s): babak inspection diperpanjang menjadi 2,6 s supaya label muncul
**satu per satu** (sequential focus); total 9,0 s (+7 %).

## Layout

- Header 48 dp: wordmark + `DEMO · SAMPLE DATA`.
- Zona figure, tinggi `clamp(min(tinggiLayar × 0,54, ruangSisa), 380, 520)`, dengan `ruangSisa` = tinggi yang membuat
  headline dan body tetap utuh di atas CTA yang dipin. Latar studio `#F3EEE8`. Dari atas ke bawah: rel label
  atas, area figure, rel label bawah, strip odometer (digit, pita km, readout).
- Lebar motor = `min(lebarLayar − 60, 440)`, dikecilkan bila tinggi zona tidak cukup untuk pose exploded
  (0,78 × lebar motor). Margin 30 dp kiri-kanan memberi ruang negatif dan tempat bagi panel yang bergerak.
- Caption `Fig. 1 — Demo sport bike`, dilengkapi `at 12,750 km` setelah odometer selesai menghitung (mengikuti km
  saat scrub); headline (30/34 di layar < 760 dp), body.
- **CTA dipin di bawah** (Get started, Log in, kredit CC BY): selalu bisa diketuk sejak frame pertama di semua
  tinggi layar. Sisa halaman bisa di-scroll.

## Visual dan tipografi

- Warna: halaman `#FCF8F4`, studio `#F3EEE8`, ink `#1E1A17`, muted `#6F6862`, hairline `#EFE6DC`. Oranye hanya
  untuk CTA, cincin fokus, dan garis di bawah digit terakhir odometer.
- Status: ok `#2A7337`, due soon `#A4521C`, overdue `#B02E25`. Bentuk glyph: lingkaran kosong, setengah terisi,
  penuh. Status selalu disertai teks ("250 km left", "250 km overdue").
- Font dibundel (`assets/fonts/`): Plus Jakarta Sans untuk kata, JetBrains Mono (tabular figures) untuk angka.
  Ukuran di zona figure: 26 (odometer), 13 (nama komponen), 12 (nilai, indeks, pita, readout).

## Lookdev (varian B2)

Cat graphite semi-gloss (`#292725`, roughness 0,34, coat 0,55), alloy gunmetal brushed; swingarm, rangka, dan
trim logam panel memakai alloy gelap supaya komponen terlacak menonjol; baja, cakram
bertekstur halus, titanium knalpot, kaliper satin hitam dengan tepi machined (Pointiness), karet ban dan jok dengan
mikro-noise, selang bertekstur, windshield asap, lensa bening. Varian B (gloss) disetujui, lalu dikurangi
kilap coat-nya karena terlihat seperti krom. Aksen oranye di shock dicoba (B2o) dan tidak dipakai: hampir tidak
terlihat karena tertutup tail, dan oranye sudah menjadi warna fokus UI.

Lighting high-key: softbox atas, dua strip vertikal (belakang dan depan, sisi kamera), fill rendah, kartu negative
fill di atas tail (siluet tail tetap terbaca di latar terang), world abu-abu hangat, shadow catcher. Color management AgX (Medium High Contrast). Render Cycles + OpenImageDenoise.

## Pose exploded

Tiga alternatif dibandingkan di layout ponsel 360 × 780 dp (`design_source/renders/preview/mock_poses.png`):
A compact (60 % dari B), B balanced, C dramatic. Dipilih **B**: pemisahan jelas, mesin dan rangka terlihat, tetap
ada ruang negatif. C membuka paling banyak tetapi panel atas menumpuk di dekat rel atas dan fairing hampir keluar
layar. Arah gerak dominan vertikal karena ruang kosong pada layar portrait ada di atas dan bawah motor.

| Grup | Arah (sumbu world, +X = sisi kamera) | Jarak |
|---|---|---|
| fairing | depan-atas, sedikit ke kamera | 0,30 |
| tank (tangki + cover) | atas | 0,36 |
| side_cover | ke kamera dan turun | 0,26 |
| belly | ke kamera, sedikit turun | 0,12 |
| seat | atas, sedikit ke belakang | 0,30 |
| tail | belakang-atas | 0,26 |
| front_fender | atas | 0,14 |
| air_filter | atas, ke kamera | 0,24 |
| oil_cap (tutup + dipstick) | atas sepanjang sumbu tutup | 0,32 |
| engine_oil (filter) | tetap di dudukan (hanya 0,04 ke kamera, tanpa pecahan lepas) | 0,04 |
| brake_front | menjauhi cakram, ke kamera dan turun (bebas dari siluet fairing) | 0,26 |

## Struktur layer dan sinkronisasi

- 11 layer bergerak (7 panel, 4 komponen) masing-masing dengan pass **context** dan **isolated**, plus
  `base_shadowed`/`base_clean`, `cylinder_head_glow`, `shadow_floor`/`shadow_floor_open`.
- Pass context memakai holdout untuk objek yang menutupinya dari z-order di bawahnya, sehingga tumpukan pass context
  = render beauty (PSNR 43 dB). Begitu layer terangkat, pass context crossfade ke isolated (lift 0 → 0,3) dan z-order
  layer pindah ke urutan exploded.
- Satu sumber kebenaran: `FigureTimeline.at(t, manifest, scrubKm, focusKey)` → km → keausan (lewat
  `ComponentStatus.calculate`) → lift (0 / 0,25 / 1) → transform layer → posisi anchor → geometri callout. Painter
  dan callout membaca transform yang sama (`layerDestRect` dan `anchorOnScreen`); test memastikan selisihnya
  ≤ 1,5 dp di 65 titik timeline × 8 nilai scrub.
- Rendering: satu `CustomPainter` menggambar semua layer dengan `drawImageRect` (opacity lewat `Paint`, veil sebagai
  satu rect); tidak ada `saveLayer` dan tidak ada `BackdropFilter`. Gambar di-decode seukuran tampilan
  (`ResizeImage`, lebar kotak figure × DPR).

Intro berjalan sendiri pada setiap cold start; tidak perlu sentuhan apa pun. Pemutaran otomatis (intro dan
Showcase) tidak memakai haptic; haptic hanya untuk aksi pengguna (scrub melewati penanda, CTA).

## Showcase (berulang)

Menggantikan aturan lama "tidak ada loop". Setelah intro (atau langsung dari komposisi akhir bila welcome dibuka lagi
dalam sesi yang sama, misalnya setelah logout), tur menampilkan komponen menurut prioritas servis (sisa km terkecil
lebih dulu, `WelcomeDemo.byPriority`):

| Langkah | Komponen | Readout | Interval di pita |
|---|---|---|---|
| 1 | Brake pads (overdue) | Brake pads · overdue by 250 km | 2.500 → 12.500 km, lewat 250 km (merah) |
| 2 | Engine oil (due soon) | Engine oil · 250 km left | 10.000 → 13.000 km |
| 3 | Air filter (on track) | Air filter · 2,250 km left | 5.000 → 15.000 km |
| 4 | Spark plug (on track) | Spark plug · 3,250 km left | 6.000 → 16.000 km |
| 5 | Overview 1,2 s | Brake pads overdue · next: Engine oil in 250 km | tanpa batang |

Satu langkah komponen 3,4 s (`Motion.showcaseEnter` 1.000 ms + `Motion.showcaseDwell` 2.400 ms); satu siklus 14,8 s.
Semua nilai berasal dari `welcome_demo.dart` / `ComponentStatus.calculate`, semua durasi dan kurva dari
`lib/theme/motion.dart`.

| Waktu dalam langkah | Yang terjadi |
|---|---|
| 0–200 ms | Label yang tidak penuh di langkah baru terlipat lebih dulu, jadi dua label penuh tidak pernah berebut tempat. |
| 0–600 ms | Komponen sebelumnya kembali (komponen bermasalah tetap setengah keluar, yang sehat duduk lagi); komponen baru naik 8 dp dengan spring komponen. Cincin oranye pindah ke anchor baru; callout lain 40 %. Veil 18 % tetap konstan antar dua komponen dan memudar dari/ke overview. Komponen lama dan baru di-crossfade di atas veil. Spark plug tidak bergerak: hanya sorotan `cylinder_head_glow`. |
| 200–700 ms | Label fokus terbuka dengan satu baris aturan ("Every 3,000 km or 4 months · last at 10,000 km"; dua baris bila tidak muat), di atas alas kertas tipis. Leader mengikuti anchor setiap frame. |
| 300–1.000 ms | Di pita (yang selama tur memakai jendela overview 1.500–17.000 km; masuk sekali di awal tur, 480 ms): batang interval dari servis terakhir ke jatuh tempo, terisi sampai 12.750 (decelerate, warna status; lewat jatuh tempo merah). Penanda jatuh tempo berdenyut sekali (1 → 1,15 → 1, 400 ms). |
| 400–900 ms | Readout berganti (crossfade 500 ms + geser 6 dp), angka menghitung naik 320 ms. Sebelum 400 ms readout masih menyebut langkah sebelumnya. |
| 1.000–3.400 ms | Diam. Tidak ada controller yang berjalan; langkah berikutnya dijadwalkan dengan `Timer`, jadi tidak ada frame. |

Tidak ada orbit kamera atau klip reveal di dalam loop.

## Lapisan informasi

- **Label** (rel atas/bawah, jarak minimum 16 dp, paling banyak dua label penuh: yang paling mendesak): baris 1
  indeks + nama, baris 2 jatuh tempo dan status dalam kata ("12,500 km · overdue", "13,000 km · due soon"). Label
  yang lebih tinggi (fokus) tumbuh ke arah figure, tidak pernah keluar zona; saat fokus label lain menjadi indeks
  tanpa leader. Saat difokuskan: satu baris aturan ("Every 3,000 km or 4 months · last at 10,000 km", dua
  baris bila tidak muat) di atas alas kertas tipis. Label komponen sehat menciut menjadi indeks + glyph, dengan leader yang lebih tipis.
- **Leader** hairline ink di atas garis krem 3 dp supaya tetap terbaca di atas logam.
- **Glyph anchor** 9 dp (kosong / setengah / penuh). Pada babak Kilometres glyph menyala begitu komponen mencapai 80 %.
- **Phantom dan garis lintasan**: komponen yang terangkat meninggalkan bayangan pucat di posisi asalnya, dan garis
  putus-putus menghubungkan posisi asal ke posisi terangkat (konvensi gambar exploded).
- **Cincin "beneath"** (putus-putus) pada anchor air filter dan kepala silinder selama panel tertutup: bagian itu ada
  di bawah panel, bukan panelnya.
- **Pita km** (rentang 5.000 km, jarum di tengah): label skala tiap 2.500 km (tidak di dekat jarum), penanda jatuh
  tempo berbentuk sesuai status, indeks digeser menjauhi jarum, panah tepi (◂ 01, 04 ▸) untuk jatuh tempo di luar
  rentang, segmen sisa jarak berwarna status untuk komponen yang sedang difokuskan. Selama Showcase pita memakai
  jendela overview (semua interval servis terlihat) dengan batang interval komponen yang sedang ditampilkan.
- **Readout** di bawah pita: saat fokus berurutan "02 Engine oil · every 3,000 km  250 km left" (angka menghitung
  naik); setelahnya komponen overdue lebih dulu: "Brake pads overdue · next: Engine oil in 250 km". Selama Showcase:
  "Brake pads · overdue by 250 km", "Engine oil · 250 km left", dan seterusnya. Setiap angka hanya muncul di satu
  tempat: jatuh tempo di label dan pita, sisa jarak di readout. Readout bukan live region: perubahan otomatis tidak
  diumumkan pembaca layar; label figure tetap merangkum status semua komponen.

## Interaksi

- Ketuk figure saat intro: semua elemen menuju komposisi akhir dalam 350 ms (kurva standard), lalu Showcase dimulai.
- Ketuk komponen, label, atau indeks saat Showcase: tur berhenti dan komponen itu difokuskan. Setelah 6 s tanpa
  interaksi (`Motion.showcaseResumeIdle`), tur berlanjut dari komponen sesudah yang terakhir difokuskan.
- Drag horizontal di figure atau pita: scrub 0–20.000 km (30 km/dp). Lift komponen mengikuti status lewat spring;
  haptic `selectionClick` saat jarum melewati penanda jatuh tempo; dilepas → kembali ke 12.750 dengan spring. Scrub
  menghentikan Showcase selama drag; 6 s setelah dilepas tur berlanjut.
- Ketuk label: fokus komponen (terangkat 8 dp, cincin oranye, bagian lain diredupkan dan didesaturasi, label
  menampilkan interval dan servis terakhir). Ketuk area kosong untuk menutup.
- Replay (muncul di tempat petunjuk "Drag the ruler" setelah petunjuk memudar, target 48 dp): intro dari babak
  Kilometres tanpa klip reveal, lalu Showcase dari komponen pertama.
- CTA: skala 0,97 dengan spring UI + `lightImpact`. Transisi 420 ms: figure memudar dan naik 16 dp, halaman tujuan
  naik 24 dp dengan fade; back membalik. Selama halaman lain menutup welcome, Showcase berhenti dan berlanjut saat
  kembali.

## Ketahanan

- Reduced motion (`MediaQuery.disableAnimations`; di Android engine Flutter mengisinya dari *Transition animation
  scale* = 0, bukan dari *Animator duration scale*): tanpa klip, tanpa intro,
  tanpa Showcase; komposisi akhir statis, callout fade 200 ms, scrub tanpa spring. Tetap bisa diketuk.
- Pembaca layar (`MediaQuery.accessibleNavigation`; engine menyalakannya begitu layanan aksesibilitas membaca node,
  mematikannya saat touch exploration/aksesibilitas mati): tanpa Showcase otomatis. Perubahan harus bertahan 400 ms
  (`Motion.showcaseBlockDebounce`) sebelum tur berhenti, karena tooling seperti `uiautomator dump` menyalakannya
  sekitar 70 ms. Saat mati lagi, tur mulai dari komponen pertama.
- Lifecycle: aplikasi `paused`/`hidden` → timeline, video, controller Showcase, dan semua timer berhenti; kembali
  saat intro → komposisi akhir lalu Showcase; kembali saat Showcase → lanjut ke langkah berikutnya (bukan intro).
  `inactive` (overlay sistem singkat) tidak menghentikan apa pun. Route lain menutup welcome → ticker berhenti
  (TickerMode), video di-pause, Showcase berhenti; kembali → langkah berikutnya.
- Intro sekali per sesi (`WelcomeScreen.autoplayedThisSession`): setelah logout langsung komposisi akhir, lalu
  Showcase.
- Kegagalan aset: layer gagal → `figure_final.webp` statis dengan callout. Manifest gagal → halaman tanpa figure;
  teks dan CTA tetap jalan. Video gagal → mulai dari babak Kilometres.

## Pengukuran

Perangkat: OPPO CPH1823 (Android 8.1, MediaTek Helio P60, 360 × 732 dp di 3,0x), build profile, peluncuran pertama
setelah install. Diukur dengan `flutter drive --profile --target=test_driver/welcome_app.dart
--driver=test_driver/welcome_app_test.dart` (`traceAction` + `TimelineSummary`; ringkasan di `.review/perf/`).

| Rentang | Frame | Build p90 / p99 | Raster p90 / p99 | Terburuk | Jank (> 16,7 ms) |
|---|---|---|---|---|---|
| Babak 2–5 (setelah handoff) | 363 | 3,1 / 5,5 ms | 10,3 / 13,4 ms | 30,9 ms | 3 frame (0,83 %) |
| Scrub (3 × maju-mundur) | 351 | 4,8 / 6,5 ms | 10,7 / 12,7 ms | 13,9 ms | 0 |

- Frame pertama welcome: 34 ms setelah `runApp`; manifest + semua layer ter-decode: 207 ms (poster tampil lebih dulu).
- Memori gambar ter-decode: 4,90 MB (layer di-decode seukuran tampilan, bukan resolusi aset).
- Tiga frame lambat di babak 2 berasal dari kompilasi shader Skia pertama kali (OpenGL, Android 8.1). Sebagian besar
  shader sudah dikompilasi lebih awal dengan menggambar primitif figure sekali di bawah poster; sisanya tersimpan di
  cache shader persisten Skia setelah peluncuran pertama.
- Ukuran APK release (fat, 3 ABI): 54,0 MB → 58,9 MB (+5,2 MB): aset welcome +2,45 MB, font +0,27 MB, dex
  (`video_player`/Media3) +0,64 MB, Dart AOT +1,84 MB.
- Aset produksi `assets/welcome/`: 2,35 MB (WebP 2.0x + 3.0x, video 1,25 MB, poster, fallback), di bawah budget 4,5 MB.

### Showcase (OPPO CPH1823, build profile, satu siklus dalam tiga trace)

| Rentang | Frame | Raster p50 / p90 / p99 | Terburuk | > 16,7 ms |
|---|---|---|---|---|
| Transisi Showcase (semua, 3 trace) | 337 | 10,5 / 11,3 / 16,0 ms | 25,1 ms | 3 (0,9 %) |
| Transisi tanpa 60 ms pertama setelah dwell | 312 | – / 11,2 / 14,6 ms | 16,0 ms | 0 |
| Dwell 2,4 s | 0 | – | – | – |

- Setiap langkah: ~1.000 ms berisi 60–66 frame, lalu 2.406–2.422 ms tanpa satu frame pun (controller berhenti,
  langkah berikutnya dari `Timer`).
- Tiga frame di atas 16,7 ms semuanya jatuh di 60 ms pertama setelah dwell: GPU turun clock selama 2,4 s tanpa
  frame dan butuh beberapa frame untuk naik lagi. Ini harga dari dwell tanpa frame.
- Label yang diredupkan dan crossfade readout memakai alfa warna teks/glyph, bukan `Opacity`: `saveLayer` per frame
  turun dari 4,9 ke 0 (p90 12,75 → 11,3 ms).
- Memori (build release, layar menyala, tur berjalan tanpa disentuh, `dumpsys meminfo` tiap ~34 s,
  `.review/perf/showcase_memory.tsv`): PSS 176 MB setelah 35 s, turun pelan ke 172 MB sampai menit ke-10; native heap
  tetap 31–33 MB, Java heap 3,3 MB, jumlah thread 39–40. Sekitar menit ke-10 PSS naik sekali ke 180 MB lewat
  *EGL mtrack* (buffer surface jendela milik sistem, +8 MB), lalu datar di 180 MB sampai menit ke-14. Tidak ada
  pertumbuhan yang terus naik.

## Pin debug

Hanya di debug build:

```bash
flutter run --dart-define=WELCOME_T=0.6          # bekukan timeline di 0..1
flutter run --dart-define=WELCOME_KM=13100       # bekukan odometer (mode scrub)
```

Golden Showcase memakai parameter konstruktor `WelcomeScreen(pinShowcase: 'brake_pads')` (fokus yang sudah
mengendap).

## Render ulang

Lihat `tools/welcome_render/README.md`. Setelah aset berubah, perbarui golden:
`flutter test --update-goldens test/welcome_golden_test.dart`.
