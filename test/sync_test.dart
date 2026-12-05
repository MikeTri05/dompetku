import 'dart:async';

import 'package:dompetku/core/sync_logic.dart';
import 'package:dompetku/data/database.dart';
import 'package:dompetku/data/sync_controller.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Cloud di memori yang meniru CloudStore.
class FakeCloud implements SyncBackend {
  String? json;
  CloudMeta? meta;
  var uploads = 0;
  final _changes = StreamController<CloudMeta?>.broadcast();

  @override
  Future<CloudMeta?> fetchMeta() async => meta;
  @override
  Stream<CloudMeta?> watchMeta() => _changes.stream;
  @override
  Future<String> download(CloudMeta m) async => json!;
  @override
  Future<String> upload(String j,
      {required String? expectedRev, bool force = false, String? name}) async {
    if (!force && meta?.rev != expectedRev) {
      throw const CloudChangedException();
    }
    uploads++;
    json = j;
    meta = CloudMeta(rev: 'r$uploads', hash: contentHash(j), chunks: 1);
    _changes.add(meta);
    return meta!.rev;
  }
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  group('decideSync', () {
    const cloud = CloudMeta(rev: 'B', hash: 'hB', chunks: 1);
    SyncAction d(CloudMeta? c, LocalSyncState s, String h,
            {bool data = true}) =>
        decideSync(
            uid: 'u', cloud: c, state: s, localHash: h, localHasData: data);

    test('cloud kosong → unggah', () {
      expect(d(null, const LocalSyncState(), 'x'), SyncAction.upload);
    });
    test('isi sama → tidak apa-apa', () {
      expect(d(cloud, const LocalSyncState(), 'hB'), SyncAction.none);
    });
    test('cloud tetap, perangkat berubah → unggah; tidak berubah → none', () {
      const s = LocalSyncState(uid: 'u', rev: 'B', hash: 'h1');
      expect(d(cloud, s, 'h2'), SyncAction.upload);
      // Serialisasi beda dari cloud tapi perangkat tidak berubah: jangan unggah.
      expect(d(cloud, s, 'h1'), SyncAction.none);
    });
    test('cloud berubah, perangkat tidak → unduh; keduanya → konflik', () {
      const s = LocalSyncState(uid: 'u', rev: 'A', hash: 'h1');
      expect(d(cloud, s, 'h1'), SyncAction.download);
      expect(d(cloud, s, 'h2'), SyncAction.conflict);
    });
    test('akun baru di perangkat: kosong → unduh, berisi → konflik', () {
      const other = LocalSyncState(uid: 'lain', rev: 'B', hash: 'h1');
      expect(d(cloud, other, 'h1', data: false), SyncAction.download);
      expect(d(cloud, other, 'h1', data: true), SyncAction.conflict);
    });
  });

  test('contentHash stabil & peka perubahan', () {
    expect(contentHash('abc'), contentHash('abc'));
    expect(contentHash('abc'), isNot(contentHash('abd')));
    expect(contentHash('Rp 1.000 · café'), hasLength(16));
  });

  test('splitChunks menyambung kembali utuh', () {
    final text = 'x' * 25 + 'é' * 7;
    final parts = splitChunks(text, 10);
    expect(parts, hasLength(4));
    expect(parts.join(), text);
    expect(splitChunks(''), ['']);
  });

  group('SyncController', () {
    late SharedPreferences prefsA, prefsB;
    late AppDatabase dbA, dbB;
    late FakeCloud cloud;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      prefsA = await SharedPreferences.getInstance();
      // Dua perangkat = dua instance prefs palsu terpisah.
      prefsB = _MemPrefs.create();
      dbA = AppDatabase(NativeDatabase.memory());
      dbB = AppDatabase(NativeDatabase.memory());
      cloud = FakeCloud();
    });
    tearDown(() async {
      await dbA.close();
      await dbB.close();
    });

    SyncController ctl(AppDatabase db, SharedPreferences p) => SyncController(
        uid: 'u',
        db: db,
        backend: cloud,
        prefs: p,
        debounce: const Duration(milliseconds: 1));

    Future<int> makan(AppDatabase db) async =>
        (await db.watchCategories(TxType.expense).first)
            .firstWhere((c) => c.name == 'Makan')
            .id;

