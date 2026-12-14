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

## Build APK Android untuk dipakai tanpa USB

`flutter run` adalah alur debug yang membutuhkan komputer dan koneksi ke HP. Untuk penggunaan mandiri, buat APK release, pasang APK satu kali, lalu Rawatin bisa dibuka dari ikon aplikasi tanpa USB atau laptop. HP tetap memerlukan internet untuk layanan cloud seperti Supabase dan backend AI.

Dari PowerShell, pindah ke folder `rawat_motor` lalu jalankan perintah berikut. Ganti placeholder Supabase dengan Project URL dan Publishable key milikmu. Publishable key boleh ada di aplikasi klien; jangan pernah memakai `service_role` atau secret key.

```powershell
flutter build apk --release `
  --dart-define=SUPABASE_URL=https://PROJECT_REF.supabase.co `
  --dart-define=SUPABASE_PUBLISHABLE_KEY=sb_publishable_...
```

APK universal akan dibuat di:

```text
build\app\outputs\flutter-apk\app-release.apk
```

Pindahkan APK ke HP (misalnya lewat kabel USB, penyimpanan cloud, atau transfer file), buka file itu di HP, dan izinkan pemasangan dari sumber tersebut jika Android memintanya. Setelah terpasang, USB tidak diperlukan untuk membuka Rawatin. Untuk memasang pembaruan manual, gunakan signing key yang sama dengan build sebelumnya; jangan uninstall aplikasi lebih dulu bila ingin mempertahankan data lokal.

Konfigurasi release Android saat ini menandatangani APK dengan debug key agar sideload/pengujian mudah. Itu bukan konfigurasi untuk publikasi ke Play Store atau distribusi produksi; siapkan signing key privat dan simpan aman sebelum distribusi publik. Jangan commit signing key atau password-nya.

### Mengaktifkan PitMate AI pada APK

Tanpa backend AI, PitMate tidak memberikan jawaban tiruan; UI menyatakan layanan belum dikonfigurasi. Untuk mengaktifkannya, deploy Worker sesuai `backend/ai-worker/README.md`, simpan `GEMINI_API_KEY` sebagai secret di Cloudflare, lalu tambahkan URL Worker ke build:

```powershell
flutter build apk --release `
  --dart-define=SUPABASE_URL=https://PROJECT_REF.supabase.co `
  --dart-define=SUPABASE_PUBLISHABLE_KEY=sb_publishable_... `
  --dart-define=AI_BACKEND_URL=https://URL-WORKER-MU
```

Jangan masukkan Gemini API key ke `--dart-define`, kode Flutter, APK, atau repository. Hanya URL Worker yang menjadi konfigurasi klien; secret tetap berada di Cloudflare.

## Catatan implementasi

- Profil kendaraan, odometer, pengingat, dan riwayat tetap tersimpan lokal menggunakan `shared_preferences`. Setelah login Supabase, aplikasi menggabungkan kendaraan yang hanya ada di salah satu sisi: data lokal yang belum ada di cloud diunggah dan data cloud yang belum ada lokal diunduh. ID yang ada di kedua sisi tetapi isinya berbeda dilaporkan sebagai konflik dan tidak ditimpa. Untuk foto motor/nota, gunakan **Unggah foto & nota ke cloud** di menu akun; aplikasi meminta persetujuan untuk daftar file spesifik setiap sesi. File di bucket privat, dan unduhan tidak menimpa file lokal yang sudah ada. Sinkron data berlangsung saat login, bukan real-time setelah setiap edit. Perjalanan dan kredensial lokal masih dikecualikan.
- Supabase Auth email/password dan OAuth Google/Apple tersedia pada UI bila aplikasi dijalankan dengan Project URL dan publishable key. Provider Google/Apple tetap harus diaktifkan dan kredensial OAuth disiapkan di Supabase dashboard. OAuth callback aplikasi adalah `io.rawatin.app://login-callback`; tambahkan URL ini pada **Authentication → URL Configuration → Redirect URLs**. Login provider tersedia pada halaman akun saat masuk, sedangkan status dan penautan ke akun aktif tersedia di **Profil & akun** dari menu avatar agar data tetap berada pada user Supabase yang sama:

  ```powershell
  flutter run --dart-define=SUPABASE_URL=https://PROJECT_REF.supabase.co --dart-define=SUPABASE_PUBLISHABLE_KEY=sb_publishable_...
  ```

  Ambil kedua nilai dari Project Settings → API Keys. Ikuti panduan Supabase untuk membuat OAuth client Google dan Apple, lalu masukkan client credentials hanya ke dashboard Supabase (jangan commit secret). Publishable key memang untuk client app; jangan memakai database password atau `service_role` key di Flutter. Tanpa konfigurasi, mode akun lokal demo tetap berjalan. Jalankan `rawat_motor/backend/supabase/001_initial_schema.sql` agar bucket privat dan policy Storage siap.
- Supabase Auth opsional untuk pengembangan. Berikan Project URL dan publishable key saat menjalankan aplikasi:

  ```powershell
  flutter run --dart-define=SUPABASE_URL=https://PROJECT_REF.supabase.co --dart-define=SUPABASE_PUBLISHABLE_KEY=sb_publishable_...
  ```

  Nilainya ada di Project Settings → API Keys pada dashboard Supabase. Publishable key memang untuk client app; jangan gunakan database password atau `service_role` key di Flutter. Tanpa konfigurasi tersebut, alur akun lokal demo tetap digunakan. Jalankan `rawat_motor/backend/supabase/001_initial_schema.sql` agar bucket privat dan policy Storage siap.
- **Menjalankan Windows dengan Supabase dari VS Code:** atur environment variable pengguna Windows dari PowerShell (ganti contoh dengan nilai proyekmu):

  ```powershell
  [Environment]::SetEnvironmentVariable('SUPABASE_URL', 'https://PROJECT_REF.supabase.co', 'User')
  [Environment]::SetEnvironmentVariable('SUPABASE_PUBLISHABLE_KEY', 'sb_publishable_...', 'User')
  ```

  Setelah itu tutup semua jendela VS Code dan buka ulang agar environment baru terbaca. Di panel Run and Debug (Ctrl+Shift+D), pilih **Rawatin Windows — Supabase**, lalu tekan F5 (atau Fn+F5). Konfigurasi tersebut membaca kedua nilai dari environment Windows dan tidak menyimpan key di repository. Ambil URL serta publishable key dari Supabase → Project Settings → API Keys; jangan gunakan `service_role` key. Konfigurasi **Rawatin Windows** yang lama tetap menjalankan mode demo.
- **Pemulihan kata sandi Supabase:** template bawaan mengirim tautan. Untuk tautan `localhost` yang gagal dibuka, salin tautan asli langsung dari email (klik kanan tautan → **Copy Link**, jangan salin URL error browser) lalu tempel pada dialog Rawatin bersama kata sandi baru. Tautan hanya bisa dipakai sekali dan cepat kedaluwarsa.
- PRD dan status implementasi proyek berada di `../PRD.md` dan `../PROJECT_STATUS.md`. Untuk melanjutkan setelah sesi terputus, baca juga `../AGENTS.md` dan cek `git status` sebelum mengubah berkas.
