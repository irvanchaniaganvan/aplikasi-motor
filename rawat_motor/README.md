# Rawatin — aplikasi Flutter

Folder ini adalah proyek Flutter utama Rawatin. Kode aplikasi ditulis dengan Dart dan target yang dipilih adalah Android serta iOS. Proyek juga dapat dijalankan sebagai aplikasi Windows untuk pengembangan dan pengujian.

## Menjalankan di Windows

Dari folder ini, jalankan:

```powershell
flutter pub get
flutter run -d windows
```

Untuk menganalisis kode dan menjalankan tes:

```powershell
flutter analyze
flutter test
```

Android membutuhkan Android Studio/Android SDK yang terpasang dan dikonfigurasi. Build iOS membutuhkan macOS dan Xcode.

## Catatan implementasi

- Data akun demo, profil kendaraan, odometer, pengingat, dan riwayat disimpan lokal menggunakan `shared_preferences`; belum ada sinkronisasi cloud.
- Supabase Auth email/password tahap awal tersedia bila aplikasi dijalankan dengan Project URL dan publishable key:

  ```powershell
  flutter run --dart-define=SUPABASE_URL=https://PROJECT_REF.supabase.co --dart-define=SUPABASE_PUBLISHABLE_KEY=sb_publishable_...
  ```

  Ambil kedua nilai dari Project Settings → API Keys. Publishable key memang untuk client app; jangan memakai database password atau `service_role` key di Flutter. Tanpa konfigurasi, mode akun lokal demo tetap berjalan. Auth cloud belum menyinkronkan profil/perawatan dan tidak menghapus data lokal.
- Supabase Auth opsional untuk pengembangan. Berikan Project URL dan publishable key saat menjalankan aplikasi:

  ```powershell
  flutter run --dart-define=SUPABASE_URL=https://PROJECT_REF.supabase.co --dart-define=SUPABASE_PUBLISHABLE_KEY=sb_publishable_...
  ```

  Nilainya ada di Project Settings → API Keys pada dashboard Supabase. Publishable key memang untuk client app; jangan gunakan database password atau `service_role` key di Flutter. Tanpa konfigurasi tersebut, alur akun lokal demo tetap digunakan. Cloud auth tahap ini belum menyinkronkan profil atau data perawatan, dan tidak menghapus data lokal.
- **Pemulihan kata sandi Supabase:** di dashboard buka Authentication → Email Templates → Reset Password, lalu pastikan email pemulihan menampilkan kode `{{ .Token }}`. Rawatin meminta kode ini dan memverifikasinya langsung di aplikasi; tautan default yang mengarah ke `localhost` tidak diperlukan. Setelah meminta reset, cek inbox/spam dan masukkan kode sebelum kedaluwarsa.
- PRD dan status implementasi proyek berada di `../PRD.md` dan `../PROJECT_STATUS.md`. Untuk melanjutkan setelah sesi terputus, baca juga `../AGENTS.md` dan cek `git status` sebelum mengubah berkas.
