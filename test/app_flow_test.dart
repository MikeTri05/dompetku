import 'package:dompetku/core/theme.dart';
import 'package:dompetku/data/database.dart';
import 'package:dompetku/main.dart';
import 'package:dompetku/providers.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await initializeDateFormatting('id_ID');
  });

  testWidgets(
      timeout: const Timeout(Duration(seconds: 60)),
      'intro → beranda → profil → mode gelap & tanggal mulai', (tester) async {
    tester.view.physicalSize = const Size(390, 844) * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final db = AppDatabase(NativeDatabase.memory());
    final container = ProviderContainer(overrides: [
      sharedPrefsProvider.overrideWithValue(prefs),
      databaseProvider.overrideWithValue(db),
    ]);

    await tester.pumpWidget(UncontrolledProviderScope(
        container: container, child: const DompetKuApp()));
    await tester.pumpAndSettle();

    // Intro: lanjut sampai slide terakhir lalu "Mulai".
    expect(find.text('Selamat datang di DompetKu'), findsOneWidget);
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.text('Lanjut'));
      await tester.pumpAndSettle();
    }
    expect(find.text('Aman di akunmu'), findsOneWidget);
    await tester.tap(find.text('Mulai'));
    await tester.pumpAndSettle();
    expect(prefs.getBool('introSeen'), isTrue);

    // Profil.
    await tester.tap(find.text('Profil'));
    await tester.pumpAndSettle();
    expect(find.text('Pengguna DompetKu'), findsOneWidget);
    expect(find.textContaining('Mencatat sejak'), findsOneWidget);
    expect(find.text('9'), findsOneWidget); // 9 kategori bawaan
    // Lingkungan tes dianggap Android: pengingat tersedia, default 20.00.
    expect(find.textContaining('Setiap hari pukul 20.00'), findsOneWidget);

    // Mode gelap: seluruh aplikasi dibangun ulang, tetap di tab Profil.
    // Gulir sampai bawah agar baris tidak tertutup navigasi bawah.
    await tester.drag(find.byType(ListView), const Offset(0, -2000));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mode gelap'));
    await tester.pumpAndSettle();
    expect(AppColors.isDark, isTrue);
    expect(prefs.getBool('darkMode'), isTrue);
    expect(find.text('Mode gelap'), findsOneWidget);

    // Tanggal mulai bulan.
    await tester.drag(find.byType(ListView), const Offset(0, -2000));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mulai bulan pada tanggal'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('25'));
    await tester.pumpAndSettle();
    expect(container.read(monthStartDayProvider), 25);

    // Beranda menampilkan rentang periode di pemilih bulan.
    await tester.tap(find.text('Beranda'));
    await tester.pumpAndSettle();
    expect(find.textContaining(' – '), findsWidgets);

    // Lepas semua stream drift sebelum tes selesai; database di memori
    // dibuang bersama proses tes.
    await tester.pumpWidget(const SizedBox());
    container.dispose();
    await tester.pump(const Duration(seconds: 1));
    AppColors.palette = AppPalette.light;
  });
}
