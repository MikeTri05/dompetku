import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/budget.dart';
import '../core/format.dart';
import '../core/theme.dart';
import '../data/database.dart';
import '../providers.dart';

/// Jarak bawah daftar di layar tab agar item terakhir tidak tertutup
/// tombol + (FAB centerDocked menjorok ±28 px di atas navigasi bawah).
const double kTabListBottomPadding = 88;

/// Kartu putih dengan garis tipis — dipakai di hampir semua layar.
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
    // Material (bukan kotak berwarna) agar efek sentuh ListTile di dalamnya
    // tetap terlihat.
    return Material(
      color: AppColors.surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(radius),
        side: BorderSide(color: AppColors.border),
      ),
      child: Padding(padding: padding, child: child),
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
          color: Color.lerp(
              c, AppColors.isDark ? Colors.white : Colors.black, 0.4),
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
                      style:
                          TextStyle(fontSize: 12, color: AppColors.textMuted)),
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
    final startDay = ref.watch(monthStartDayProvider);
    final isCurrent = isCurrentMonth(month, startDay: startDay);
    final range = periodRangeLabel(month, startDay);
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
            icon: Icon(Icons.chevron_left, color: AppColors.textMuted),
          ),
          Expanded(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(formatMonth(month),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      fontSize: 14, fontWeight: FontWeight.w600)),
              if (range != null)
                Text(range,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 11, color: AppColors.textMuted)),
            ]),
          ),
          IconButton(
            tooltip: 'Bulan berikutnya',
            onPressed: isCurrent ? null : () => shift(1),
            icon: Icon(Icons.chevron_right, color: AppColors.textMuted),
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
        style: TextStyle(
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
            style: TextStyle(fontSize: 13, color: AppColors.textMuted)),
      );
}

Color budgetLevelColor(BudgetLevel level) => switch (level) {
      BudgetLevel.safe => AppColors.primary,
      BudgetLevel.warning => AppColors.warning,
      BudgetLevel.over => AppColors.expense,
    };

/// Bar pemakaian anggaran; penuh (merah) bila terlampaui.
class BudgetProgressBar extends StatelessWidget {
  const BudgetProgressBar(
      {super.key, required this.spent, required this.limit});
  final int spent;
  final int limit;

  @override
  Widget build(BuildContext context) {
    final ratio = limit <= 0 ? 0.0 : spent / limit;
    return Semantics(
      label: 'Terpakai ${limit <= 0 ? 0 : spent * 100 ~/ limit} persen',
      child: ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: LinearProgressIndicator(
          value: ratio.clamp(0.0, 1.0),
          minHeight: 8,
          backgroundColor: AppColors.toggleTrack,
          color: budgetLevelColor(budgetLevel(spent, limit)),
        ),
      ),
    );
  }
}

/// Satu baris anggaran: badge, nama, "Rp x dari Rp y", bar, dan sisa.
class BudgetStatusTile extends StatelessWidget {
  const BudgetStatusTile({super.key, required this.status, this.onTap});
  final BudgetStatus status;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final s = status;
    final remainingText = switch (s.level) {
      BudgetLevel.over when s.remaining < 0 =>
        'Lewat ${formatRupiah(-s.remaining)}',
      BudgetLevel.over => 'Habis',
      _ => 'Sisa ${formatRupiah(s.remaining)}',
    };
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              CategoryBadge(
                  name: s.category.name, color: s.category.color, size: 32),
              const SizedBox(width: 10),
              Expanded(
                child: Text(s.category.name,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 14, fontWeight: FontWeight.w600)),
              ),
              Text('${s.percent}%',
                  style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: budgetLevelColor(s.level))),
            ]),
            const SizedBox(height: 8),
            BudgetProgressBar(spent: s.spent, limit: s.limit),
            const SizedBox(height: 6),
            Row(children: [
              Expanded(
                child: Text(
                    '${formatRupiah(s.spent)} dari ${formatRupiah(s.limit)}',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
              ),
              Text(remainingText,
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: s.level == BudgetLevel.over
                          ? AppColors.expense
                          : AppColors.textMuted)),
            ]),
          ],
        ),
      ),
    );
  }
}

/// Input nominal: hanya angka, tampil dengan pemisah ribuan ("1.500.000").
/// Posisi kursor dipertahankan saat mengedit di tengah angka.
class RupiahInputFormatter extends TextInputFormatter {
  RupiahInputFormatter({this.maxDigits = 12});
  final int maxDigits;

  static final _nonDigit = RegExp(r'[^0-9]');

  static String _group(String digits) {
    final b = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) b.write('.');
      b.write(digits[i]);
    }
    return b.toString();
  }

  /// Rupiah tanpa sen: buang bagian desimal ("1.500.000,00" -> "1.500.000").
  static String _dropDecimals(String text) {
    final comma = text.indexOf(',');
    return comma < 0 ? text : text.substring(0, comma);
  }

  /// "1.500.000" -> 1500000; kosong/tidak valid -> 0.
  static int parse(String text) =>
      int.tryParse(_dropDecimals(text).replaceAll(_nonDigit, '')) ?? 0;

  static String format(int value) => value <= 0 ? '' : _group('$value');

  @override
  TextEditingValue formatEditUpdate(
      TextEditingValue oldValue, TextEditingValue newValue) {
    var text = newValue.text;
    var caret = newValue.selection.isValid
        ? newValue.selection.extentOffset.clamp(0, text.length)
        : text.length;

    // Backspace tepat setelah titik: hapus angka sebelum titik itu,
    // bukan hanya titiknya (yang akan muncul lagi saat dikelompokkan).
    final old = oldValue.text;
    if (old.length - text.length == 1 &&
        newValue.selection.isCollapsed &&
        caret < old.length &&
        old[caret] == '.' &&
        old.substring(0, caret) + old.substring(caret + 1) == text &&
        caret > 0) {
      text = text.substring(0, caret - 1) + text.substring(caret);
      caret -= 1;
    }

    final comma = text.indexOf(',');
    if (comma >= 0) {
      text = text.substring(0, comma);
      if (caret > comma) caret = comma;
    }

    var digitsBeforeCaret =
        text.substring(0, caret).replaceAll(_nonDigit, '').length;
    var digits = text.replaceAll(_nonDigit, '');
    final leadingZeros =
        digits.length - digits.replaceFirst(RegExp(r'^0+'), '').length;
    digits = digits.substring(leadingZeros);
    digitsBeforeCaret =
        (digitsBeforeCaret - leadingZeros).clamp(0, digits.length);
    if (digits.length > maxDigits) return oldValue;

    final grouped = _group(digits);
    var offset = 0;
    for (var seen = 0;
        offset < grouped.length && seen < digitsBeforeCaret;
        offset++) {
      if (grouped[offset] != '.') seen++;
    }
    return TextEditingValue(
      text: grouped,
      selection: TextSelection.collapsed(offset: offset),
    );
  }
}
