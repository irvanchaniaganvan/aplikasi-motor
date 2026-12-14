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

- Profil kendaraan, odometer, pengingat, dan riwayat tetap tersimpan lokal menggunakan `shared_preferences`. Setelah login Supabase, aplikasi menggabungkan kendaraan yang hanya ada di salah satu sisi: data lokal yang belum ada di cloud diunggah dan data cloud yang belum ada lokal diunduh. ID yang ada di kedua sisi tetapi isinya berbeda dilaporkan sebagai konflik dan tidak ditimpa. Backup/pemulihan manual tetap tersedia. Sinkronisasi saat ini berjalan saat login, bukan real-time setelah setiap edit. Foto motor, nota, perjalanan, dan kredensial lokal masih dikecualikan; sinkron foto privat dengan persetujuan eksplisit belum diimplementasikan.
- Supabase Auth email/password tahap awal tersedia bila aplikasi dijalankan dengan Project URL dan publishable key:

  ```powershell
  flutter run --dart-define=SUPABASE_URL=https://PROJECT_REF.supabase.co --dart-define=SUPABASE_PUBLISHABLE_KEY=sb_publishable_...
  ```

  Ambil kedua nilai dari Project Settings → API Keys. Publishable key memang untuk client app; jangan memakai database password atau `service_role` key di Flutter. Tanpa konfigurasi, mode akun lokal demo tetap berjalan. Data cloud tidak otomatis disinkronkan; backup dan pemulihan kendaraan dilakukan manual dari menu akun/halaman setup.
- Supabase Auth opsional untuk pengembangan. Berikan Project URL dan publishable key saat menjalankan aplikasi:

  ```powershell
  flutter run --dart-define=SUPABASE_URL=https://PROJECT_REF.supabase.co --dart-define=SUPABASE_PUBLISHABLE_KEY=sb_publishable_...
  ```

  Nilainya ada di Project Settings → API Keys pada dashboard Supabase. Publishable key memang untuk client app; jangan gunakan database password atau `service_role` key di Flutter. Tanpa konfigurasi tersebut, alur akun lokal demo tetap digunakan. Data cloud tidak otomatis disinkronkan; backup dan pemulihan kendaraan dilakukan manual dari menu akun/halaman setup.
- **Menjalankan Windows dengan Supabase dari VS Code:** atur environment variable pengguna Windows dari PowerShell (ganti contoh dengan nilai proyekmu):

  ```powershell
  [Environment]::SetEnvironmentVariable('SUPABASE_URL', 'https://PROJECT_REF.supabase.co', 'User')
  [Environment]::SetEnvironmentVariable('SUPABASE_PUBLISHABLE_KEY', 'sb_publishable_...', 'User')
  ```

  Setelah itu tutup semua jendela VS Code dan buka ulang agar environment baru terbaca. Di panel Run and Debug (Ctrl+Shift+D), pilih **Rawatin Windows — Supabase**, lalu tekan F5 (atau Fn+F5). Konfigurasi tersebut membaca kedua nilai dari environment Windows dan tidak menyimpan key di repository. Ambil URL serta publishable key dari Supabase → Project Settings → API Keys; jangan gunakan `service_role` key. Konfigurasi **Rawatin Windows** yang lama tetap menjalankan mode demo.
- **Pemulihan kata sandi Supabase:** template bawaan mengirim tautan. Untuk tautan `localhost` yang gagal dibuka, salin tautan asli langsung dari email (klik kanan tautan → **Copy Link**, jangan salin URL error browser) lalu tempel pada dialog Rawatin bersama kata sandi baru. Tautan hanya bisa dipakai sekali dan cepat kedaluwarsa.
- PRD dan status implementasi proyek berada di `../PRD.md` dan `../PROJECT_STATUS.md`. Untuk melanjutkan setelah sesi terputus, baca juga `../AGENTS.md` dan cek `git status` sebelum mengubah berkas.
