import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/budget.dart';
import '../core/format.dart';
import '../core/theme.dart';
import '../data/database.dart';
import '../providers.dart';
import '../widgets/common.dart';

/// Kelola anggaran bulanan per kategori pengeluaran.
class BudgetsScreen extends ConsumerWidget {
  const BudgetsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final categories = ref.watch(categoriesProvider(TxType.expense));
    final statuses = ref.watch(budgetStatusProvider);
    final month = ref.watch(selectedMonthProvider);
    final income = ref.watch(monthSummaryProvider).valueOrNull?.income ?? 0;

    return Scaffold(
      appBar: AppBar(title: const Text('Anggaran bulanan')),
      body: SafeArea(
        child: switch ((categories, statuses)) {
          (AsyncValue(:final error?), _) ||
          (_, AsyncValue(:final error?)) =>
            EmptyState(message: 'Gagal memuat data: $error'),
          (AsyncData(value: final cats), AsyncData(value: final list)) => _Body(
              categories: cats, statuses: list, month: month, income: income),
          _ => const Center(child: CircularProgressIndicator()),
        },
      ),
    );
  }
}

class _Body extends ConsumerWidget {
  const _Body(
      {required this.categories,
      required this.statuses,
      required this.month,
      required this.income});
  final List<CategoryEntry> categories;
  final List<BudgetStatus> statuses;
  final DateTime month;
  final int income;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final byId = {for (final s in statuses) s.category.id: s};
    final unbudgeted =
        categories.where((c) => !byId.containsKey(c.id)).toList();
    final totalLimit = statuses.fold<int>(0, (a, s) => a + s.limit);
    final totalSpent = statuses.fold<int>(0, (a, s) => a + s.spent);

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
      children: [
        const MonthSwitcher(),
        const SizedBox(height: 14),
        if (statuses.isNotEmpty) ...[
          _SummaryCard(limit: totalLimit, spent: totalSpent, month: month),
          if (budgetOverIncome(totalBudget: totalLimit, income: income)
              case final over?) ...[
            const SizedBox(height: 10),
            _OverIncomeNotice(
                totalBudget: totalLimit, income: income, over: over),
          ],
          const SizedBox(height: 16),
          const SectionLabel('Sudah diatur'),
          const SizedBox(height: 8),
          AppCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            radius: 16,
            child: Column(children: [
              for (var i = 0; i < statuses.length; i++) ...[
                if (i > 0) Divider(height: 1, color: AppColors.divider),
                BudgetStatusTile(
                  status: statuses[i],
                  onTap: () => showBudgetEditor(context, ref,
                      category: statuses[i].category,
                      current: statuses[i].limit),
                ),
              ],
            ]),
          ),
          const SizedBox(height: 16),
        ] else ...[
          const AppCard(
            child: EmptyState(
                message:
                    'Belum ada anggaran.\nPilih kategori di bawah untuk mengatur batas pengeluaran bulanan.'),
          ),
          const SizedBox(height: 16),
        ],
        if (unbudgeted.isNotEmpty) ...[
          const SectionLabel('Belum diatur'),
          const SizedBox(height: 8),
          AppCard(
            padding: EdgeInsets.zero,
            radius: 16,
            child: Column(children: [
              for (var i = 0; i < unbudgeted.length; i++) ...[
                if (i > 0) Divider(height: 1, color: AppColors.divider),
                ListTile(
                  leading: CategoryBadge(
                      name: unbudgeted[i].name,
                      color: unbudgeted[i].color,
                      size: 32),
                  title: Text(unbudgeted[i].name,
                      style: const TextStyle(
                          fontSize: 14, fontWeight: FontWeight.w600)),
                  trailing: Text('+ Atur',
                      style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppColors.primary)),
                  onTap: () =>
                      showBudgetEditor(context, ref, category: unbudgeted[i]),
                ),
              ],
            ]),
          ),
        ],
        const SizedBox(height: 16),
        Text(
          'Anggaran berlaku sama untuk setiap bulan. '
          'Peringatan muncul saat pemakaian mencapai $kBudgetWarningPercent% dan 100%.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12, color: AppColors.textMuted),
        ),
      ],
    );
  }
}

