# DompetKu

Aplikasi pencatatan keuangan bulanan, offline-first. Dibangun dengan Flutter, Riverpod, Drift (SQLite), dan fl_chart.

## Cara menjalankan

```bash
# 1. Buat project Flutter kosong, lalu timpa dengan isi folder ini
flutter create dompetku --org com.miketri --platforms android,ios
cp -r dompetku_app/* dompetku/
cd dompetku
rm test/widget_test.dart          # test bawaan merujuk MyApp, tidak dipakai

# 2. Ambil dependency dan generate kode Drift (database.g.dart)
flutter pub get
dart run build_runner build --delete-conflicting-outputs

# 3. Jalankan
flutter test
flutter run
```

Setiap kali mengubah tabel di `lib/data/database.dart`, jalankan ulang `build_runner`.
Kalau versi package di `pubspec.yaml` bentrok, jalankan `flutter pub upgrade --major-versions`.

## Struktur

```
lib/
├── main.dart                  # MaterialApp, locale Indonesia, ProviderScope
├── providers.dart             # Riverpod: bulan aktif, transaksi, ringkasan, 6 bulan terakhir
├── core/
│   ├── theme.dart             # Palet "Sage Calm" + ThemeData
│   └── format.dart            # Rupiah, label tanggal, inisial
├── data/
│   └── database.dart          # Tabel Categories & Transactions, seed, query SUM ... GROUP BY
├── widgets/
│   └── common.dart            # AppCard, CategoryBadge, TransactionTile, MonthSwitcher, TypeToggle
└── features/
    ├── home_shell.dart        # Navigasi bawah + tombol tambah
    ├── dashboard_screen.dart  # Saldo, donut kategori, transaksi terakhir
    ├── add_transaction_screen.dart  # Tambah/edit dengan keypad nominal
    ├── history_screen.dart    # Riwayat per tanggal, filter, geser untuk hapus + urungkan
    ├── stats_screen.dart      # Grafik batang 6 bulan, insight, pengeluaran per kategori
    ├── profile_screen.dart    # Menu kategori, ekspor (segera)
    └── categories_screen.dart # Kelola kategori + bottom sheet editor
```

## Catatan

- Nominal disimpan sebagai `int` (rupiah), bukan `double`.
- Font Plus Jakarta Sans diambil oleh `google_fonts` saat pertama dibuka, lalu disimpan di cache. Agar 100% offline, unduh file font-nya ke `assets/fonts/`, daftarkan di `pubspec.yaml`, dan set `GoogleFonts.config.allowRuntimeFetching = false`.
- Belum ada: budget, transaksi berulang, ekspor CSV/PDF, mode gelap. Menunya sudah ada dan menampilkan "segera hadir".
