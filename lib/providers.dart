import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/budget.dart';
import 'core/period.dart';
import 'core/settings.dart';
import 'data/database.dart';

export 'core/period.dart';
export 'core/settings.dart';

final databaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});

final navIndexProvider = StateProvider<int>((ref) => 0);

final selectedMonthProvider = StateProvider<DateTime>((ref) {
  return periodOf(DateTime.now(), ref.watch(monthStartDayProvider));
});

final selectedRangeProvider = Provider<(DateTime, DateTime)>((ref) {
  final month = ref.watch(selectedMonthProvider);
  final startDay = ref.watch(monthStartDayProvider);
  return (periodStart(month, startDay), periodEnd(month, startDay));
});

final monthTransactionsProvider = StreamProvider<List<TxWithCategory>>((ref) {
  final db = ref.watch(databaseProvider);
  final (start, end) = ref.watch(selectedRangeProvider);
  return db.watchTransactions(start, end);
});

final expenseByCategoryProvider = StreamProvider<List<CategoryTotal>>((ref) {
  final db = ref.watch(databaseProvider);
  final (start, end) = ref.watch(selectedRangeProvider);
  return db.watchExpenseByCategory(start, end);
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

final lastSixMonthsProvider = StreamProvider<List<MonthTotals>>((ref) {
  final db = ref.watch(databaseProvider);
  final month = ref.watch(selectedMonthProvider);
  final startDay = ref.watch(monthStartDayProvider);
  final first = DateTime(month.year, month.month - 5);
  return db
      .watchTransactions(
          periodStart(first, startDay), periodEnd(month, startDay))
      .map((items) {
    final buckets =
        List.generate(6, (i) => DateTime(first.year, first.month + i));
    return buckets.map((m) {
      var income = 0, expense = 0;
      for (final i in items) {
        if (periodOf(i.tx.date, startDay) != m) continue;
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

final budgetsProvider = StreamProvider<List<BudgetEntry>>((ref) {
  return ref.watch(databaseProvider).watchBudgets();
});

final budgetStatusProvider = Provider<AsyncValue<List<BudgetStatus>>>((ref) {
  final budgets = ref.watch(budgetsProvider);
  final categories = ref.watch(categoriesProvider(TxType.expense));
  final totals = ref.watch(expenseByCategoryProvider);
  for (final v in [budgets, categories, totals]) {
    if (v.hasError) return AsyncValue.error(v.error!, v.stackTrace!);
  }
  if ([budgets, categories, totals].any((v) => v.isLoading || !v.hasValue)) {
    return const AsyncValue.loading();
  }
  return AsyncValue.data(buildBudgetStatuses(
    budgets: budgets.value!,
    expenseCategories: categories.value!,
    totals: totals.value!,
  ));
});

final recurringProvider = StreamProvider<List<RecurringWithCategory>>((ref) {
  return ref.watch(databaseProvider).watchRecurring();
});

final categoryCountProvider = StreamProvider<int>(
    (ref) => ref.watch(databaseProvider).watchCategoryCount());

final recordingSinceProvider = StreamProvider<DateTime>((ref) {
  final firstUse =
      ref.watch(settingsProvider.select((s) => s.firstUse)) ?? DateTime.now();
  return ref.watch(databaseProvider).watchFirstTransactionDate().map(
      (first) => first != null && first.isBefore(firstUse) ? first : firstUse);
});
