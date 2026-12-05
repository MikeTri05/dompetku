import 'dart:convert';

import '../data/backup.dart';

/// Logika sinkronisasi cloud yang tidak bergantung pada Firebase (bisa dites).
///
/// Model: seluruh data pengguna disimpan di cloud sebagai satu snapshot
/// ([BackupData] berformat JSON) yang dipecah ke beberapa dokumen. Setiap
/// unggahan diberi `rev` acak. Perangkat mengingat `rev` & hash isi terakhir
/// yang sama dengan cloud, sehingga bisa tahu siapa yang berubah.

/// Batas aman isi satu dokumen Firestore (batas aslinya 1 MiB).
const kChunkChars = 700 * 1024;

/// JSON kanonis isi data (tanpa waktu ekspor, urut id) — dasar hash & unggahan.
String canonicalJson(BackupData data) => jsonEncode(BackupData(
      exportedAt: null,
      categories: [...data.categories]..sort((a, b) => a.id.compareTo(b.id)),
      transactions: [...data.transactions]
        ..sort((a, b) => a.id.compareTo(b.id)),
      budgets: [...data.budgets]
        ..sort((a, b) => a.categoryId.compareTo(b.categoryId)),
      recurring: [...data.recurring]..sort((a, b) => a.id.compareTo(b.id)),
    ).toJson());

/// Hash isi yang stabil di semua platform (2 × FNV-1a 32-bit, termasuk web).
String contentHash(String text) {
  // x * 0x01000193 (prima FNV) = (x << 24) + x * 0x193, dipecah agar tidak
  // melewati 2^53 (batas presisi angka di web).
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

/// Info versi data di cloud.
class CloudMeta {
  const CloudMeta(
      {required this.rev, required this.hash, required this.chunks});
  final String rev;
  final String hash;
  final int chunks;
}

/// Yang diingat perangkat tentang sinkronisasi terakhir dengan akun [uid].
class LocalSyncState {
  const LocalSyncState({this.uid, this.rev, this.hash});
  final String? uid;
  final String? rev;
  final String? hash;
}

enum SyncAction {
  /// Sudah sama; cukup catat rev/hash cloud.
  none,

  /// Kirim data perangkat ke cloud.
  upload,

  /// Ganti data perangkat dengan data cloud.
  download,

  /// Keduanya berubah: tanyakan pengguna.
  conflict,
}

/// Tentukan langkah sinkronisasi.
///
/// [localHash] = hash isi data perangkat saat ini; [localHasData] = perangkat
/// berisi catatan pengguna (bukan hanya kategori bawaan).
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

  // Cloud belum berubah sejak sinkron terakhir: unggah hanya bila perangkat
  // berubah. (Hash dibandingkan dengan hash perangkat ini sendiri, bukan hash
  // cloud: isi yang sama bisa ter-serialisasi sedikit berbeda di perangkat
  // lain, mis. zona waktu, dan itu tidak boleh memicu unggah-ulang tanpa akhir.)
  if (knownRev != null && cloud.rev == knownRev) {
    return localHash == knownHash ? SyncAction.none : SyncAction.upload;
  }

  // Cloud berubah (atau akun ini baru di perangkat ini).
  final localChanged =
      knownHash == null ? localHasData : localHash != knownHash;
  return localChanged ? SyncAction.conflict : SyncAction.download;
}

/// Sisi cloud sinkronisasi (Firestore di aplikasi, palsu di tes).
abstract class SyncBackend {
  Future<CloudMeta?> fetchMeta();
  Stream<CloudMeta?> watchMeta();

  /// JSON lengkap versi [meta], sudah diverifikasi hash-nya.
  Future<String> download(CloudMeta meta);

  /// Unggah versi baru; lempar [CloudChangedException] bila rev cloud bukan
  /// [expectedRev] (kecuali [force]). Mengembalikan rev baru.
  Future<String> upload(String json,
      {required String? expectedRev, bool force = false, String? name});
}

/// Cloud berubah di antara membaca dan menulis.
class CloudChangedException implements Exception {
  const CloudChangedException();
}

/// Data cloud tidak utuh (mis. sedang ditimpa perangkat lain saat diunduh).
class CloudInconsistentException implements Exception {
  const CloudInconsistentException();
}

/// Pesan galat Firebase Auth dalam bahasa Indonesia.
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
