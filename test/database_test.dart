import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:dompetku/data/database.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Setiap tes membuka database baru di memori.
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late AppDatabase db;
  late int makanId;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    final expense = await db.watchCategories(TxType.expense).first;
    makanId = expense.firstWhere((c) => c.name == 'Makan').id;
  });

  tearDown(() => db.close());

  test('jumlah kategori & tanggal transaksi pertama', () async {
    final income = await db.watchCategories(TxType.income).first;
    final expense = await db.watchCategories(TxType.expense).first;
    expect(await db.watchCategoryCount().first, income.length + expense.length);
    expect(await db.watchFirstTransactionDate().first, isNull);

    for (final d in [DateTime(2026, 11, 3, 9), DateTime(2026, 10, 30, 8)]) {
      await db.addTransaction(
          amount: 1000, type: TxType.expense, categoryId: makanId, date: d);
    }
    expect(
        await db.watchFirstTransactionDate().first, DateTime(2026, 10, 30, 8));
  });

  group('anggaran', () {
    test('setBudget membuat lalu mengganti (upsert), removeBudget menghapus',
        () async {
      await db.setBudget(makanId, 1000000);
      expect((await db.getBudget(makanId))!.amount, 1000000);

      await db.setBudget(makanId, 750000);
      final all = await db.watchBudgets().first;
      expect(all, hasLength(1));
      expect(all.single.amount, 750000);

      await db.removeBudget(makanId);
      expect(await db.getBudget(makanId), isNull);
    });

    test('setBudget menolak nominal <= 0', () {
      expect(() => db.setBudget(makanId, 0), throwsArgumentError);
    });

    test('anggaran ikut terhapus saat kategorinya dihapus (ON DELETE CASCADE)',
        () async {
      final id = await db.addCategory('Kopi', 0xFF000000, TxType.expense);
      await db.setBudget(id, 200000);
      await db.deleteCategory(id);
      expect(await db.getBudget(id), isNull);
    });

    test(
        'expenseTotal hanya menghitung pengeluaran kategori itu di rentang bulan',
        () async {
      final gaji = (await db.watchCategories(TxType.income).first).first.id;
      Future<void> add(int amount, TxType type, int cat, DateTime d) => db
          .addTransaction(amount: amount, type: type, categoryId: cat, date: d);

      await add(
          10000, TxType.expense, makanId, DateTime(2026, 12, 1)); // awal bulan
      await add(20000, TxType.expense, makanId,
          DateTime(2026, 12, 31, 23, 59)); // akhir bulan
      await add(40000, TxType.expense, makanId,
          DateTime(2027, 1, 1)); // bulan berikut
      await add(80000, TxType.expense, makanId,
          DateTime(2026, 11, 30, 23, 59)); // bulan lalu
      await add(
          160000, TxType.income, gaji, DateTime(2026, 12, 10)); // pemasukan

      final total =
          await db.expenseTotal(makanId, DateTime(2026, 12), DateTime(2027, 1));
      expect(total, 30000);
      expect(
          await db.expenseTotal(makanId, DateTime(2025, 1), DateTime(2025, 2)),
          0);
    });
  });

  test('transactionDates mengembalikan tanggal semua transaksi', () async {
    await db.addTransaction(
        amount: 1,
        type: TxType.expense,
        categoryId: makanId,
        date: DateTime(2026, 11, 3, 8));
    await db.addTransaction(
        amount: 2,
        type: TxType.expense,
        categoryId: makanId,
        date: DateTime(2026, 12, 5, 12));
    expect((await db.transactionDates())..sort(),
        [DateTime(2026, 11, 3, 8), DateTime(2026, 12, 5, 12)]);
  });

  test('balance: pemasukan − pengeluaran dalam rentang bulan', () async {
    final gaji = (await db.watchCategories(TxType.income).first).first.id;
    final transport = (await db.watchCategories(TxType.expense).first)
        .firstWhere((c) => c.name == 'Transport')
        .id;
    Future<void> add(int amount, TxType type, int cat, DateTime d) =>
        db.addTransaction(amount: amount, type: type, categoryId: cat, date: d);
    final dec = DateTime(2026, 12), jan = DateTime(2027, 1);

    expect(await db.balance(dec, jan), 0);
    await add(360000, TxType.income, gaji, DateTime(2026, 12, 1));
    await add(295000, TxType.expense, transport, DateTime(2026, 12, 3));
    await add(85000, TxType.expense, makanId, DateTime(2026, 12, 31, 23, 59));
    await add(
        999000, TxType.expense, makanId, DateTime(2027, 1, 1)); // bulan lain
    expect(await db.balance(dec, jan), -20000);
  });

  test('migrasi v1 -> v3: data lama tetap utuh, tabel baru tersedia', () async {
    // Skema v1 persis seperti yang dibuat Drift sebelum fitur anggaran.
    final legacy = AppDatabase(NativeDatabase.memory(setup: (raw) {
      raw.execute(
          'CREATE TABLE "categories" ("id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, '
          '"name" TEXT NOT NULL, "color" INTEGER NOT NULL, "type" INTEGER NOT NULL)');
      raw.execute(
          'CREATE TABLE "transactions" ("id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, '
          '"amount" INTEGER NOT NULL, "type" INTEGER NOT NULL, '
          '"category_id" INTEGER NOT NULL REFERENCES categories(id), '
          '"date" INTEGER NOT NULL, "note" TEXT NULL)');
      raw.execute(
          "INSERT INTO categories (id, name, color, type) VALUES (1, 'Makan', 1, 1), (2, 'Gaji', 2, 0)");
      raw.execute(
          "INSERT INTO transactions (amount, type, category_id, date, note) "
          "VALUES (50000, 1, 1, 1796000000, 'nasi'), (5000000, 0, 2, 1796000000, NULL)");
      raw.execute('PRAGMA user_version = 1');
    }));
    addTearDown(legacy.close);

    // Kategori tidak di-seed ulang (onCreate tidak boleh jalan).
    final expense = await legacy.watchCategories(TxType.expense).first;
    expect(expense.map((c) => c.name), ['Makan']);
    final income = await legacy.watchCategories(TxType.income).first;
    expect(income.map((c) => c.name), ['Gaji']);

    final txs =
        await legacy.watchTransactions(DateTime(2000), DateTime(2100)).first;
    expect(txs, hasLength(2));
    expect(txs.map((t) => t.tx.amount).toSet(), {50000, 5000000});
    expect(txs.firstWhere((t) => t.tx.amount == 50000).tx.note, 'nasi');

    // Tabel baru bisa dipakai.
    await legacy.setBudget(1, 300000);
    expect((await legacy.getBudget(1))!.amount, 300000);

    final version =
        await legacy.customSelect('PRAGMA user_version').getSingle();
    expect(version.read<int>('user_version'), 3);
    await legacy.addRecurring(
        amount: 1,
        type: TxType.expense,
        categoryId: 1,
        firstDate: DateTime(2027));
    expect(await legacy.watchRecurring().first, hasLength(1));
  });

  test('migrasi v2 -> v3: anggaran & transaksi tetap, recurring_rules dibuat',
      () async {
    final legacy = AppDatabase(NativeDatabase.memory(setup: (raw) {
      raw.execute(
          'CREATE TABLE "categories" ("id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, '
          '"name" TEXT NOT NULL, "color" INTEGER NOT NULL, "type" INTEGER NOT NULL)');
      raw.execute(
          'CREATE TABLE "transactions" ("id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, '
          '"amount" INTEGER NOT NULL, "type" INTEGER NOT NULL, '
          '"category_id" INTEGER NOT NULL REFERENCES categories(id), '
          '"date" INTEGER NOT NULL, "note" TEXT NULL)');
      raw.execute('CREATE TABLE "budgets" ("category_id" INTEGER NOT NULL '
          'REFERENCES categories(id) ON DELETE CASCADE, "amount" INTEGER NOT NULL, '
          'PRIMARY KEY ("category_id"))');
      raw.execute(
          "INSERT INTO categories (id, name, color, type) VALUES (1, 'Makan', 1, 1)");
      raw.execute(
          "INSERT INTO transactions (amount, type, category_id, date) VALUES (50000, 1, 1, 1796000000)");
      raw.execute(
          'INSERT INTO budgets (category_id, amount) VALUES (1, 300000)');
      raw.execute('PRAGMA user_version = 2');
    }));
    addTearDown(legacy.close);
    expect((await legacy.getBudget(1))!.amount, 300000);
    expect(await legacy.watchTransactions(DateTime(2000), DateTime(2100)).first,
        hasLength(1));
    expect(await legacy.watchRecurring().first, isEmpty);
    final v = await legacy.customSelect('PRAGMA user_version').getSingle();
    expect(v.read<int>('user_version'), 3);
  });

  group('transaksi berulang', () {
    late int gajiId;
    setUp(() async {
      gajiId = (await db.watchCategories(TxType.income).first).first.id;
    });

    Future<List<TxWithCategory>> allTx() =>
        db.watchTransactions(DateTime(1900), DateTime(9999)).first;

    test('mencatat yang jatuh tempo, idempoten bila dijalankan ulang',
        () async {
      await db.addRecurring(
          amount: 360000,
          type: TxType.income,
          categoryId: gajiId,
          firstDate: DateTime(2026, 10, 25),
          note: 'Gaji');
      expect(
          await db.generateDueRecurring(DateTime(2026, 12, 5)), 2); // Okt, Nov
      expect(await db.generateDueRecurring(DateTime(2026, 12, 5)), 0);
      final txs = await allTx();
      expect(txs.map((t) => t.tx.date),
          [DateTime(2026, 11, 25, 7), DateTime(2026, 10, 25, 7)]);
      expect(txs.first.tx.note, 'Gaji');
      expect(await db.generateDueRecurring(DateTime(2026, 12, 25)), 1);
      final rule = (await db.watchRecurring().first).single;
      expect(rule.rule.generatedCount, 3);
      expect(rule.nextDate, DateTime(2027, 1, 25, 7));
    });

    test('transaksi hasil otomatis yang dihapus tidak dibuat ulang', () async {
      await db.addRecurring(
          amount: 100,
          type: TxType.expense,
          categoryId: makanId,
          firstDate: DateTime(2026, 12, 1));
      await db.generateDueRecurring(DateTime(2026, 12, 5));
      await db.deleteTransaction((await allTx()).single.tx.id);
      expect(await db.generateDueRecurring(DateTime(2026, 12, 6)), 0);
      expect(await allTx(), isEmpty);
    });

    test('dijeda tidak dicatat; dilanjutkan tidak menagih bulan terlewat',
        () async {
      final id = await db.addRecurring(
          amount: 100,
          type: TxType.expense,
          categoryId: makanId,
          firstDate: DateTime(2026, 6, 10));
      await db.setRecurringActive(id, false, now: DateTime(2026, 6, 1));
      expect(await db.generateDueRecurring(DateTime(2026, 12, 5)), 0);
      await db.setRecurringActive(id, true, now: DateTime(2026, 12, 5));
      expect(await db.generateDueRecurring(DateTime(2026, 12, 5)), 0);
      expect(await db.generateDueRecurring(DateTime(2026, 12, 10)), 1);
      expect((await allTx()).single.tx.date, DateTime(2026, 12, 10, 7));
    });

    test('ubah tanggal berikutnya: jadwal mulai ulang dari tanggal itu',
        () async {
      final id = await db.addRecurring(
          amount: 100,
          type: TxType.expense,
          categoryId: makanId,
          firstDate: DateTime(2026, 11, 1));
      await db.generateDueRecurring(DateTime(2026, 11, 2));
      await db.updateRecurring(id,
          amount: 200,
          type: TxType.expense,
          categoryId: makanId,
          nextDate: DateTime(2026, 12, 28));
      expect(await db.generateDueRecurring(DateTime(2026, 12, 27)), 0);
      expect(await db.generateDueRecurring(DateTime(2026, 12, 28)), 1);
      final amounts = (await allTx()).map((t) => t.tx.amount);
      expect(amounts, [200, 100]);
    });

    test('kategori yang dipakai aturan berulang tidak bisa dihapus', () async {
      final kopi = await db.addCategory('Kopi', 0xFF000000, TxType.expense);
      await db.addRecurring(
          amount: 1,
          type: TxType.expense,
          categoryId: kopi,
          firstDate: DateTime(2027));
      expect(await db.categoryInUse(kopi), isTrue);
    });
  });
}
