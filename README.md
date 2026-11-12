# stok_anandam

A new Flutter project.

## Build Windows (PC lama)

Versi Flutter untuk build Windows **dipin ke `3.41.9`** - versi yang dipakai build
`1.1.17+18` yang terbukti jalan di PC lama, sekaligus versi stable terakhir sebelum
Flutter 3.47 menjadikan **Impeller** renderer default di Windows.
Impeller gagal membuat surface pada PC/GPU lama (mis. Intel generasi awal,
driver OpenGL usang) sehingga aplikasi tampil **blank/putih saat start**.

- CI: `.github/workflows/deploy-apk.yml` memakai `FLUTTER_VERSION_WINDOWS: '3.41.9'`.
  Jangan dinaikkan tanpa mengetes hasil build di PC lama.
- Lokal: pakai FVM agar versinya sama - `.fvmrc` sudah berisi `3.41.9`.

  ```bash
  fvm install
  fvm flutter pub get
  fvm flutter build windows --release
  ```

- Sebagai pengaman tambahan, `windows/runner/main.cpp` mematikan Impeller
  (`project.set_impeller_switch(...)`) bila SDK yang dipakai mendukung API
  tersebut. Deteksinya ada di `windows/runner/CMakeLists.txt`, jadi project
  tetap bisa dikompilasi dengan SDK lama maupun baru.

### Diagnosa layar blank

Build Windows sekarang menulis log startup agar penyebab blank bisa diketahui
dari PC pengguna (release build tidak punya console):

- `%LOCALAPPDATA%\Movva\startup_native.log` - tahap native: COM, pembuatan
  window, registrasi plugin, frame pertama.
- `%LOCALAPPDATA%\Movva\startup.log` - tahap Dart: inisialisasi, splash,
  navigasi.

Kalau `startup_native.log` tidak ada sama sekali, aplikasi gagal jalan sebelum
kode kita (biasanya DLL/VC++ runtime). Kalau log berhenti sebelum
`FIRST FRAME rendered`, masalahnya di renderer/GPU. Kalau frame pertama muncul
tapi log Dart berhenti, masalahnya di inisialisasi Dart.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Lab: Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Cookbook: Useful Flutter samples](https://docs.flutter.dev/cookbook)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.
