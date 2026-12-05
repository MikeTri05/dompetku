import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'data/database.dart';

final databaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});

/// Tab aktif di navigasi bawah: 0 Beranda, 1 Riwayat, 2 Statistik, 3 Profil.
final navIndexProvider = StateProvider<int>((ref) => 0);

/// Bulan yang sedang dilihat (selalu tanggal 1).
final selectedMonthProvider = StateProvider<DateTime>((ref) {
  final now = DateTime.now();
  return DateTime(now.year, now.month);
});

DateTime _nextMonth(DateTime m) => DateTime(m.year, m.month + 1);

final monthTransactionsProvider = StreamProvider<List<TxWithCategory>>((ref) {
  final db = ref.watch(databaseProvider);
  final month = ref.watch(selectedMonthProvider);
  return db.watchTransactions(month, _nextMonth(month));
});

final expenseByCategoryProvider = StreamProvider<List<CategoryTotal>>((ref) {
  final db = ref.watch(databaseProvider);
  final month = ref.watch(selectedMonthProvider);
  return db.watchExpenseByCategory(month, _nextMonth(month));
});

class MonthSummary {
  const MonthSummary({required this.income, required this.expense});
  final int income;
  final int expense;
  int get balance => income - expense;

  factory MonthSummary.from(List<TxWithCategory> items) {
    var income = 0, expense = 0;
    for (final i in items) {
      if (i.tx.type == TxType.income) {
        income += i.tx.amount;
      } else {
        expense += i.tx.amount;
      }
    }
    return MonthSummary(income: income, expense: expense);
  }
}

final monthSummaryProvider = Provider<AsyncValue<MonthSummary>>((ref) {
  return ref.watch(monthTransactionsProvider).whenData(MonthSummary.from);
});

class MonthTotals {
  const MonthTotals(this.month, this.income, this.expense);
  final DateTime month;
  final int income;
  final int expense;
}

/// Total masuk/keluar 6 bulan terakhir (sampai bulan yang dipilih) untuk layar Statistik.
final lastSixMonthsProvider = StreamProvider<List<MonthTotals>>((ref) {
  final db = ref.watch(databaseProvider);
  final month = ref.watch(selectedMonthProvider);
  final start = DateTime(month.year, month.month - 5);
  return db.watchTransactions(start, _nextMonth(month)).map((items) {
    final buckets =
        List.generate(6, (i) => DateTime(start.year, start.month + i));
    return buckets.map((m) {
      var income = 0, expense = 0;
      for (final i in items) {
        final d = i.tx.date;
        if (d.year != m.year || d.month != m.month) continue;
        if (i.tx.type == TxType.income) {
          income += i.tx.amount;
        } else {
          expense += i.tx.amount;
        }
      }
      return MonthTotals(m, income, expense);
    }).toList();
  });
});

final categoriesProvider =
    StreamProvider.family<List<CategoryEntry>, TxType>((ref, type) {
  return ref.watch(databaseProvider).watchCategories(type);
});
