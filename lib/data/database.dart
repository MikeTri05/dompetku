import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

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

@DriftDatabase(tables: [Categories, Transactions])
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
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          await m.createAll();
          await _seedCategories();
        },
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON');
        },
      );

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

  Future<int> addCategory(String name, int color, TxType type) =>
      into(categories).insert(
          CategoriesCompanion.insert(name: name, color: color, type: type));

  Future<void> updateCategory(int id, String name, int color) =>
      (update(categories)..where((c) => c.id.equals(id)))
          .write(CategoriesCompanion(name: Value(name), color: Value(color)));

  Future<bool> categoryInUse(int id) async {
    final count = transactions.id.count();
    final row = await (selectOnly(transactions)
          ..addColumns([count])
          ..where(transactions.categoryId.equals(id)))
        .getSingle();
    return (row.read(count) ?? 0) > 0;
  }

  Future<void> deleteCategory(int id) =>
      (delete(categories)..where((c) => c.id.equals(id))).go();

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