    test('perangkat A unggah, perangkat B baru mengunduh, lalu tanpa loop',
        () async {
      await dbA.addTransaction(
          amount: 15000,
          type: TxType.expense,
          categoryId: await makan(dbA),
          date: DateTime(2026, 12, 3, 9));
      final a = ctl(dbA, prefsA);
      await a.sync();
      expect(cloud.uploads, 1);
      expect(a.state.phase, SyncPhase.idle);
      expect(a.state.lastSyncedAt, isNotNull);

      final b = ctl(dbB, prefsB);
      await b.sync();
      final txB =
          await dbB.watchTransactions(DateTime(2026), DateTime(2027)).first;
      expect(txB.single.tx.amount, 15000);

      // Sinkron ulang di kedua sisi tidak mengunggah apa-apa lagi.
      await a.sync();
      await b.sync();
      expect(cloud.uploads, 1);
      a.dispose();
      b.dispose();
    });

    test('perubahan di B mengalir ke A; perubahan bersamaan = konflik',
        () async {
      final a = ctl(dbA, prefsA);
      await a.sync(); // unggah data bawaan
      final b = ctl(dbB, prefsB);
      await b.sync(); // B kosong → unduh (tidak ada catatan pengguna)
      expect(cloud.uploads, 1);

      await dbB.addTransaction(
          amount: 20000,
          type: TxType.expense,
          categoryId: await makan(dbB),
          date: DateTime(2026, 12, 4, 9));
      await b.sync();
      expect(cloud.uploads, 2);

      await a.sync();
      expect(
          (await dbA.watchTransactions(DateTime(2026), DateTime(2027)).first)
              .single
              .tx
              .amount,
          20000);

      // Keduanya berubah sebelum sinkron.
      await dbA.setBudget(await makan(dbA), 500000);
      await dbB.setBudget(await makan(dbB), 900000);
      await b.sync();
      await a.sync();
      expect(a.state.phase, SyncPhase.conflict);

      await a.resolveConflict(keepCloud: true);
      expect(a.state.phase, SyncPhase.idle);
      expect((await dbA.getBudget(await makan(dbA)))!.amount, 900000);
      expect(await a.hasUnsyncedChanges(), isFalse);
      a.dispose();
      b.dispose();
    });

    test('pilih "data perangkat ini" menimpa cloud', () async {
      final b = ctl(dbB, prefsB);
      await dbB.setBudget(await makan(dbB), 100000);
      await b.sync();

      await dbA.setBudget(await makan(dbA), 300000);
      final a = ctl(dbA, prefsA);
      await a.sync(); // akun baru di A & A berisi data → konflik
      expect(a.state.phase, SyncPhase.conflict);
      await a.resolveConflict(keepCloud: false);
      expect(a.state.phase, SyncPhase.idle);

      await b.sync();
      expect((await dbB.getBudget(await makan(dbB)))!.amount, 300000);
      a.dispose();
      b.dispose();
    });

    test('gagal jaringan → offline, bisa dicoba lagi', () async {
      final a =
          SyncController(uid: 'u', db: dbA, backend: _Offline(), prefs: prefsA);
      await a.sync();
      expect(a.state.phase, SyncPhase.offline);
      expect(a.state.error, isNotNull);
      a.dispose();
    });
  });
}

class _Offline implements SyncBackend {
  @override
  Future<CloudMeta?> fetchMeta() => Future.error(Exception('offline'));
  @override
  Stream<CloudMeta?> watchMeta() => const Stream.empty();
  @override
  Future<String> download(CloudMeta m) => Future.error(Exception('offline'));
  @override
  Future<String> upload(String j,
          {required String? expectedRev, bool force = false, String? name}) =>
      Future.error(Exception('offline'));
}

/// SharedPreferences kedua yang terpisah dari instance global tes.
class _MemPrefs implements SharedPreferences {
  _MemPrefs._();
  static SharedPreferences create() => _MemPrefs._();
  final _m = <String, Object>{};

  @override
  String? getString(String key) => _m[key] as String?;
  @override
  Future<bool> setString(String key, String value) async {
    _m[key] = value;
    return true;
  }

  @override
  Future<bool> remove(String key) async => _m.remove(key) != null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
