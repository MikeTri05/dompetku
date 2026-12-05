import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../core/budget.dart';
import '../core/format.dart';
import '../core/theme.dart';
import '../data/database.dart';
import '../providers.dart';
import '../widgets/common.dart';
import 'categories_screen.dart';

/// Tambah transaksi baru, atau edit jika [existing] diisi.
class AddTransactionScreen extends ConsumerStatefulWidget {
  const AddTransactionScreen({super.key, this.existing});
  final TxWithCategory? existing;

  @override
  ConsumerState<AddTransactionScreen> createState() =>
      _AddTransactionScreenState();
}

class _AddTransactionScreenState extends ConsumerState<AddTransactionScreen> {
  static const _maxDigits = 12;

  late TxType _type;
  late String _digits;
  int? _categoryId;
  late DateTime _date;
  late final TextEditingController _note;
  bool _saving = false;

  bool get _isEdit => widget.existing != null;
  int get _amount => int.tryParse(_digits) ?? 0;

  @override
  void initState() {
    super.initState();
    final tx = widget.existing?.tx;
    _type = tx?.type ?? TxType.expense;
    _digits = tx == null ? '' : tx.amount.toString();
    _categoryId = tx?.categoryId;
    _date = tx?.date ?? DateTime.now();
    _note = TextEditingController(text: tx?.note ?? '');
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  void _press(String key) {
    setState(() {
      if (key == '⌫') {
        if (_digits.isNotEmpty) {
          _digits = _digits.substring(0, _digits.length - 1);
        }
        return;
      }
      if (_digits.isEmpty && key.startsWith('0')) return; // tidak diawali nol
      final next = _digits + key;
      if (next.length <= _maxDigits) _digits = next;
    });
  }

  Future<void> _pickDate() async {
    // Batasi sampai hari ini: bulan di masa depan tidak bisa dibuka di aplikasi,
    // jadi transaksi bertanggal depan tidak akan terlihat/teredit.
    final now = DateTime.now();
    final last = DateTime(now.year, now.month, now.day);
    final first = DateTime(2020);
    var initial = dateOnly(_date);
    if (initial.isAfter(last)) initial = last;
    if (initial.isBefore(first)) initial = first;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: first,
      lastDate: last,
    );
    if (picked != null) {
      // Simpan jam saat ini agar urutan transaksi di hari yang sama tetap wajar.
      final now = DateTime.now();
      setState(() => _date = DateTime(
          picked.year, picked.month, picked.day, now.hour, now.minute));
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    final messenger = ScaffoldMessenger.of(context);
    if (_amount <= 0) {
      messenger.showSnackBar(
          const SnackBar(content: Text('Isi nominal terlebih dahulu')));
      return;
    }
    if (_categoryId == null) {
      messenger.showSnackBar(const SnackBar(content: Text('Pilih kategori')));
      return;
    }
    final db = ref.read(databaseProvider);
    final note = _note.text.trim().isEmpty ? null : _note.text.trim();
    setState(() => _saving = true);
    try {
      if (_isEdit) {
        await db.updateTransaction(widget.existing!.tx.copyWith(
          amount: _amount,
          type: _type,
          categoryId: _categoryId!,
          date: _date,
          note: Value(note),
        ));
      } else {
        await db.addTransaction(
            amount: _amount,
            type: _type,
            categoryId: _categoryId!,
            date: _date,
            note: note);
      }
    } catch (e) {
      if (mounted) setState(() => _saving = false);
      messenger.showSnackBar(SnackBar(content: Text('Gagal menyimpan: $e')));
      return;
    }
    // Peringatan anggaran bersifat tambahan: kegagalannya tidak boleh
    // membatalkan transaksi yang sudah tersimpan.
    final warnings = <String>[];
    for (final check in [_deficitWarning, _budgetWarning]) {
      try {
        final w = await check(db);
        if (w != null) warnings.add(w);
      } catch (_) {}
    }
    // _saving dibiarkan true agar tombol tetap nonaktif selama animasi keluar.
    if (mounted) Navigator.of(context).pop();
    if (warnings.isNotEmpty) {
      messenger.showSnackBar(SnackBar(
        content: Text(warnings.join('\n')),
        duration: const Duration(seconds: 6),
      ));
    }
  }

  /// Dipanggil SETELAH transaksi tersimpan. Pesan bila transaksi ini membuat
  /// saldo bulannya berubah dari >= 0 menjadi minus.
  Future<String?> _deficitWarning(AppDatabase db) async {
    final startDay = ref.read(monthStartDayProvider);
    final month = periodOf(_date, startDay);
    final after = await db.balance(
        periodStart(month, startDay), periodEnd(month, startDay));
    final old = widget.existing?.tx;
    final before = after -
        balanceContribution(
            type: _type,
            amount: _amount,
            date: _date,
            month: month,
            startDay: startDay) +
        (old == null
            ? 0
            : balanceContribution(
                type: old.type,
                amount: old.amount,
                date: old.date,
                month: month,
                startDay: startDay));
    return deficitCrossingMessage(balanceBefore: before, balanceAfter: after);
  }

  /// Dipanggil SETELAH transaksi tersimpan. Mengembalikan pesan bila transaksi
  /// ini membuat anggaran kategorinya naik level (>= 80% atau >= 100%).
  Future<String?> _budgetWarning(AppDatabase db) async {
    if (_type != TxType.expense) return null;
    final categoryId = _categoryId!;
    final budget = await db.getBudget(categoryId);
    if (budget == null) return null;

    final startDay = ref.read(monthStartDayProvider);
    final month = periodOf(_date, startDay);
    final start = periodStart(month, startDay);
    final end = periodEnd(month, startDay);
    final after = await db.expenseTotal(categoryId, start, end);

    // Total sebelum perubahan ini = sesudah − nominal baru + nominal lama
    // (jika versi lama transaksi ini ikut terhitung di kategori & bulan yang sama).
    var before = after - _amount;
    final old = widget.existing?.tx;
    if (old != null &&
        old.type == TxType.expense &&
        old.categoryId == categoryId &&
        periodOf(old.date, startDay) == month) {
      before += old.amount;
    }

    final categories = ref.read(categoriesProvider(TxType.expense)).valueOrNull;
    final name = categories
            ?.where((c) => c.id == categoryId)
            .map((c) => c.name)
            .firstOrNull ??
        'kategori ini';
    return budgetCrossingMessage(
      categoryName: name,
      limit: budget.amount,
      spentBefore: before,
      spentAfter: after,
    );
  }

  @override
  Widget build(BuildContext context) {
    final categories = ref.watch(categoriesProvider(_type));

    return Scaffold(
      appBar:
          AppBar(title: Text(_isEdit ? 'Edit transaksi' : 'Tambah transaksi')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TypeToggle(
                value: _type,
                onChanged: (t) => setState(() {
                  if (t != _type) _categoryId = null;
                  _type = t;
                }),
              ),
              const SizedBox(height: 16),
              Text('Nominal',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, color: AppColors.textMuted)),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(formatRupiah(_amount),
                    style: const TextStyle(
                        fontSize: 36,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.5)),
              ),
              const SizedBox(height: 16),
              Expanded(
                child: ListView(
                  children: [
                    Text('Kategori',
                        style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textMuted)),
                    const SizedBox(height: 8),
                    categories.when(
                      loading: () => const LinearProgressIndicator(),
                      error: (e, _) => Text('$e'),
                      data: (list) => Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final c in list)
                            ChoiceChip(
                              label: Text(c.name),
                              selected: c.id == _categoryId,
                              onSelected: (_) =>
                                  setState(() => _categoryId = c.id),
                              showCheckmark: false,
                              selectedColor: AppColors.primarySoft,
                              backgroundColor: AppColors.surface,
                              labelStyle: TextStyle(
                                fontSize: 13,
                                fontWeight: c.id == _categoryId
                                    ? FontWeight.w600
                                    : FontWeight.w400,
                                color: c.id == _categoryId
                                    ? AppColors.primary
                                    : AppColors.text,
                              ),
                              side: BorderSide(
                                  color: c.id == _categoryId
                                      ? AppColors.primary
                                      : AppColors.border),
                              shape: const StadiumBorder(),
                            ),
                          ActionChip(
                            label: const Text('+ Kategori'),
                            labelStyle: TextStyle(
                                fontSize: 13, color: AppColors.textMuted),
                            backgroundColor: Colors.transparent,
                            side: BorderSide(
                                color: AppColors.textMuted
                                    .withValues(alpha: 0.45)),
                            shape: const StadiumBorder(),
                            onPressed: () async {
                              final id = await showCategoryEditor(context, ref,
                                  type: _type);
                              if (id != null) setState(() => _categoryId = id);
                            },
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: InkWell(
                            onTap: _pickDate,
                            borderRadius: BorderRadius.circular(12),
                            child: InputDecorator(
                              decoration:
                                  const InputDecoration(labelText: 'Tanggal'),
                              child: Text(
                                  DateFormat('d MMM y', 'id_ID').format(_date)),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: _note,
                            maxLength: 60,
                            decoration: const InputDecoration(
                              labelText: 'Catatan',
                              hintText: 'Opsional',
                              counterText: '',
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              _Keypad(onKey: _press),
              const SizedBox(height: 12),
              FilledButton(
                  onPressed: _saving ? null : _save,
                  child:
                      Text(_isEdit ? 'Simpan perubahan' : 'Simpan transaksi')),
            ],
          ),
        ),
      ),
    );
  }
}

class _Keypad extends StatelessWidget {
  const _Keypad({required this.onKey});
  final ValueChanged<String> onKey;

  static const _keys = [
    '1',
    '2',
    '3',
    '4',
    '5',
    '6',
    '7',
    '8',
    '9',
    '000',
    '0',
    '⌫'
  ];

  @override
  Widget build(BuildContext context) {
    return GridView.count(
      crossAxisCount: 3,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 8,
      crossAxisSpacing: 8,
      childAspectRatio: 2.2,
      children: [
        for (final k in _keys)
          Material(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => onKey(k),
              child: Center(
                child: k == '⌫'
                    ? const Icon(Icons.backspace_outlined,
                        size: 22, semanticLabel: 'Hapus angka')
                    : Text(k,
                        style: TextStyle(
                            fontSize: k == '000' ? 18 : 20,
                            fontWeight: FontWeight.w600)),
              ),
            ),
          ),
      ],
    );
  }
}
