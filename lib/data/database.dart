import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import '../core/recurring.dart';

part 'database.g.dart';

enum TxType { income, expense }

// Nama data class diganti agar tidak bentrok dengan `Category` milik Flutter.
@DataClassName('CategoryEntry')
class Categories extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().withLength(min: 1, max: 40)();
  IntColumn get color => integer()();
  IntColumn get type => intEnum<TxType>()();
}

@DataClassName('TxEntry')
class Transactions extends Table {
  IntColumn get id => integer().autoIncrement()();

  /// Nominal dalam rupiah, selalu positif. Pakai int, bukan double.
  IntColumn get amount => integer()();
  IntColumn get type => intEnum<TxType>()();
  IntColumn get categoryId =>
      integer().customConstraint('NOT NULL REFERENCES categories(id)')();
  DateTimeColumn get date => dateTime()();
  TextColumn get note => text().nullable()();
}

/// Anggaran (batas pengeluaran) bulanan per kategori pengeluaran.
/// Satu baris per kategori; berlaku sama untuk setiap bulan.
@DataClassName('BudgetEntry')
class Budgets extends Table {
  IntColumn get categoryId => integer().customConstraint(
      'NOT NULL REFERENCES categories(id) ON DELETE CASCADE')();

  /// Batas per bulan dalam rupiah, selalu > 0.
  IntColumn get amount => integer()();

  @override
  Set<Column> get primaryKey => {categoryId};
}

/// Aturan transaksi berulang bulanan.
@DataClassName('RecurringEntry')
class RecurringRules extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get amount => integer()();
  IntColumn get type => intEnum<TxType>()();
  IntColumn get categoryId =>
      integer().customConstraint('NOT NULL REFERENCES categories(id)')();
  TextColumn get note => text().nullable()();

  /// Kejadian pertama; harinya menentukan tanggal setiap bulan.
  DateTimeColumn get firstDate => dateTime()();

  /// Jumlah kejadian (sejak [firstDate]) yang sudah dicatat sebagai transaksi.
  IntColumn get generatedCount => integer().withDefault(const Constant(0))();
  BoolColumn get active => boolean().withDefault(const Constant(true))();
}

class RecurringWithCategory {
  const RecurringWithCategory(this.rule, this.category);
  final RecurringEntry rule;
  final CategoryEntry category;

  /// Tanggal kejadian berikutnya yang belum dicatat.
  DateTime get nextDate => occurrenceDate(rule.firstDate, rule.generatedCount);
}

class TxWithCategory {
  const TxWithCategory(this.tx, this.category);
  final TxEntry tx;
  final CategoryEntry category;
}

class CategoryTotal {
  const CategoryTotal(
      {required this.id,
      required this.name,
      required this.color,
      required this.total});
  final int id;
  final String name;
  final int color;
  final int total;
}

