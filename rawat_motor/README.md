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

- Data akun demo, profil kendaraan, odometer, pengingat, dan riwayat tetap disimpan lokal menggunakan `shared_preferences`. Dengan Supabase Auth, pengguna dapat membuat cadangan satu arah profil kendaraan dan data perawatan melalui menu akun **Cadangkan ke cloud** setelah menjalankan `backend/supabase/001_initial_schema.sql`. Backup tidak menghapus data lokal, tidak menimpa row cloud yang sudah ada, dan tidak menyinkronkan foto, perjalanan, atau kredensial lokal. Ini belum merupakan restore atau sinkronisasi dua arah.
- Supabase Auth email/password tahap awal tersedia bila aplikasi dijalankan dengan Project URL dan publishable key:

  ```powershell
  flutter run --dart-define=SUPABASE_URL=https://PROJECT_REF.supabase.co --dart-define=SUPABASE_PUBLISHABLE_KEY=sb_publishable_...
  ```

  Ambil kedua nilai dari Project Settings → API Keys. Publishable key memang untuk client app; jangan memakai database password atau `service_role` key di Flutter. Tanpa konfigurasi, mode akun lokal demo tetap berjalan. Auth cloud tidak otomatis menyinkronkan profil/perawatan dan tidak menghapus data lokal; cadangan cloud dilakukan manual dari menu akun.
- Supabase Auth opsional untuk pengembangan. Berikan Project URL dan publishable key saat menjalankan aplikasi:

  ```powershell
  flutter run --dart-define=SUPABASE_URL=https://PROJECT_REF.supabase.co --dart-define=SUPABASE_PUBLISHABLE_KEY=sb_publishable_...
  ```

  Nilainya ada di Project Settings → API Keys pada dashboard Supabase. Publishable key memang untuk client app; jangan gunakan database password atau `service_role` key di Flutter. Tanpa konfigurasi tersebut, alur akun lokal demo tetap digunakan. Auth tidak otomatis menyinkronkan data atau menghapus data lokal; cadangan cloud dilakukan manual dari menu akun.
- **Menjalankan Windows dengan Supabase dari VS Code:** atur environment variable pengguna Windows dari PowerShell (ganti contoh dengan nilai proyekmu):

  ```powershell
  [Environment]::SetEnvironmentVariable('SUPABASE_URL', 'https://PROJECT_REF.supabase.co', 'User')
  [Environment]::SetEnvironmentVariable('SUPABASE_PUBLISHABLE_KEY', 'sb_publishable_...', 'User')
  ```

  Setelah itu tutup semua jendela VS Code dan buka ulang agar environment baru terbaca. Di panel Run and Debug (Ctrl+Shift+D), pilih **Rawatin Windows — Supabase**, lalu tekan F5 (atau Fn+F5). Konfigurasi tersebut membaca kedua nilai dari environment Windows dan tidak menyimpan key di repository. Ambil URL serta publishable key dari Supabase → Project Settings → API Keys; jangan gunakan `service_role` key. Konfigurasi **Rawatin Windows** yang lama tetap menjalankan mode demo.
- **Pemulihan kata sandi Supabase:** template bawaan mengirim tautan. Untuk tautan `localhost` yang gagal dibuka, salin tautan asli langsung dari email (klik kanan tautan → **Copy Link**, jangan salin URL error browser) lalu tempel pada dialog Rawatin bersama kata sandi baru. Tautan hanya bisa dipakai sekali dan cepat kedaluwarsa.
- PRD dan status implementasi proyek berada di `../PRD.md` dan `../PROJECT_STATUS.md`. Untuk melanjutkan setelah sesi terputus, baca juga `../AGENTS.md` dan cek `git status` sebelum mengubah berkas.
