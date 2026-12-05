import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../data/database.dart';
import '../providers.dart';

/// Kartu putih dengan garis tipis — dipakai di hampir semua layar.
/// Jarak bawah daftar di layar tab agar item terakhir tidak tertutup
/// tombol + (FAB centerDocked menjorok ±28 px di atas navigasi bawah).
const double kTabListBottomPadding = 88;

class AppCard extends StatelessWidget {
  const AppCard(
      {super.key,
      required this.child,
      this.padding = const EdgeInsets.all(18),
      this.radius = 20});

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: AppColors.border),
      ),
      child: child,
    );
  }
}

/// Kotak inisial kategori, misalnya "MA" dengan latar warna kategori yang lembut.
class CategoryBadge extends StatelessWidget {
  const CategoryBadge(
      {super.key, required this.name, required this.color, this.size = 40});

  final String name;
  final int color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = Color(color);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        initials(name),
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: Color.lerp(c, Colors.black, 0.4),
        ),
      ),
    );
  }
}

/// Baris satu transaksi.
class TransactionTile extends StatelessWidget {
  const TransactionTile(
      {super.key, required this.item, this.subtitle, this.onTap});

  final TxWithCategory item;
  final String? subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tx = item.tx;
    final isIncome = tx.type == TxType.income;
    final title = (tx.note == null || tx.note!.trim().isEmpty)
        ? item.category.name
        : tx.note!;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            CategoryBadge(name: item.category.name, color: item.category.color),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 14, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 2),
                  Text(subtitle ?? item.category.name,
                      style: const TextStyle(
                          fontSize: 12, color: AppColors.textMuted)),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '${isIncome ? '+' : '−'} ${formatRupiah(tx.amount)}',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: isIncome ? AppColors.income : AppColors.expense,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// ◀ Desember 2026 ▶
class MonthSwitcher extends ConsumerWidget {
  const MonthSwitcher({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final month = ref.watch(selectedMonthProvider);
    final now = DateTime.now();
    final isCurrent = month.year == now.year && month.month == now.month;
    void shift(int delta) => ref.read(selectedMonthProvider.notifier).state =
        DateTime(month.year, month.month + delta);

    return AppCard(
      padding: const EdgeInsets.all(4),
      radius: 14,
      child: Row(
        children: [
          IconButton(
            tooltip: 'Bulan sebelumnya',
            onPressed: () => shift(-1),
            icon: const Icon(Icons.chevron_left, color: AppColors.textMuted),
          ),
          Expanded(
            child: Text(formatMonth(month),
                textAlign: TextAlign.center,
                style:
                    const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
          ),
          IconButton(
            tooltip: 'Bulan berikutnya',
            onPressed: isCurrent ? null : () => shift(1),
            icon: const Icon(Icons.chevron_right, color: AppColors.textMuted),
          ),
        ],
      ),
    );
  }
}

/// Toggle dua pilihan berbentuk pil (Pemasukan / Pengeluaran).
class TypeToggle extends StatelessWidget {
  const TypeToggle(
      {super.key, required this.value, required this.onChanged, this.labels});

  final TxType value;
  final ValueChanged<TxType> onChanged;

  /// Label untuk [income, expense].
  final List<String>? labels;

  @override
  Widget build(BuildContext context) {
    final names = labels ?? const ['Pemasukan', 'Pengeluaran'];
    Widget option(TxType type, String label) {
      final selected = value == type;
      final activeColor =
          type == TxType.income ? AppColors.income : AppColors.expense;
      return Expanded(
        child: GestureDetector(
          onTap: () => onChanged(type),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: selected ? AppColors.surface : Colors.transparent,
              borderRadius: BorderRadius.circular(11),
              boxShadow: selected
                  ? [
                      BoxShadow(
                          color: AppColors.text.withValues(alpha: 0.08),
                          blurRadius: 3,
                          offset: const Offset(0, 1))
                    ]
                  : null,
            ),
            child: Text(label,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: selected ? activeColor : AppColors.textMuted,
                )),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
          color: AppColors.toggleTrack,
          borderRadius: BorderRadius.circular(14)),
      child: Row(children: [
        option(TxType.income, names[0]),
        const SizedBox(width: 6),
        option(TxType.expense, names[1]),
      ]),
    );
  }
}

class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Text(
        text.toUpperCase(),
        style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: AppColors.textMuted,
            letterSpacing: 0.5),
      );
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.message});
  final String message;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Text(message,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 13, color: AppColors.textMuted)),
      );
}
