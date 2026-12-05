import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../core/sync_logic.dart';

/// Penyimpanan snapshot data satu pengguna di Firestore:
///
///   users/{uid}               — meta: rev, hash, chunks, updatedAt, name
///   users/{uid}/chunks/{i}    — potongan JSON ke-i
class CloudStore implements SyncBackend {
  CloudStore(this._fs, this.uid);

  final FirebaseFirestore _fs;
  final String uid;

  DocumentReference<Map<String, dynamic>> get _meta =>
      _fs.collection('users').doc(uid);
  CollectionReference<Map<String, dynamic>> get _chunks =>
      _meta.collection('chunks');

  static CloudMeta? _parse(Map<String, dynamic>? d) {
    if (d == null) return null;
    final rev = d['rev'], hash = d['hash'], chunks = d['chunks'];
    if (rev is! String || hash is! String || chunks is! int || chunks < 1) {
      return null;
    }
    return CloudMeta(rev: rev, hash: hash, chunks: chunks);
  }

  static const _server = GetOptions(source: Source.server);

  @override
  Future<CloudMeta?> fetchMeta() async =>
      _parse((await _meta.get(_server)).data());

  /// Perubahan meta (mis. perangkat lain mengunggah).
  @override
  Stream<CloudMeta?> watchMeta() =>
      _meta.snapshots().map((s) => _parse(s.data()));

  /// Unduh JSON lengkap untuk [meta]; diverifikasi dengan hash-nya.
  @override
  Future<String> download(CloudMeta meta) async {
    final parts = await Future.wait([
      for (var i = 0; i < meta.chunks; i++) _chunks.doc('$i').get(_server),
    ]);
    final buf = StringBuffer();
    for (final p in parts) {
      final data = p.data()?['data'];
      if (data is! String) throw const CloudInconsistentException();
      buf.write(data);
    }
    final json = buf.toString();
    if (contentHash(json) != meta.hash) {
      throw const CloudInconsistentException();
    }
    return json;
  }

  static String _newRev() {
    final r = Random.secure();
    return [for (var i = 0; i < 4; i++) r.nextInt(0xFFFFFFFF)]
        .map((v) => v.toRadixString(16).padLeft(8, '0'))
        .join();
  }

  /// Unggah [json] sebagai versi baru. Bila [force] false, gagal dengan
  /// [CloudChangedException] jika rev cloud saat ini bukan [expectedRev]
  /// (null = cloud harus masih kosong). Mengembalikan rev baru.
  @override
  Future<String> upload(String json,
      {required String? expectedRev, bool force = false, String? name}) {
    final rev = _newRev();
    final parts = splitChunks(json);
    return _fs.runTransaction((tx) async {
      final current = _parse((await tx.get(_meta)).data());
      if (!force && current?.rev != expectedRev) {
        throw const CloudChangedException();
      }
      for (var i = 0; i < parts.length; i++) {
        tx.set(_chunks.doc('$i'), {'data': parts[i]});
      }
      for (var i = parts.length; i < (current?.chunks ?? 0); i++) {
        tx.delete(_chunks.doc('$i'));
      }
      tx.set(_meta, {
        'rev': rev,
        'hash': contentHash(json),
        'chunks': parts.length,
        'updatedAt': FieldValue.serverTimestamp(),
        if (name != null) 'name': name,
      });
      return rev;
    });
  }
}
