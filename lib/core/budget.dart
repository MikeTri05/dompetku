import '../data/database.dart';
import 'format.dart';
import 'period.dart';

enum BudgetLevel {
  safe,

  warning,

  over,
}

const kBudgetWarningPercent = 80;

BudgetLevel budgetLevel(int spent, int limit) {
  if (limit <= 0) return BudgetLevel.safe;
  if (spent >= limit) return BudgetLevel.over;
  if (spent * 100 >= limit * kBudgetWarningPercent) return BudgetLevel.warning;
  return BudgetLevel.safe;
}

class BudgetStatus {
  const BudgetStatus(
      {required this.category, required this.limit, required this.spent});

  final CategoryEntry category;
  final int limit;
  final int spent;

  double get ratio => limit <= 0 ? 0 : spent / limit;

  int get remaining => limit - spent;

  int get percent => limit <= 0 ? 0 : spent * 100 ~/ limit;

  BudgetLevel get level => budgetLevel(spent, limit);
}

List<BudgetStatus> buildBudgetStatuses({
  required List<BudgetEntry> budgets,
  required List<CategoryEntry> expenseCategories,
  required List<CategoryTotal> totals,
}) {
  final byId = {for (final c in expenseCategories) c.id: c};
  final spentById = {for (final t in totals) t.id: t.total};
  final result = <BudgetStatus>[
    for (final b in budgets)
      if (byId[b.categoryId] != null)
        BudgetStatus(
          category: byId[b.categoryId]!,
          limit: b.amount,
          spent: spentById[b.categoryId] ?? 0,
        ),
  ];
  result.sort((a, b) {
    final c = b.ratio.compareTo(a.ratio);
    return c != 0 ? c : a.category.id.compareTo(b.category.id);
  });
  return result;
}

String? budgetCrossingMessage({
  required String categoryName,
  required int limit,
  required int spentBefore,
  required int spentAfter,
}) {
  final before = budgetLevel(spentBefore, limit);
  final after = budgetLevel(spentAfter, limit);
  if (after.index <= before.index) return null;
  switch (after) {
    case BudgetLevel.over:
      return spentAfter == limit
          ? 'Anggaran $categoryName bulan ini sudah habis'
          : 'Anggaran $categoryName terlampaui ${formatRupiah(spentAfter - limit)}';
    case BudgetLevel.warning:
      final percent = spentAfter * 100 ~/ limit;
      return 'Anggaran $categoryName sudah terpakai $percent% · '
          'sisa ${formatRupiah(limit - spentAfter)}';
    case BudgetLevel.safe:
      return null;
  }
}

int balanceContribution(
    {required TxType type,
    required int amount,
    required DateTime date,
    required DateTime month,
    int startDay = 1}) {
  if (periodOf(date, startDay) != DateTime(month.year, month.month)) return 0;
  return type == TxType.income ? amount : -amount;
}

String? deficitCrossingMessage(
    {required int balanceBefore, required int balanceAfter}) {
  if (balanceBefore < 0 || balanceAfter >= 0) return null;
  return 'Pengeluaran bulan ini melebihi pemasukan · saldo −${formatRupiah(-balanceAfter)}';
}

int? budgetOverIncome({required int totalBudget, required int income}) {
  if (income <= 0 || totalBudget <= income) return null;
  return totalBudget - income;
}