class _SummaryCard extends ConsumerWidget {
  const _SummaryCard(
      {required this.limit, required this.spent, required this.month});
  final int limit;
  final int spent;
  final DateTime month;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final level = budgetLevel(spent, limit);
    final remaining = limit - spent;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
              'Total anggaran · ${isCurrentMonth(month, startDay: ref.watch(monthStartDayProvider)) ? 'bulan ini' : formatMonth(month)}',
              style: TextStyle(fontSize: 13, color: AppColors.textMuted)),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text('${formatRupiah(spent)} / ${formatRupiah(limit)}',
                style:
                    const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
          ),
          const SizedBox(height: 10),
          BudgetProgressBar(spent: spent, limit: limit),
          const SizedBox(height: 8),
          Text(
            remaining >= 0
                ? 'Sisa ${formatRupiah(remaining)}'
                : 'Lewat ${formatRupiah(-remaining)}',
            style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: level == BudgetLevel.over
                    ? AppColors.expense
                    : AppColors.textMuted),
          ),
        ],
      ),
    );
  }
}

/// Bottom sheet atur/ubah/hapus anggaran satu kategori.
Future<void> showBudgetEditor(
  BuildContext context,
  WidgetRef ref, {
  required CategoryEntry category,
  int? current,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (_) => _BudgetEditor(category: category, current: current),
  );
}

class _BudgetEditor extends ConsumerStatefulWidget {
  const _BudgetEditor({required this.category, this.current});
  final CategoryEntry category;
  final int? current;

  @override
  ConsumerState<_BudgetEditor> createState() => _BudgetEditorState();
}

class _BudgetEditorState extends ConsumerState<_BudgetEditor> {
  late final TextEditingController _amount = TextEditingController(
      text: RupiahInputFormatter.format(widget.current ?? 0));
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = 'Gagal menyimpan: $e';
        });
      }
      return;
    }
    if (mounted) Navigator.of(context).pop();
  }

  void _save() {
    final value = RupiahInputFormatter.parse(_amount.text);
    if (value <= 0) {
      setState(() => _error = 'Isi nominal anggaran');
      return;
    }
    final db = ref.read(databaseProvider);
    _run(() => db.setBudget(widget.category.id, value));
  }

  void _remove() {
    final db = ref.read(databaseProvider);
    _run(() => db.removeBudget(widget.category.id));
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.category;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
          20, 20, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            CategoryBadge(name: c.name, color: c.color, size: 36),
            const SizedBox(width: 12),
            Expanded(
              child: Text('Anggaran ${c.name}',
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 18, fontWeight: FontWeight.w700)),
            ),
          ]),
          const SizedBox(height: 16),
          TextField(
            controller: _amount,
            autofocus: true,
            keyboardType: TextInputType.number,
            inputFormatters: [RupiahInputFormatter()],
            decoration: InputDecoration(
              labelText: 'Batas per bulan',
              prefixText: 'Rp ',
              errorText: _error,
            ),
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
            onSubmitted: (_) => _save(),
          ),
          const SizedBox(height: 20),
          FilledButton(
              onPressed: _busy ? null : _save,
              child: const Text('Simpan anggaran')),
          if (widget.current != null) ...[
            const SizedBox(height: 8),
            TextButton(
              onPressed: _busy ? null : _remove,
              style: TextButton.styleFrom(foregroundColor: AppColors.expense),
              child: const Text('Hapus anggaran'),
            ),
          ],
        ],
      ),
    );
  }
}

/// Peringatan: rencana anggaran lebih besar dari pemasukan bulan ini.
class _OverIncomeNotice extends StatelessWidget {
  const _OverIncomeNotice(
      {required this.totalBudget, required this.income, required this.over});
  final int totalBudget;
  final int income;
  final int over;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.warningSoft,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.warningBorder),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(Icons.warning_amber_rounded, color: AppColors.warning, size: 20),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            'Total anggaran ${formatRupiah(totalBudget)} melebihi pemasukan '
            '${formatRupiah(income)} (lebih ${formatRupiah(over)}). '
            'Kurangi anggaran atau catat pemasukan lain.',
            style:
                TextStyle(fontSize: 12.5, color: AppColors.text, height: 1.35),
          ),
        ),
      ]),
    );
  }
}
