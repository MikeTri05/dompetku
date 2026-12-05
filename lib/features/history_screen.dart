import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../data/database.dart';
import '../providers.dart';
import '../widgets/common.dart';
import 'add_transaction_screen.dart';

enum _Filter { all, income, expense }

class HistoryScreen extends ConsumerStatefulWidget {
  const HistoryScreen({super.key});

  @override
  ConsumerState<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends ConsumerState<HistoryScreen> {
  _Filter _filter = _Filter.all;

  /// Id yang baru digeser: langsung disembunyikan agar Dismissible tidak
  /// menunggu stream database (menghindari error "dismissed widget still in tree").
  final Set<int> _hidden = {};

  Future<void> _delete(TxWithCategory item) async {
    final db = ref.read(databaseProvider);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _hidden.add(item.tx.id));
    await db.deleteTransaction(item.tx.id);
    messenger
      ..clearSnackBars()
      ..showSnackBar(SnackBar(
        content: const Text('Transaksi dihapus'),
        action: SnackBarAction(
          label: 'Urungkan',
          onPressed: () async {
            try {
              await db.restoreTransaction(item.tx);
            } catch (_) {
              // Mis. kategorinya sudah dihapus selama snackbar tampil (FK gagal).
              messenger.showSnackBar(const SnackBar(
                content: Text('Gagal memulihkan: kategorinya sudah dihapus'),
              ));
              return;
            }
            if (mounted) setState(() => _hidden.remove(item.tx.id));
          },
        ),
      ));
  }

  @override
  Widget build(BuildContext context) {
    final transactions = ref.watch(monthTransactionsProvider);

    return SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('Riwayat',
                    style:
                        TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                const SizedBox(height: 14),
                const MonthSwitcher(),
                const SizedBox(height: 12),
                Wrap(spacing: 8, children: [
                  _chip('Semua', _Filter.all),
                  _chip('Pemasukan', _Filter.income),
                  _chip('Pengeluaran', _Filter.expense),
                ]),
              ],
            ),
          ),
          Expanded(
            child: transactions.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => EmptyState(message: 'Gagal memuat data: $e'),
              data: (items) {
                final filtered = items
                    .where((i) => !_hidden.contains(i.tx.id))
                    .where((i) => switch (_filter) {
                          _Filter.all => true,
                          _Filter.income => i.tx.type == TxType.income,
                          _Filter.expense => i.tx.type == TxType.expense,
                        });
                final groups = <DateTime, List<TxWithCategory>>{};
                for (final i in filtered) {
                  groups.putIfAbsent(dateOnly(i.tx.date), () => []).add(i);
                }
                if (groups.isEmpty) {
                  return const EmptyState(
                      message: 'Tidak ada transaksi untuk filter ini.');
                }
                return ListView(
                  padding: const EdgeInsets.fromLTRB(
                      20, 8, 20, kTabListBottomPadding),
                  children: [
                    for (final entry in groups.entries) ...[
                      _DayHeader(day: entry.key, items: entry.value),
                      AppCard(
                        padding: EdgeInsets.zero,
                        radius: 16,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(16),
                          child: Column(children: [
                            for (var i = 0; i < entry.value.length; i++) ...[
                              if (i > 0)
                                const Divider(
                                    height: 1, color: AppColors.divider),
                              _SwipeTile(
                                item: entry.value[i],
                                onDelete: () => _delete(entry.value[i]),
                              ),
                            ],
                          ]),
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    const Text(
                        'Geser transaksi ke kiri untuk menghapus, ketuk untuk mengedit',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            fontSize: 12, color: AppColors.textMuted)),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _chip(String label, _Filter f) {
    final selected = _filter == f;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      showCheckmark: false,
      onSelected: (_) => setState(() => _filter = f),
      selectedColor: AppColors.primary,
      backgroundColor: AppColors.surface,
      side: BorderSide(color: selected ? AppColors.primary : AppColors.border),
      shape: const StadiumBorder(),
      labelStyle: TextStyle(
        fontSize: 13,
        fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
        color: selected ? Colors.white : AppColors.text,
      ),
    );
  }
}

class _DayHeader extends StatelessWidget {
  const _DayHeader({required this.day, required this.items});
  final DateTime day;
  final List<TxWithCategory> items;

  @override
  Widget build(BuildContext context) {
    final net = items.fold<int>(
        0,
        (a, i) =>
            a + (i.tx.type == TxType.income ? i.tx.amount : -i.tx.amount));
    const style = TextStyle(
        fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.textMuted);
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 14, 2, 8),
      child: Row(children: [
        Expanded(child: Text(dayLabel(day).toUpperCase(), style: style)),
        Text('${net >= 0 ? '+' : '−'} ${formatRupiah(net.abs())}',
            style: style),
      ]),
    );
  }
}

class _SwipeTile extends StatelessWidget {
  const _SwipeTile({required this.item, required this.onDelete});
  final TxWithCategory item;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return Dismissible(
      key: ValueKey(item.tx.id),
      direction: DismissDirection.endToStart,
      background: Container(
        color: AppColors.expense,
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        child: const Icon(Icons.delete_outline, color: Colors.white),
      ),
      onDismissed: (_) => onDelete(),
      child: TransactionTile(
        item: item,
        onTap: () => Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => AddTransactionScreen(existing: item),
        )),
      ),
    );
  }
}
