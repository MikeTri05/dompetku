import 'dart:convert';

import '../data/backup.dart';

const kChunkChars = 700 * 1024;

String canonicalJson(BackupData data) => jsonEncode(BackupData(
      exportedAt: null,
      categories: [...data.categories]..sort((a, b) => a.id.compareTo(b.id)),
      transactions: [...data.transactions]
        ..sort((a, b) => a.id.compareTo(b.id)),
      budgets: [...data.budgets]
        ..sort((a, b) => a.categoryId.compareTo(b.categoryId)),
      recurring: [...data.recurring]..sort((a, b) => a.id.compareTo(b.id)),
    ).toJson());

String contentHash(String text) {
  int mul(int x) => (((x << 24) & 0xFFFFFFFF) + x * 0x193) & 0xFFFFFFFF;
  var a = 0x811c9dc5, b = 0x050c5d1f;
  for (final byte in utf8.encode(text)) {
    a = mul(a ^ byte);
    b = mul(b ^ byte);
    b = (b ^ (b >> 13)) & 0xFFFFFFFF;
  }
  String hex(int v) => v.toRadixString(16).padLeft(8, '0');
  return '${hex(a)}${hex(b)}';
}

List<String> splitChunks(String text, [int size = kChunkChars]) {
  if (text.isEmpty) return [''];
  return [
    for (var i = 0; i < text.length; i += size)
      text.substring(i, i + size > text.length ? text.length : i + size),
  ];
}

class CloudMeta {
  const CloudMeta(
      {required this.rev, required this.hash, required this.chunks});
  final String rev;
  final String hash;
  final int chunks;
}

class LocalSyncState {
  const LocalSyncState({this.uid, this.rev, this.hash});
  final String? uid;
  final String? rev;
  final String? hash;
}

enum SyncAction {
  none,

  upload,

  download,

  conflict,
}

SyncAction decideSync({
  required String uid,
  required CloudMeta? cloud,
  required LocalSyncState state,
  required String localHash,
  required bool localHasData,
}) {
  if (cloud == null) return SyncAction.upload;
  if (cloud.hash == localHash) return SyncAction.none;

  final sameAccount = state.uid == uid;
  final knownRev = sameAccount ? state.rev : null;
  final knownHash = sameAccount ? state.hash : null;

  if (knownRev != null && cloud.rev == knownRev) {
    return localHash == knownHash ? SyncAction.none : SyncAction.upload;
  }

  final localChanged =
      knownHash == null ? localHasData : localHash != knownHash;
  return localChanged ? SyncAction.conflict : SyncAction.download;
}

abstract class SyncBackend {
  Future<CloudMeta?> fetchMeta();
  Stream<CloudMeta?> watchMeta();

  Future<String> download(CloudMeta meta);

  Future<String> upload(String json,
      {required String? expectedRev, bool force = false, String? name});
}

class CloudChangedException implements Exception {
  const CloudChangedException();
}

class CloudInconsistentException implements Exception {
  const CloudInconsistentException();
}

String authErrorMessage(String code) => switch (code) {
      'invalid-email' => 'Format email tidak valid.',
      'user-disabled' => 'Akun ini dinonaktifkan.',
      'user-not-found' ||
      'wrong-password' ||
      'invalid-credential' ||
      'INVALID_LOGIN_CREDENTIALS' =>
        'Email atau kata sandi salah.',
      'email-already-in-use' => 'Email ini sudah terdaftar. Silakan masuk.',
      'weak-password' => 'Kata sandi terlalu lemah (minimal 6 karakter).',
      'too-many-requests' =>
        'Terlalu banyak percobaan. Coba lagi beberapa saat lagi.',
      'network-request-failed' =>
        'Tidak ada koneksi internet. Periksa jaringanmu.',
      'operation-not-allowed' =>
        'Login email belum diaktifkan di server. Hubungi pengembang.',
      _ => 'Terjadi kesalahan ($code). Coba lagi.',
    };
