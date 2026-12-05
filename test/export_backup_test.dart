import 'dart:convert';

import 'package:dompetku/core/export.dart';
import 'package:dompetku/data/backup.dart';
import 'package:dompetku/data/database.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

CategoryEntry cat(int id, String name, [TxType type = TxType.expense]) =>
    CategoryEntry(id: id, name: name, color: 0xFF5E9C93, type: type);

TxWithCategory tx(int id, int amount, CategoryEntry c, DateTime d,
        [String? note]) =>
    TxWithCategory(
        TxEntry(
            id: id,
            amount: amount,
            type: c.type,
            categoryId: c.id,
            date: d,
            note: note),
        c);

Future<AppDatabase> seeded() async {
  final db = AppDatabase(NativeDatabase.memory());
  final expense = await db.watchCategories(TxType.expense).first;
  final income = await db.watchCategories(TxType.income).first;
  final makan = expense.firstWhere((c) => c.name == 'Makan').id;
  await db.addTransaction(
      amount: 360000,
      type: TxType.income,
      categoryId: income.first.id,
      date: DateTime(2026, 12, 1, 9),
      note: 'Gaji "Desember"; bonus');
  await db.addTransaction(
      amount: 85000,
      type: TxType.expense,
      categoryId: makan,
      date: DateTime(2026, 12, 5, 12, 30));
  await db.setBudget(makan, 100000);
  final rule = await db.addRecurring(
      amount: 360000,
      type: TxType.income,
      categoryId: income.first.id,
      firstDate: DateTime(2027, 1, 25),
      note: 'Gaji');
  await db.setRecurringActive(rule, false, now: DateTime(2026, 12, 5));
  return db;
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  setUpAll(() => initializeDateFormatting('id_ID'));

  group('CSV', () {
    test('escape sel: pemisah, kutip, baris baru', () {
      expect(csvCell('Makan'), 'Makan');
      expect(csvCell('a;b'), '"a;b"');
      expect(csvCell('kata "kutip"'), '"kata ""kutip"""');
      expect(csvCell('dua\nbaris'), '"dua\nbaris"');
    });

    test('cegah formula injection', () {
      expect(csvCell('=HYPERLINK("x")'), '"\'=HYPERLINK(""x"")"');
      expect(csvCell('+62 812'), "'+62 812");
      expect(csvCell('-diskon'), "'-diskon");
      expect(csvCell('@user'), "'@user");
    });

    test('isi file: header, urut terlama dulu, nominal polos, CRLF', () {
      final makan = cat(1, 'Makan');
      final gaji = cat(2, 'Gaji', TxType.income);
      final csv = buildTransactionsCsv([
        tx(2, 85000, makan, DateTime(2026, 12, 5, 12, 30), 'nasi; ayam'),
        tx(1, 360000, gaji, DateTime(2026, 12, 1, 9)),
      ]);
      expect(
          csv,
          'Tanggal;Jam;Jenis;Kategori;Nominal;Catatan\r\n'
          '2026-12-01;09:00;Pemasukan;Gaji;360000;\r\n'
          '2026-12-05;12:30;Pengeluaran;Makan;85000;"nasi; ayam"\r\n');
    });

    test('BOM UTF-8 di awal', () {
      final bytes = utf8WithBom('é');
      expect(bytes.sublist(0, 3), [0xEF, 0xBB, 0xBF]);
      expect(utf8.decode(bytes.sublist(3)), 'é');
    });

    test('nama file', () {
      final now = DateTime(2026, 12, 5, 14, 7);
      expect(csvFileName(month: DateTime(2026, 12), now: now),
          'dompetku-transaksi-2026-12.csv');
      expect(csvFileName(now: now), 'dompetku-transaksi-semua-2026-12-05.csv');
      expect(backupFileName(now), 'dompetku-backup-2026-12-05-1407.json');
    });
  });

  group('backup', () {
    test('backup -> file -> pulihkan ke perangkat lain: data identik',
        () async {
      final source = await seeded();
      addTearDown(source.close);
      final backup = await source.createBackup(now: DateTime(2026, 12, 5));
      final bytes = backup.encode();

      final target = AppDatabase(NativeDatabase.memory());
      addTearDown(target.close);
      // Perangkat baru: sudah punya kategori bawaan + satu transaksi lain.
      final t = (await target.watchCategories(TxType.expense).first).first;
      await target.addTransaction(
          amount: 1,
          type: TxType.expense,
          categoryId: t.id,
          date: DateTime(2020));

      await target.restoreBackup(BackupData.decode(bytes));

      final after = await target.createBackup(now: DateTime(2026, 12, 5));
      expect(jsonEncode(after.toJson()), jsonEncode(backup.toJson()));
      final txs =
          await target.watchTransactions(DateTime(1900), DateTime(9999)).first;
      expect(txs.map((e) => e.tx.amount), [85000, 360000]);
      expect(txs.last.tx.note, 'Gaji "Desember"; bonus');
      expect(txs.first.tx.date, DateTime(2026, 12, 5, 12, 30));
    });

    test('transaksi baru setelah pulih tidak bentrok id', () async {
      final source = await seeded();
      addTearDown(source.close);
      final target = AppDatabase(NativeDatabase.memory());
      addTearDown(target.close);
      await target.restoreBackup(BackupData.decode(
          (await source.createBackup(now: DateTime(2026))).encode()));
      final cat = (await target.watchCategories(TxType.expense).first).first;
      final id = await target.addTransaction(
          amount: 5000,
          type: TxType.expense,
          categoryId: cat.id,
          date: DateTime(2026, 12, 6));
      final ids = (await target.createBackup(now: DateTime(2026)))
          .transactions
          .map((t) => t.id);
      expect(ids.toSet(), hasLength(3));
      expect(ids, contains(id));
    });

    test('gagal di tengah pemulihan: data lama tetap utuh (atomik)', () async {
      final db = await seeded();
      addTearDown(db.close);
      final before =
          jsonEncode((await db.createBackup(now: DateTime(2026))).toJson());

      // Lolos dari decode() tidak mungkin, jadi bangun manual: transaksi
      // menunjuk kategori yang tidak ada -> FOREIGN KEY gagal saat insert.
      final broken = BackupData(
        exportedAt: null,
        categories: [cat(1, 'Makan')],
        transactions: [
          TxEntry(
              id: 1,
              amount: 1,
              type: TxType.expense,
              categoryId: 999,
              date: DateTime(2026)),
        ],
        budgets: const [],
      );
      await expectLater(db.restoreBackup(broken), throwsA(anything));

      final after =
          jsonEncode((await db.createBackup(now: DateTime(2026))).toJson());
      expect(after, before);
    });

    group('file tidak valid ditolak dengan pesan jelas', () {
      List<int> json(Object o) => utf8.encode(jsonEncode(o));
      Map<String, Object?> valid() => {
            'format': kBackupFormat,
            'version': 1,
            'categories': [
              {'id': 1, 'name': 'Makan', 'color': 1, 'type': 'expense'},
              {'id': 2, 'name': 'Gaji', 'color': 1, 'type': 'income'},
            ],
            'transactions': [
              {
                'id': 1,
                'amount': 1000,
                'type': 'expense',
                'categoryId': 1,
                'date': '2026-12-05T10:00:00.000',
                'note': null
              },
            ],
            'budgets': [
              {'categoryId': 1, 'amount': 5000}
            ],
          };
      Matcher fails(String part) => throwsA(isA<FormatException>()
          .having((e) => e.message, 'message', contains(part)));

      test('yang valid diterima', () {
        final d = BackupData.decode(json(valid()));
        expect(d.transactions.single.date, DateTime(2026, 12, 5, 10));
      });
      test('bukan JSON', () {
        expect(() => BackupData.decode(utf8.encode('halo')),
            fails('bukan backup'));
      });
      test('JSON lain', () {
        expect(() => BackupData.decode(json({'a': 1})), fails('bukan backup'));
      });
      test('versi lebih baru', () {
        expect(() => BackupData.decode(json(valid()..['version'] = 99)),
            fails('lebih baru'));
      });
      test('transaksi ke kategori yang tidak ada', () {
        final v = valid();
        (v['transactions'] as List).add({
          'id': 2,
          'amount': 1,
          'type': 'expense',
          'categoryId': 77,
          'date': '2026-12-05T10:00:00.000'
        });
        expect(() => BackupData.decode(json(v)), fails('kategori #77'));
      });
      test('nominal nol / tanggal rusak / id ganda', () {
        Map<String, Object?> withTx(Map<String, Object?> t) =>
            valid()..['transactions'] = [t];
        final base =
            (valid()['transactions'] as List).first as Map<String, Object?>;
        expect(() => BackupData.decode(json(withTx({...base, 'amount': 0}))),
            fails('bernominal 0'));
        expect(
            () => BackupData.decode(json(withTx({...base, 'date': 'kemarin'}))),
            fails('tanggal'));
        final v = valid();
        (v['categories'] as List)
            .add({'id': 1, 'name': 'X', 'color': 1, 'type': 'expense'});
        expect(() => BackupData.decode(json(v)), fails('ganda'));
      });
      test('anggaran untuk kategori pemasukan', () {
        final v = valid()
          ..['budgets'] = [
            {'categoryId': 2, 'amount': 1}
          ];
        expect(() => BackupData.decode(json(v)),
            fails('bukan kategori pengeluaran'));
      });
      test('backup v1 (tanpa transaksi berulang) tetap diterima', () {
        final d = BackupData.decode(json(valid()));
        expect(d.recurring, isEmpty);
      });
      test('v2: aturan berulang dengan kategori beda jenis ditolak', () {
        final v = valid()
          ..['version'] = 2
          ..['recurring'] = [
            {
              'id': 1,
              'amount': 1,
              'type': 'income',
              'categoryId': 1, // Makan = pengeluaran
              'firstDate': '2027-01-25T00:00:00.000',
              'generatedCount': 0,
              'active': true,
              'note': null,
            }
          ];
        expect(() => BackupData.decode(json(v)), fails('jenisnya berbeda'));
      });
      test('v2 tanpa bagian recurring ditolak', () {
        expect(() => BackupData.decode(json(valid()..['version'] = 2)),
            fails('recurring'));
      });
      test('file dengan BOM tetap terbaca', () {
        final bytes = [0xEF, 0xBB, 0xBF, ...json(valid())];
        expect(BackupData.decode(bytes).categories, hasLength(2));
      });
    });
  });
}
