# MotorcycleCare

MotorcycleCare adalah aplikasi Android untuk mencatat dan memantau perawatan motor. Aplikasi ini dipakai oleh
tiga role: **Motorcycle Owner** memantau jadwal servis tiap komponen berdasarkan odometer dan waktu,
**Mechanic** mencari motor pelanggan dan mencatat servis, dan **Admin** mengelola akun, katalog motor, serta
aturan perawatan. Status komponen menjadi *due soon* saat pemakaian mencapai 80 % interval dan *overdue* saat
mencapai 100 % (km atau bulan, mana yang lebih dulu).

## Fitur

**Semua role**
- Lupa password: reset dengan kode 6 digit yang dikirim ke email

**Motorcycle Owner**
- Registrasi dan login
- Menambah dan memilih motor dari katalog
- Update dan konfirmasi odometer, beserta riwayat bacaan odometer
- Jadwal perawatan dan status setiap komponen
- Pengingat perawatan yang tersimpan, dengan notifikasi lokal
- Mencatat perawatan beserta foto nota servis (JPG, PNG, WEBP, HEIC, maks. 5 MB)
- Riwayat perawatan, termasuk nama mekanik yang mencatat
- Memberi rating kepada mekanik yang pernah menservis motor
- Profil dan pengaturan notifikasi

**Mechanic**
- Registrasi dengan nama bengkel dan login
- Mencari motor berdasarkan nomor plat, dan mendaftarkan motor untuk pelanggan
- Antrean pekerjaan hari ini
- Inspeksi, pencatatan servis, dan lampiran nota
- Memperbarui pengingat pemilik saat servis disimpan
- Riwayat servis, statistik (hari ini, minggu ini, bulan ini) dan daftar komponen overdue
- Rating dan ulasan dari pemilik motor
- Data pribadi dan data bengkel

**Admin**
- Registrasi dengan staff code dan login
- Mengelola user (tambah, ubah, nonaktifkan, hapus)
- Mengelola katalog motor dan aturan perawatan
- Laporan sistem dengan ekspor CSV
- Daftar perubahan terbaru (*recent changes*)

## Teknologi

- Flutter dan Dart (SDK `>=3.4.0 <4.0.0`)
- Supabase: Auth, Database (PostgreSQL dengan Row Level Security), Storage, dan Edge Functions
- Package utama:
  - `supabase_flutter`: koneksi ke Supabase
  - `image_picker`: memilih foto nota
  - `flutter_local_notifications`: notifikasi pengingat
  - `share_plus`: membagikan laporan CSV
  - `google_fonts` dan `flutter_svg`: font dan ikon

## Struktur Folder

```
lib/
├── main.dart          # entry point, memilih backend demo atau Supabase
├── app.dart           # MaterialApp dan pemulihan sesi login
├── config.dart        # URL dan key Supabase dari --dart-define
├── models/            # model domain, sesuai tabel database
├── data/              # interface Backend, data demo, dan implementasi Supabase
├── state/             # AppState: state dan logika aplikasi untuk semua role
├── services/          # notifikasi pengingat lokal
├── screens/           # layar aplikasi: auth/, owner/, mechanic/, admin/
├── theme/             # warna dan tema
├── widgets/           # komponen UI dan ikon yang dipakai bersama
└── utils/             # format angka dan tanggal
supabase/
├── schema.sql         # tabel, trigger, fungsi, RLS, dan storage policy
├── seed.sql           # katalog motor, aturan perawatan, bengkel, dan staff code
├── migration_v2.sql   # migrasi dari skema versi 1
└── functions/         # Edge Functions admin-create-user dan admin-delete-user
```

## Menjalankan Aplikasi

**Prasyarat**
- Flutter SDK 3.22 atau lebih baru
- Android SDK (melalui Android Studio), dengan emulator atau perangkat Android

**Mode data demo**

```bash
flutter pub get
flutter run
```

Tanpa konfigurasi Supabase, aplikasi berjalan dengan data demo di memori. Data kembali ke kondisi awal setiap
kali aplikasi dibuka ulang.

**Build APK**

```bash
flutter build apk --release
```

File APK ada di `build/app/outputs/flutter-apk/app-release.apk`.

## Akun Demo

