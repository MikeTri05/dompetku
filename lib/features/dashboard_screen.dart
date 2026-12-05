import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/budget.dart';
import '../core/format.dart';
import '../core/theme.dart';
import '../data/database.dart';
import '../providers.dart';
import '../widgets/common.dart';
import 'add_transaction_screen.dart';
import 'budgets_screen.dart';

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summary = ref.watch(monthSummaryProvider);
    final byCategory = ref.watch(expenseByCategoryProvider);
    final transactions = ref.watch(monthTransactionsProvider);
    final budgets = ref.watch(budgetStatusProvider);
    final month = ref.watch(selectedMonthProvider);
    final periodLabel =
        isCurrentMonth(month) ? 'bulan ini' : formatMonth(month);

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, kTabListBottomPadding),
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('DompetKu',
                        style: TextStyle(
                            fontSize: 13, color: AppColors.textMuted)),
                    const SizedBox(height: 2),
                    Text('Ringkasan $periodLabel',
                        style: const TextStyle(
                            fontSize: 20, fontWeight: FontWeight.w700)),
                  ],
                ),
              ),
              IconButton.outlined(
                tooltip: 'Pengaturan',
                style: IconButton.styleFrom(
                  backgroundColor: AppColors.surface,
                  side: const BorderSide(color: AppColors.border),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                ),
                onPressed: () => ref.read(navIndexProvider.notifier).state = 3,
                icon: const Icon(Icons.settings_outlined,
                    color: AppColors.text, size: 20),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const MonthSwitcher(),
          const SizedBox(height: 16),
          _BalanceCard(
              summary: summary.valueOrNull ??
                  const MonthSummary(income: 0, expense: 0)),
          const SizedBox(height: 16),
          _CategoryCard(totals: byCategory.valueOrNull ?? const []),
          const SizedBox(height: 16),
          if (budgets.valueOrNull case final list?) ...[
            _BudgetCard(statuses: list),
            const SizedBox(height: 16),
          ],
          Row(
            children: [
              const Expanded(
                child: Text('Transaksi terakhir',
                    style:
                        TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
              ),
              TextButton(
                onPressed: () => ref.read(navIndexProvider.notifier).state = 1,
                child: const Text('Lihat semua'),
              ),
            ],
          ),
          transactions.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => EmptyState(message: 'Gagal memuat data: $e'),
            data: (items) {
              if (items.isEmpty) {
                return AppCard(
                  child: EmptyState(
                      message:
                          'Belum ada transaksi di $periodLabel.\nTekan + untuk mencatat yang pertama.'),
                );
              }
              final recent = items.take(5).toList();
              return AppCard(
                padding: EdgeInsets.zero,
                radius: 16,
                child: Column(
                  children: [
                    for (var i = 0; i < recent.length; i++) ...[
                      if (i > 0)
                        const Divider(height: 1, color: AppColors.divider),
                      TransactionTile(
                        item: recent[i],
                        subtitle:
                            '${recent[i].category.name} · ${dayLabel(recent[i].tx.date).split(' · ').first}',
                        onTap: () =>
                            Navigator.of(context).push(MaterialPageRoute(
                          builder: (_) =>
                              AddTransactionScreen(existing: recent[i]),
                        )),
                      ),
                    ],
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _BalanceCard extends StatelessWidget {
  const _BalanceCard({required this.summary});
  final MonthSummary summary;

  @override
  Widget build(BuildContext context) {
    const labelStyle = TextStyle(fontSize: 12, color: Color(0xDDFFFFFF));
    Widget pill(String label, int value) => Expanded(
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: labelStyle),
                const SizedBox(height: 4),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(formatRupiah(value),
                      style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: Colors.white)),
                ),
              ],
            ),
          ),
        );

    final deficit = summary.balance < 0;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
          color: deficit ? AppColors.expense : AppColors.primary,
          borderRadius: BorderRadius.circular(20)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Text(deficit ? 'Defisit' : 'Saldo bersih',
                style: const TextStyle(fontSize: 13, color: Color(0xDDFFFFFF))),
            if (deficit) ...[
              const SizedBox(width: 8),
              // Badge mengisi sisa lebar (rata kanan) dan memotong teks bila
              // ruang tidak cukup, mis. HP kecil dengan ukuran huruf besar.
              Flexible(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.warning_amber_rounded,
                          size: 14, color: Colors.white),
                      SizedBox(width: 4),
                      Flexible(
                        child: Text('Pengeluaran > pemasukan',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style:
                                TextStyle(fontSize: 11, color: Colors.white)),
                      ),
                    ]),
                  ),
                ),
              ),
            ],
          ]),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              '${summary.balance < 0 ? '− ' : ''}${formatRupiah(summary.balance.abs())}',
              style: const TextStyle(
                  fontSize: 30,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                  letterSpacing: -0.5),
            ),
          ),
          const SizedBox(height: 16),
          Row(children: [
            pill('↓ Pemasukan', summary.income),
            const SizedBox(width: 10),
            pill('↑ Pengeluaran', summary.expense),
          ]),
        ],
      ),
    );
  }
}

