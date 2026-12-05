import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/reminder.dart';
import 'core/settings.dart';
import 'core/theme.dart';
import 'features/account.dart';
import 'features/auth_screen.dart';
import 'features/home_shell.dart';
import 'features/intro_screen.dart';
import 'firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Aplikasi offline-first: pakai font yang dibundel di assets/google_fonts/, jangan unduh.
  GoogleFonts.config.allowRuntimeFetching = false;
  LicenseRegistry.addLicense(() async* {
    final license = await rootBundle.loadString('assets/google_fonts/OFL.txt');
    yield LicenseEntryWithLineBreaks(['google_fonts'], license);
  });
  await initializeDateFormatting('id_ID');
  final prefs = await SharedPreferences.getInstance();
  final container = ProviderContainer(overrides: [
    sharedPrefsProvider.overrideWithValue(prefs),
    firebaseReadyProvider.overrideWithValue(await _initFirebase()),
  ]);
  // Jadwalkan ulang pengingat (mis. setelah zona waktu berubah); tidak ditunggu.
  final settings = container.read(settingsProvider);
  if (settings.reminderOn) {
    ReminderService.schedule(settings.reminderMinutes).ignore();
  }
  runApp(UncontrolledProviderScope(
      container: container, child: const DompetKuApp()));
}

/// Akun & sinkronisasi hanya untuk Android dan web (platform yang
/// dikonfigurasi di firebase_options.dart). Gagal = aplikasi tetap jalan
/// tanpa akun.
Future<bool> _initFirebase() async {
  if (!kIsWeb && defaultTargetPlatform != TargetPlatform.android) return false;
  try {
    await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform);
    // Data utama ada di database lokal; cache Firestore tidak diperlukan dan
    // membuat pembacaan "server" lebih bisa dipercaya.
    FirebaseFirestore.instance.settings =
        const Settings(persistenceEnabled: false);
    return true;
  } catch (e) {
    debugPrint('Firebase tidak tersedia: $e');
    return false;
  }
}

class DompetKuApp extends ConsumerWidget {
  const DompetKuApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dark = ref.watch(settingsProvider.select((s) => s.darkMode));
    return MaterialApp(
      // AppColors berupa getter: bangun ulang seluruh pohon saat palet berganti.
      key: ValueKey(dark),
      title: 'DompetKu',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(dark ? AppPalette.dark : AppPalette.light),
      locale: const Locale('id', 'ID'),
      supportedLocales: const [Locale('id', 'ID')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: const _AppGate(),
    );
  }
}

/// Intro (sekali) → masuk/daftar (bisa dilewati) → aplikasi.
class _AppGate extends ConsumerWidget {
  const _AppGate();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    if (!settings.introSeen) {
      return IntroScreen(
          onDone: () => ref.read(settingsProvider.notifier).markIntroSeen());
    }
    if (ref.watch(firebaseReadyProvider) && !settings.guest) {
      final user = ref.watch(authUserProvider);
      if (user.isLoading && !user.hasValue) {
        return const Scaffold(body: Center(child: AppLogo(size: 96)));
      }
      if (user.valueOrNull == null) return const AuthScreen();
    }
    return const HomeShell();
  }
}