| Role | Email | Password |
|---|---|---|
| Motorcycle Owner | rizky@mail.com | rizky123 |
| Mechanic | budi@mail.com | budi123 |
| Admin | dina@mail.com | dina123 |

Di mode demo, layar Log in menampilkan chip **Try a demo account** (Owner, Mechanic, Admin) yang mengisi email dan
password akun di atas tanpa langsung login. Untuk registrasi akun Admin baru, gunakan staff code `ADM-2026`. Kode
reset password untuk semua akun demo adalah `123456`. Akun demo lainnya tercantum di `lib/data/mock_data.dart`.

## Konfigurasi Supabase (opsional)

1. Buat project baru di Supabase.
2. Di SQL Editor, jalankan `supabase/schema.sql`, lalu `supabase/seed.sql`. Untuk project yang masih memakai
   skema versi 1, jalankan `supabase/migration_v2.sql` lebih dulu.
3. Di **Authentication → Sign In / Providers → Email**, matikan **Confirm email**. Pengaturan ini dibutuhkan untuk
   registrasi Mechanic dan Admin.
4. Agar reset password memakai kode 6 digit, buka **Authentication → Emails → Templates → Reset Password**
   (di dashboard versi lama: **Authentication → Email Templates → Reset Password**). Ganti isi email bawaan, yang
   berisi tautan, dengan teks yang memuat `{{ .Token }}`:

   Subject:
   ```
   Your MotorcycleCare reset code
   ```
   Message body:
   ```html
   <h2>Reset your password</h2>
   <p>Enter this code in the MotorcycleCare app to set a new password:</p>
   <p style="font-size:28px;font-weight:bold;letter-spacing:6px">{{ .Token }}</p>
   <p>The code works for a limited time. If you didn't ask to reset your password, you can ignore this email.</p>
   ```

   Aplikasi meminta tepat 6 digit, jadi biarkan **Email OTP Length** di **Authentication → Sign In / Providers →
   Email** bernilai 6 (bawaan). Layanan email bawaan Supabase hanya mengirim beberapa email per jam; untuk
   pemakaian nyata, atur SMTP sendiri di **Authentication → Emails → SMTP Settings**.
5. Deploy Edge Functions:
   ```bash
   npx supabase functions deploy admin-create-user
   npx supabase functions deploy admin-delete-user
   ```
6. Salin `supabase.example.json` menjadi `supabase.json`, lalu isi `SUPABASE_URL` dan `SUPABASE_KEY` dengan
   Project URL dan *publishable key*. File `supabase.json` sudah tercantum di `.gitignore` dan tidak boleh
   di-commit.
7. Jalankan aplikasi:
   ```bash
   flutter run --dart-define-from-file=supabase.json
   ```

`.vscode/launch.json` juga menyediakan dua konfigurasi: **MotorcycleCare (Supabase)** dan
**MotorcycleCare (demo data)**.

## Dokumen Desain

- `docs/diagrams/MotorcycleCare.drawio`: use case diagram, class diagram, activity diagram (Motorcycle Owner,
  Mechanic, Admin), sequence diagram, ERD, dan DFD level 0 sampai 2.
- `docs/CONSISTENCY.md`: pemetaan elemen diagram ke layar, class, dan tabel database.
- `tools/diagrams/check_drawio.py`: pemeriksaan struktur file draw.io (id unik, edge tanpa ujung menggantung, bentuk
  baru yang bertumpuk).
- `docs/design/welcome-screen.md`: konsep, storyboard, dan spesifikasi welcome screen 3D; aset dibuat dengan
  pipeline `tools/welcome_render/`. Model 3D "Motorcycle SZH2I2 Demo" oleh ChamberSu (CC BY 4.0, dimodifikasi),
  rincian kredit dan perubahan di `docs/ASSETS.md`.
- `tools/auth_render/`: render motor di hero band layar Login, Create account, dan Reset password, dan render motor sport untuk hero gelap dashboard Owner (`assets/bikes/sport.webp`, model 3D yang sama). Gambar matic (`assets/bikes/matic.webp`) adalah foto dari pemilik proyek, bukan render; lihat `docs/ASSETS.md`.
- File Figma di root repo: desain antarmuka untuk setiap role.
  - `MotorcycleCare – User App Prototype.fig`
  - `MotorcycleCare - Mechanic UI (Orange).fig`
  - `MotorcycleCare — Admin App.fig`
