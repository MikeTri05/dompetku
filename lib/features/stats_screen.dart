import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../data/database.dart';
import '../providers.dart';
import '../widgets/common.dart';

class StatsScreen extends ConsumerWidget {
  const StatsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final months =
        ref.watch(lastSixMonthsProvider).valueOrNull ?? const <MonthTotals>[];
    final byCategory = ref.watch(expenseByCategoryProvider).valueOrNull ??
        const <CategoryTotal>[];

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, kTabListBottomPadding),
        children: [
          const Text('Statistik',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
          const SizedBox(height: 14),
          const MonthSwitcher(),
          const SizedBox(height: 14),
          if (months.length == 6)
            _Insight(current: months[5], previous: months[4]),
          const SizedBox(height: 14),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(children: [
                  Expanded(
                    child: Text('Masuk vs keluar',
                        style: TextStyle(
                            fontSize: 15, fontWeight: FontWeight.w600)),
                  ),
                  _Legend(color: AppColors.incomeBar, label: 'Masuk'),
                  SizedBox(width: 12),
                  _Legend(color: AppColors.expense, label: 'Keluar'),
                ]),
                const SizedBox(height: 16),
                SizedBox(height: 180, child: _MonthlyBarChart(months: months)),
              ],
            ),
          ),
          const SizedBox(height: 14),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Pengeluaran per kategori',
                    style:
                        TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                const SizedBox(height: 14),
                if (byCategory.isEmpty)
                  const EmptyState(
                      message: 'Belum ada pengeluaran di bulan ini.')
                else
                  ..._categoryBars(byCategory),
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _categoryBars(List<CategoryTotal> totals) {
    final sum = totals.fold<int>(0, (a, b) => a + b.total);
    return [
      for (final t in totals)
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Expanded(
                    child: Text(t.name,
                        style: const TextStyle(
                            fontSize: 13, fontWeight: FontWeight.w600))),
                Text(formatRupiah(t.total),
                    style: const TextStyle(
                        fontSize: 13, color: AppColors.textMuted)),
              ]),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: LinearProgressIndicator(
                  value: t.total / sum,
                  minHeight: 8,
                  backgroundColor: AppColors.divider,
                  color: Color(t.color),
                ),
              ),
            ],
          ),
        ),
    ];
  }
}

class _Insight extends StatelessWidget {
  const _Insight({required this.current, required this.previous});
  final MonthTotals current;
  final MonthTotals previous;

  @override
  Widget build(BuildContext context) {
    final monthName = DateFormat('MMMM', 'id_ID').format(current.month);
    final prevName = DateFormat('MMMM', 'id_ID').format(previous.month);

    String message;
    IconData icon;
    if (previous.expense == 0) {
      message = 'Belum ada data pengeluaran $prevName untuk dibandingkan.';
      icon = Icons.info_outline;
    } else {
      final change =
          (current.expense - previous.expense) * 100 / previous.expense;
      final pct = change.abs().round();
      if (pct == 0) {
        message = 'Pengeluaran $monthName hampir sama dengan $prevName.';
        icon = Icons.trending_flat;
      } else if (change < 0) {
        message =
            'Pengeluaran $monthName $pct% lebih rendah dari $prevName. Pertahankan!';
        icon = Icons.trending_down;
      } else {
        message = 'Pengeluaran $monthName $pct% lebih tinggi dari $prevName.';
        icon = Icons.trending_up;
      }
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
          color: AppColors.primarySoft,
          borderRadius: BorderRadius.circular(16)),
      child: Row(children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
              color: Colors.white, borderRadius: BorderRadius.circular(10)),
          child: Icon(icon, color: AppColors.primary, size: 18),
        ),
        const SizedBox(width: 12),
        Expanded(
            child: Text(message,
                style: const TextStyle(fontSize: 13, height: 1.45))),
      ]),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend({required this.color, required this.label});
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) =>
      Row(mainAxisSize: MainAxisSize.min, children: [
        Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
                color: color, borderRadius: BorderRadius.circular(3))),
        const SizedBox(width: 5),
        Text(label,
            style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
      ]);
}

class _MonthlyBarChart extends StatelessWidget {
  const _MonthlyBarChart({required this.months});
  final List<MonthTotals> months;

  @override
  Widget build(BuildContext context) {
    if (months.isEmpty) return const SizedBox.shrink();
    final peak = months.fold<int>(
        0, (a, m) => math.max(a, math.max(m.income, m.expense)));
    final maxY = peak == 0 ? 1.0 : peak * 1.15;

    return BarChart(BarChartData(
      maxY: maxY,
      alignment: BarChartAlignment.spaceAround,
      borderData: FlBorderData(show: false),
      gridData: FlGridData(
        drawVerticalLine: false,
        horizontalInterval: maxY / 3,
        getDrawingHorizontalLine: (_) =>
            FlLine(color: AppColors.divider, strokeWidth: 1),
      ),
      barTouchData: BarTouchData(
        touchTooltipData: BarTouchTooltipData(
          getTooltipColor: (_) => AppColors.text,
          getTooltipItem: (group, groupIndex, rod, rodIndex) => BarTooltipItem(
            formatCompact(rod.toY.round()),
            const TextStyle(
                color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600),
          ),
        ),
      ),
      titlesData: FlTitlesData(
        leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
        rightTitles:
            const AxisTitles(sideTitles: SideTitles(showTitles: false)),
        topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
        bottomTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            reservedSize: 26,
            getTitlesWidget: (value, meta) {
              final i = value.toInt();
              if (i < 0 || i >= months.length) return const SizedBox.shrink();
              final isLast = i == months.length - 1;
              return Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  DateFormat('MMM', 'id_ID').format(months[i].month),
                  style: TextStyle(
                    fontSize: 11,
                    color: isLast ? AppColors.text : AppColors.textMuted,
                    fontWeight: isLast ? FontWeight.w700 : FontWeight.w400,
                  ),
                ),
              );
            },
          ),
        ),
      ),
      barGroups: [
        for (var i = 0; i < months.length; i++)
          BarChartGroupData(x: i, barsSpace: 4, barRods: [
            BarChartRodData(
              toY: months[i].income.toDouble(),
              color: AppColors.incomeBar,
              width: 14,
              borderRadius: BorderRadius.circular(4),
            ),
            BarChartRodData(
              toY: months[i].expense.toDouble(),
              color: AppColors.expense,
              width: 14,
              borderRadius: BorderRadius.circular(4),
            ),
          ]),
      ],
    ));
  }
}