@DriftDatabase(tables: [Categories, Transactions, Budgets, RecurringRules])
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor])
      : super(executor ??
            driftDatabase(
              name: 'dompetku',
              // Untuk web (Chrome): file ini ada di folder web/, versinya harus cocok
              // dengan package sqlite3 & drift di pubspec.lock.
              web: DriftWebOptions(
                sqlite3Wasm: Uri.parse('sqlite3.wasm'),
                driftWorker: Uri.parse('drift_worker.js'),
              ),
            ));

  @override

  /// Riwayat skema:
  /// 1 — categories, transactions
  /// 2 — tambah tabel budgets
  /// 3 — tambah tabel recurring_rules
  int get schemaVersion => 3;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          await m.createAll();
          await _seedCategories();
        },
        onUpgrade: (m, from, to) async {
          // Hanya MENAMBAH; jangan pernah menghapus/membuat ulang tabel yang berisi data pengguna.
          if (from < 2) {
            await m.createTable(budgets);
          }
          if (from < 3) {
            await m.createTable(recurringRules);
          }
        },
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON');
        },
      );

  /// Hapus SEMUA data lalu kembalikan kategori bawaan (mis. saat keluar akun).
  Future<void> resetAllData() => transaction(() async {
        await delete(budgets).go();
        await delete(recurringRules).go();
        await delete(transactions).go();
        await delete(categories).go();
        await _seedCategories();
      });

  /// True bila pengguna sudah mencatat sesuatu (transaksi, anggaran, atau
  /// transaksi berulang). Kategori bawaan saja tidak dihitung.
  Future<bool> hasUserData() async {
    Future<int> count(TableInfo t) async {
      final c = countAll();
      final row = await (selectOnly(t)..addColumns([c])).getSingle();
      return row.read(c) ?? 0;
    }

    return await count(transactions) > 0 ||
        await count(budgets) > 0 ||
        await count(recurringRules) > 0;
  }

  Future<void> _seedCategories() async {
    const expense = [
      ('Makan', 0xFF5E9C93),
      ('Kos', 0xFFD9B26A),
      ('Transport', 0xFF7C93B5),
      ('Hiburan', 0xFFC98A6B),
      ('Belanja', 0xFF9DB58A),
      ('Kesehatan', 0xFFA894B5),
      ('Lainnya', 0xFFB9C4BF),
    ];
    const income = [
      ('Gaji', 0xFF5E9C93),
      ('Lainnya', 0xFFB9C4BF),
    ];
    await batch((b) {
      b.insertAll(categories, [
        for (final (name, color) in expense)
          CategoriesCompanion.insert(
              name: name, color: color, type: TxType.expense),
        for (final (name, color) in income)
          CategoriesCompanion.insert(
              name: name, color: color, type: TxType.income),
      ]);
    });
  }

  // ---------- Kategori ----------

  Stream<List<CategoryEntry>> watchCategories(TxType type) {
    return (select(categories)
          ..where((c) => c.type.equalsValue(type))
          ..orderBy([(c) => OrderingTerm.asc(c.id)]))
        .watch();
  }

  /// Jumlah semua kategori (pemasukan + pengeluaran).
  Stream<int> watchCategoryCount() {
    final count = categories.id.count();
    return (selectOnly(categories)..addColumns([count]))
        .map((r) => r.read(count) ?? 0)
        .watchSingle();
  }

  Future<int> addCategory(String name, int color, TxType type) =>
      into(categories).insert(
          CategoriesCompanion.insert(name: name, color: color, type: type));

  Future<void> updateCategory(int id, String name, int color) =>
      (update(categories)..where((c) => c.id.equals(id)))
          .write(CategoriesCompanion(name: Value(name), color: Value(color)));

  /// True jika kategori dipakai transaksi atau aturan berulang.
  Future<bool> categoryInUse(int id) async {
    final txCount = transactions.id.count();
    final tx = await (selectOnly(transactions)
          ..addColumns([txCount])
          ..where(transactions.categoryId.equals(id)))
        .getSingle();
    if ((tx.read(txCount) ?? 0) > 0) return true;
    final ruleCount = recurringRules.id.count();
    final rules = await (selectOnly(recurringRules)
          ..addColumns([ruleCount])
          ..where(recurringRules.categoryId.equals(id)))
        .getSingle();
    return (rules.read(ruleCount) ?? 0) > 0;
  }

  Future<void> deleteCategory(int id) =>
      (delete(categories)..where((c) => c.id.equals(id))).go();

  // ---------- Anggaran ----------

  Stream<List<BudgetEntry>> watchBudgets() => select(budgets).watch();

  Future<BudgetEntry?> getBudget(int categoryId) =>
      (select(budgets)..where((b) => b.categoryId.equals(categoryId)))
          .getSingleOrNull();

  /// Membuat atau mengganti anggaran kategori. [amount] harus > 0.
  Future<void> setBudget(int categoryId, int amount) {
    if (amount <= 0) {
      throw ArgumentError.value(amount, 'amount', 'harus lebih dari 0');
    }
    return into(budgets).insertOnConflictUpdate(
        BudgetsCompanion.insert(categoryId: Value(categoryId), amount: amount));
  }

  Future<void> removeBudget(int categoryId) =>
      (delete(budgets)..where((b) => b.categoryId.equals(categoryId))).go();

  /// Total pengeluaran satu kategori dalam rentang [start, end).
  Future<int> expenseTotal(int categoryId, DateTime start, DateTime end) async {
    final total = transactions.amount.sum();
    final row = await (selectOnly(transactions)
          ..addColumns([total])
          ..where(transactions.categoryId.equals(categoryId) &
              transactions.type.equalsValue(TxType.expense) &
              transactions.date.isBiggerOrEqualValue(start) &
              transactions.date.isSmallerThanValue(end)))
        .getSingle();
    return row.read(total) ?? 0;
  }

  /// Saldo (pemasukan − pengeluaran) dalam rentang [start, end).
  Future<int> balance(DateTime start, DateTime end) async {
    final row = await customSelect(
      'SELECT COALESCE(SUM(CASE WHEN type = ? THEN amount ELSE -amount END), 0) AS b '
      'FROM transactions WHERE date >= ? AND date < ?',
      variables: [
        Variable.withInt(TxType.income.index),
        Variable.withDateTime(start),
        Variable.withDateTime(end),
      ],
      readsFrom: {transactions},
    ).getSingle();
    return row.read<int>('b');
  }

  // ---------- Transaksi berulang ----------

  Stream<List<RecurringWithCategory>> watchRecurring() {
    final query = select(recurringRules).join([
      innerJoin(categories, categories.id.equalsExp(recurringRules.categoryId)),
    ])
      ..orderBy([OrderingTerm.asc(recurringRules.id)]);
    return query.watch().map((rows) => rows
        .map((r) => RecurringWithCategory(
            r.readTable(recurringRules), r.readTable(categories)))
        .toList());
  }

  Future<int> addRecurring({
    required int amount,
    required TxType type,
    required int categoryId,
    required DateTime firstDate,
    String? note,
  }) =>
      into(recurringRules).insert(RecurringRulesCompanion.insert(
        amount: amount,
        type: type,
        categoryId: categoryId,
        firstDate: firstDate,
        note: Value(note),
      ));

  /// Ubah aturan. Bila [nextDate] diisi, jadwal dimulai ulang dari tanggal itu
  /// (kejadian yang sudah tercatat tidak diubah).
  Future<void> updateRecurring(
    int id, {
    required int amount,
    required TxType type,
    required int categoryId,
    String? note,
    DateTime? nextDate,
  }) =>
      (update(recurringRules)..where((r) => r.id.equals(id))).write(
        RecurringRulesCompanion(
          amount: Value(amount),
          type: Value(type),
          categoryId: Value(categoryId),
          note: Value(note),
          firstDate: nextDate == null ? const Value.absent() : Value(nextDate),
          generatedCount:
              nextDate == null ? const Value.absent() : const Value(0),
        ),
      );

  Future<void> deleteRecurring(int id) =>
      (delete(recurringRules)..where((r) => r.id.equals(id))).go();

  /// Jeda / lanjutkan. Saat dilanjutkan, bulan-bulan yang terlewat selama
  /// dijeda dilewati (tidak dicatat).
  Future<void> setRecurringActive(int id, bool active,
      {required DateTime now}) {
    return transaction(() async {
      final rule = await (select(recurringRules)..where((r) => r.id.equals(id)))
          .getSingleOrNull();
      if (rule == null || rule.active == active) return;
      await (update(recurringRules)..where((r) => r.id.equals(id))).write(
        RecurringRulesCompanion(
          active: Value(active),
          generatedCount: active
              ? Value(firstIndexFromToday(
                  firstDate: rule.firstDate,
                  generatedCount: rule.generatedCount,
                  now: now))
              : const Value.absent(),
        ),
      );
    });
  }

  /// Catat semua kejadian aturan aktif yang sudah jatuh tempo. Atomik: setiap
  /// transaksi yang dibuat dan penambahan generatedCount terjadi bersamaan,
  /// sehingga tidak pernah tercatat dua kali. Mengembalikan jumlah transaksi.
  Future<int> generateDueRecurring(DateTime now) {
    return transaction(() async {
      final rules = await (select(recurringRules)
            ..where((r) => r.active.equals(true)))
          .get();
      var created = 0;
      for (final rule in rules) {
        final due = dueOccurrences(
            firstDate: rule.firstDate,
            generatedCount: rule.generatedCount,
            now: now);
        if (due.isEmpty) continue;
        for (final date in due) {
          await into(transactions).insert(TransactionsCompanion.insert(
            amount: rule.amount,
            type: rule.type,
            categoryId: rule.categoryId,
            date: date,
            note: Value(rule.note),
          ));
        }
        await (update(recurringRules)..where((r) => r.id.equals(rule.id)))
            .write(RecurringRulesCompanion(
                generatedCount: Value(rule.generatedCount + due.length)));
        created += due.length;
      }
      return created;
    });
  }

  /// Tanggal semua transaksi (untuk daftar bulan yang punya data).
  Future<List<DateTime>> transactionDates() async {
    final rows =
        await (selectOnly(transactions)..addColumns([transactions.date])).get();
    return [for (final r in rows) r.read(transactions.date)!];
  }

  /// Tanggal transaksi paling awal, null bila belum ada transaksi.
  Stream<DateTime?> watchFirstTransactionDate() {
    final first = transactions.date.min();
    return (selectOnly(transactions)..addColumns([first]))
        .map((r) => r.read(first))
        .watchSingle();
  }

  // ---------- Transaksi ----------

  /// Transaksi dalam rentang [start, end), terbaru dulu.
  Stream<List<TxWithCategory>> watchTransactions(DateTime start, DateTime end) {
    final query = select(transactions).join([
      innerJoin(categories, categories.id.equalsExp(transactions.categoryId)),
    ])
      ..where(transactions.date.isBiggerOrEqualValue(start) &
          transactions.date.isSmallerThanValue(end))
      ..orderBy([
        OrderingTerm.desc(transactions.date),
        OrderingTerm.desc(transactions.id)
      ]);

    return query.watch().map((rows) => rows
        .map((r) =>
            TxWithCategory(r.readTable(transactions), r.readTable(categories)))
        .toList());
  }

  /// SUM(amount) pengeluaran per kategori, GROUP BY kategori — inti dari ringkasan bulanan.
  Stream<List<CategoryTotal>> watchExpenseByCategory(
      DateTime start, DateTime end) {
    final total = transactions.amount.sum();
    final query = selectOnly(transactions).join([
      innerJoin(categories, categories.id.equalsExp(transactions.categoryId),
          useColumns: false),
    ])
      ..addColumns([categories.id, categories.name, categories.color, total])
      ..where(transactions.type.equalsValue(TxType.expense) &
          transactions.date.isBiggerOrEqualValue(start) &
          transactions.date.isSmallerThanValue(end))
      ..groupBy([categories.id])
      ..orderBy([OrderingTerm.desc(total)]);

    return query.watch().map((rows) => rows
        .map((r) => CategoryTotal(
              id: r.read(categories.id)!,
              name: r.read(categories.name)!,
              color: r.read(categories.color)!,
              total: r.read(total) ?? 0,
            ))
        .toList());
  }

  Future<int> addTransaction({
    required int amount,
    required TxType type,
    required int categoryId,
    required DateTime date,
    String? note,
  }) {
    return into(transactions).insert(TransactionsCompanion.insert(
      amount: amount,
      type: type,
      categoryId: categoryId,
      date: date,
      note: Value(note),
    ));
  }

  Future<void> updateTransaction(TxEntry entry) =>
      update(transactions).replace(entry);

  Future<void> deleteTransaction(int id) =>
      (delete(transactions)..where((t) => t.id.equals(id))).go();

  /// Mengembalikan transaksi yang baru dihapus (tombol "Urungkan").
  Future<void> restoreTransaction(TxEntry entry) =>
      into(transactions).insert(entry);
}
