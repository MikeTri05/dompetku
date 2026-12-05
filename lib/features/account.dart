import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/theme.dart';
import '../data/cloud_store.dart';
import '../data/sync_controller.dart';
import '../providers.dart';

/// True bila Firebase berhasil diinisialisasi (Android & web). Di platform
/// lain aplikasi berjalan tanpa akun. Di-override di main().
final firebaseReadyProvider = Provider<bool>((ref) => false);

final authUserProvider = StreamProvider<User?>((ref) {
  if (!ref.watch(firebaseReadyProvider)) return Stream.value(null);
  return FirebaseAuth.instance.userChanges();
});

final authUidProvider = Provider<String?>(
    (ref) => ref.watch(authUserProvider.select((u) => u.valueOrNull?.uid)));

/// Nama pengguna yang masuk; null bila belum ada akun.
final accountNameProvider = Provider<String?>((ref) {
  final u = ref.watch(authUserProvider).valueOrNull;
  if (u == null) return null;
  final name = u.displayName?.trim();
  return (name == null || name.isEmpty) ? u.email?.split('@').first : name;
});

/// Pengendali sinkronisasi untuk akun yang sedang masuk (null bila tidak ada).
final syncControllerProvider = Provider<SyncController?>((ref) {
  final uid = ref.watch(authUidProvider);
  if (uid == null) return null;
  final c = SyncController(
    uid: uid,
    db: ref.watch(databaseProvider),
    backend: CloudStore(FirebaseFirestore.instance, uid),
    prefs: ref.watch(sharedPrefsProvider),
    name: ref.read(authUserProvider).valueOrNull?.displayName,
  )..start();
  ref.onDispose(c.dispose);
  return c;
});

final syncStatusProvider = StreamProvider<SyncStatus?>((ref) async* {
  final c = ref.watch(syncControllerProvider);
  if (c == null) {
    yield null;
    return;
  }
  yield c.status;
  yield* c.stream;
});

/// Keluar akun: sinkron terakhir, konfirmasi, lalu hapus data dari perangkat
/// ini (data tetap aman di akun).
Future<void> signOut(BuildContext context, WidgetRef ref) async {
  final messenger = ScaffoldMessenger.of(context);
  final controller = ref.read(syncControllerProvider);
  var unsynced = false;
  if (controller != null) {
    messenger.showSnackBar(
        const SnackBar(content: Text('Menyinkronkan data terakhir…')));
    await controller.sync();
    try {
      unsynced = controller.status.phase != SyncPhase.idle ||
          await controller.hasUnsyncedChanges();
    } catch (_) {
      unsynced = true;
    }
    messenger.clearSnackBars();
  }
  if (!context.mounted) return;

  final ok = await showDialog<bool>(
    context: context,
    builder: (dialog) => AlertDialog(
      title: const Text('Keluar dari akun?'),
      content: Text(unsynced
          ? 'Sebagian perubahan BELUM tersinkron ke akunmu (mungkin karena '
              'offline) dan akan hilang dari perangkat ini.\n\n'
              'Sebaiknya sambungkan internet dulu, atau buat backup ke file.'
          : 'Datamu sudah tersimpan di akun. Data di perangkat ini akan '
              'dihapus dan muncul lagi saat kamu masuk kembali.'),
      actions: [
        TextButton(
            onPressed: () => Navigator.of(dialog).pop(false),
            child: const Text('Batal')),
        FilledButton(
          style: FilledButton.styleFrom(
              backgroundColor: AppColors.expense,
              minimumSize: const Size(0, 44)),
          onPressed: () => Navigator.of(dialog).pop(true),
          child: const Text('Keluar'),
        ),
      ],
    ),
  );
  if (ok != true) return;

  try {
    // Keluar dulu agar pengendali sinkron berhenti sebelum data dihapus.
    await FirebaseAuth.instance.signOut();
    await ref.read(databaseProvider).resetAllData();
    await SyncController.clearLocalState(ref.read(sharedPrefsProvider));
    await ref.read(settingsProvider.notifier).setGuest(false);
    ref.read(navIndexProvider.notifier).state = 0;
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text('Gagal keluar: $e')));
  }
}

/// Dialog saat data perangkat & akun sama-sama berubah.
Future<void> showSyncConflictDialog(
    BuildContext context, SyncController controller) async {
  final keepCloud = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (dialog) => AlertDialog(
      title: const Text('Data berbeda'),
      content: const Text(
          'Data di perangkat ini dan di akunmu sama-sama berubah, jadi tidak '
          'bisa digabung otomatis.\n\nPilih data yang ingin dipakai. Data '
          'yang tidak dipilih akan diganti.'),
      actionsOverflowDirection: VerticalDirection.down,
      actionsOverflowButtonSpacing: 4,
      actions: [
        TextButton(
            onPressed: () => Navigator.of(dialog).pop(false),
            child: const Text('Pakai data perangkat ini')),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
          onPressed: () => Navigator.of(dialog).pop(true),
          child: const Text('Pakai data akun'),
        ),
      ],
    ),
  );
  if (keepCloud == null) return;
  await controller.resolveConflict(keepCloud: keepCloud);
}
