import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/sync_logic.dart';
import 'backup.dart';
import 'database.dart';

enum SyncPhase { idle, syncing, offline, conflict }

class SyncStatus {
  const SyncStatus({
    this.phase = SyncPhase.idle,
    this.lastSyncedAt,
    this.error,
  });

  final SyncPhase phase;
  final DateTime? lastSyncedAt;

  /// Pesan singkat bila sinkron terakhir gagal.
  final String? error;

  SyncStatus copyWith(
          {SyncPhase? phase, DateTime? lastSyncedAt, String? error}) =>
      SyncStatus(
        phase: phase ?? this.phase,
        lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
        error: error,
      );
}

const _kUid = 'sync.uid';
const _kRev = 'sync.rev';
const _kHash = 'sync.hash';
const _kAt = 'sync.at';

/// Menjaga data perangkat & cloud tetap sama untuk akun [uid].
///
/// Sinkron berjalan saat dimulai, beberapa detik setelah data berubah, saat
/// perangkat lain mengunggah, dan saat diminta. Hanya satu sinkron berjalan
/// pada satu waktu; permintaan selama berjalan digabung menjadi satu putaran
/// berikutnya.
class SyncController extends StateNotifier<SyncStatus> {
  SyncController({
    required this.uid,
    required AppDatabase db,
    required SyncBackend backend,
    required SharedPreferences prefs,
    this.name,
    this.debounce = const Duration(seconds: 3),
  })  : _db = db,
        _backend = backend,
        _prefs = prefs,
        super(SyncStatus(
            lastSyncedAt: prefs.getString(_kUid) == uid
                ? DateTime.tryParse(prefs.getString(_kAt) ?? '')
                : null));

  final String uid;
  final String? name;
  final Duration debounce;
  final AppDatabase _db;
  final SyncBackend _backend;
  final SharedPreferences _prefs;

  StreamSubscription<void>? _dbSub;
  StreamSubscription<CloudMeta?>? _metaSub;
  Timer? _timer;
  Future<void>? _running;
  bool _again = false;
  final _firstSync = Completer<void>();

  /// Status saat ini (untuk dibaca dari luar).
  SyncStatus get status => state;

  /// Selesai setelah sinkron pertama (berhasil atau tidak).
  Future<void> get firstSync => _firstSync.future;

  void start() {
    _dbSub = _db.tableUpdates().listen((_) => _schedule());
    _metaSub = _backend.watchMeta().listen((meta) {
      if (meta != null && meta.rev != _prefs.getString(_kRev)) _schedule();
    }, onError: (_) {});
    sync();
  }

  void _schedule() {
    _timer?.cancel();
    _timer = Timer(debounce, sync);
  }

  /// Sinkronkan sekarang. Aman dipanggil berkali-kali.
  Future<void> sync() {
    _timer?.cancel();
    if (!mounted || state.phase == SyncPhase.conflict) return Future.value();
    if (_running != null) {
      _again = true;
      return _running!;
    }
    return _running = _loop().whenComplete(() => _running = null);
  }

  Future<void> _loop() async {
    // Dibatasi agar cloud yang rusak/terus berubah tidak memicu loop tanpa akhir.
    var rounds = 0;
    do {
      _again = false;
      await _syncOnce();
    } while (
        _again && ++rounds < 5 && mounted && state.phase != SyncPhase.conflict);
    if (!_firstSync.isCompleted) _firstSync.complete();
  }

  LocalSyncState get _local => LocalSyncState(
        uid: _prefs.getString(_kUid),
        rev: _prefs.getString(_kRev),
        hash: _prefs.getString(_kHash),
      );

  Future<String> _localJson() async =>
      canonicalJson(await _db.createBackup(now: DateTime.now()));

  Future<void> _remember(String rev, String localHash) async {
    final now = DateTime.now();
    await _prefs.setString(_kUid, uid);
    await _prefs.setString(_kRev, rev);
    await _prefs.setString(_kHash, localHash);
    await _prefs.setString(_kAt, now.toIso8601String());
    if (mounted) {
      state = SyncStatus(phase: SyncPhase.idle, lastSyncedAt: now);
    }
  }

  Future<void> _syncOnce() async {
    if (!mounted) return;
    state = state.copyWith(phase: SyncPhase.syncing);
    try {
      final json = await _localJson();
      final hash = contentHash(json);
      final cloud = await _backend.fetchMeta();
      final action = decideSync(
        uid: uid,
        cloud: cloud,
        state: _local,
        localHash: hash,
        localHasData: await _db.hasUserData(),
      );
      switch (action) {
        case SyncAction.none:
          await _remember(cloud!.rev, hash);
        case SyncAction.upload:
          final rev =
              await _backend.upload(json, expectedRev: cloud?.rev, name: name);
          await _remember(rev, hash);
        case SyncAction.download:
          await _download(cloud!);
        case SyncAction.conflict:
          if (mounted) {
            state = state.copyWith(phase: SyncPhase.conflict);
          }
      }
    } on CloudChangedException {
      // Perangkat lain baru mengunggah: ulangi dengan data cloud terbaru.
      _again = true;
    } on CloudInconsistentException {
      _again = true;
      if (mounted) {
        state = state.copyWith(
            phase: SyncPhase.offline, error: 'Data cloud sedang berubah');
      }
    } catch (e) {
      if (mounted) {
        state = state.copyWith(phase: SyncPhase.offline, error: '$e');
      }
    }
  }

  Future<void> _download(CloudMeta cloud) async {
    final json = await _backend.download(cloud);
    final data = BackupData.decode(utf8.encode(json));
    await _db.restoreBackup(data);
    // Hash dihitung dari isi perangkat SETELAH dipulihkan (lihat decideSync).
    await _remember(cloud.rev, contentHash(await _localJson()));
  }

  /// Jawaban pengguna atas konflik: pakai data cloud, atau timpa cloud dengan
  /// data perangkat ini.
  Future<void> resolveConflict({required bool keepCloud}) async {
    if (state.phase != SyncPhase.conflict) return;
    state = state.copyWith(phase: SyncPhase.syncing);
    try {
      if (keepCloud) {
        final cloud = await _backend.fetchMeta();
        if (cloud != null) await _download(cloud);
      } else {
        final json = await _localJson();
        final rev = await _backend.upload(json,
            expectedRev: null, force: true, name: name);
        await _remember(rev, contentHash(json));
      }
    } catch (e) {
      // Tetap konflik; pengguna bisa mencoba lagi.
      if (mounted) {
        state = state.copyWith(phase: SyncPhase.conflict, error: '$e');
      }
    }
  }

  /// True bila ada perubahan perangkat yang belum masuk cloud.
  Future<bool> hasUnsyncedChanges() async {
    final l = _local;
    if (l.uid != uid || l.hash == null) return await _db.hasUserData();
    return contentHash(await _localJson()) != l.hash;
  }

  /// Lupakan status sinkron (saat keluar akun).
  static Future<void> clearLocalState(SharedPreferences prefs) async {
    for (final k in [_kUid, _kRev, _kHash, _kAt]) {
      await prefs.remove(k);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _dbSub?.cancel();
    _metaSub?.cancel();
    if (!_firstSync.isCompleted) _firstSync.complete();
    super.dispose();
  }
}