class _CategoryCard extends StatelessWidget {
  const _CategoryCard({required this.totals});
  final List<CategoryTotal> totals;

  @override
  Widget build(BuildContext context) {
    final sum = totals.fold<int>(0, (a, b) => a + b.total);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Pengeluaran per kategori',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
          const SizedBox(height: 14),
          if (sum == 0)
            const EmptyState(message: 'Grafik muncul setelah ada pengeluaran.')
          else
            Row(
              children: [
                SizedBox(
                  width: 120,
                  height: 120,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      PieChart(PieChartData(
                        centerSpaceRadius: 42,
                        sectionsSpace: 2,
                        startDegreeOffset: -90,
                        sections: [
                          for (final t in totals)
                            PieChartSectionData(
                                value: t.total.toDouble(),
                                color: Color(t.color),
                                radius: 16,
                                showTitle: false),
                        ],
                      )),
                      Column(mainAxisSize: MainAxisSize.min, children: [
                        const Text('Total',
                            style: TextStyle(
                                fontSize: 11, color: AppColors.textMuted)),
                        Text(formatCompact(sum),
                            style: const TextStyle(
                                fontSize: 13, fontWeight: FontWeight.w700)),
                      ]),
                    ],
                  ),
                ),
                const SizedBox(width: 18),
                Expanded(
                  child: Column(
                    children: [
                      for (final t in totals.take(5))
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(children: [
                            Container(
                              width: 10,
                              height: 10,
                              decoration: BoxDecoration(
                                  color: Color(t.color),
                                  borderRadius: BorderRadius.circular(3)),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(t.name,
                                  style: const TextStyle(fontSize: 13),
                                  overflow: TextOverflow.ellipsis),
                            ),
                            Text('${(t.total * 100 / sum).round()}%',
                                style: const TextStyle(
                                    fontSize: 13, fontWeight: FontWeight.w600)),
                          ]),
                        ),
                    ],
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

/// Ringkasan anggaran: maksimal 3 yang paling terpakai.
class _BudgetCard extends StatelessWidget {
  const _BudgetCard({required this.statuses});
  final List<BudgetStatus> statuses;

  static const _maxShown = 3;

  void _open(BuildContext context) => Navigator.of(context)
      .push(MaterialPageRoute(builder: (_) => const BudgetsScreen()));

  @override
  Widget build(BuildContext context) {
    if (statuses.isEmpty) {
      return AppCard(
        padding: const EdgeInsets.fromLTRB(18, 14, 8, 14),
        child: Row(children: [
          const Icon(Icons.savings_outlined, color: AppColors.primary),
          const SizedBox(width: 12),
          const Expanded(
            child: Text('Batasi pengeluaran dengan anggaran bulanan',
                style: TextStyle(fontSize: 13, color: AppColors.textMuted)),
          ),
          TextButton(
              onPressed: () => _open(context), child: const Text('Atur')),
        ]),
      );
    }
    final shown = statuses.take(_maxShown).toList();
    final hidden = statuses.length - shown.length;
    return AppCard(
      padding: const EdgeInsets.fromLTRB(18, 10, 8, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            const Expanded(
              child: Text('Anggaran',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
            ),
            TextButton(
                onPressed: () => _open(context), child: const Text('Kelola')),
          ]),
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: Column(children: [
              for (final s in shown)
                BudgetStatusTile(status: s, onTap: () => _open(context)),
            ]),
          ),
          if (hidden > 0)
            Padding(
              padding: const EdgeInsets.only(top: 2, bottom: 4),
              child: Text('+$hidden anggaran lainnya',
                  style: const TextStyle(
                      fontSize: 12, color: AppColors.textMuted)),
            ),
        ],
      ),
    );
  }
}
