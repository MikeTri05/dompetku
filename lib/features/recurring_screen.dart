import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../core/format.dart';
import '../core/recurring.dart';
import '../core/theme.dart';
import '../data/database.dart';
import '../providers.dart';
import '../widgets/common.dart';
import 'categories_screen.dart';

final _dateFmt = DateFormat('d MMM y', 'id_ID');

/// Daftar aturan transaksi berulang.
class RecurringScreen extends ConsumerWidget {
  const RecurringScreen({super.key});

  void _openEditor(BuildContext context, [RecurringWithCategory? existing]) =>
      Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => RecurringEditorScreen(existing: existing)));

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rules = ref.watch(recurringProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Transaksi berulang')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: rules.when(
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (e, _) => EmptyState(message: 'Gagal memuat: $e'),
                  data: (items) => items.isEmpty
                      ? const AppCard(
                          child: EmptyState(
                            message:
                                'Belum ada transaksi berulang.\nContoh: gaji tiap tanggal 25, '
                                'bayar kos tiap tanggal 1, langganan internet.',
                          ),
                        )
                      : ListView(children: [
                          _MonthlySummary(items: items),
                          const SizedBox(height: 14),
                          AppCard(
                            padding: EdgeInsets.zero,
                            radius: 16,
                            child: Column(children: [
                              for (var i = 0; i < items.length; i++) ...[
                                if (i > 0)
                                  const Divider(
                                      height: 1, color: AppColors.divider),
                                _RuleTile(
                                  item: items[i],
                                  onTap: () => _openEditor(context, items[i]),
                                ),
                              ],
                            ]),
                          ),
                          const SizedBox(height: 12),
                          const Text(
                            'Transaksi dicatat otomatis saat aplikasi dibuka pada atau '
                            'setelah tanggalnya. Menghapus transaksi hasil otomatis tidak '
                            'membuatnya muncul lagi.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                                fontSize: 12, color: AppColors.textMuted),
                          ),
                        ]),
                ),
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: () => _openEditor(context),
                child: const Text('+ Tambah transaksi berulang'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MonthlySummary extends StatelessWidget {
  const _MonthlySummary({required this.items});
  final List<RecurringWithCategory> items;

  @override
  Widget build(BuildContext context) {
    var income = 0, expense = 0;
    for (final i in items.where((i) => i.rule.active)) {
      if (i.rule.type == TxType.income) {
        income += i.rule.amount;
      } else {
        expense += i.rule.amount;
      }
    }
    Widget col(String label, int value, Color color) => Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label,
                style:
                    const TextStyle(fontSize: 12, color: AppColors.textMuted)),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(formatRupiah(value),
                  style: TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w700, color: color)),
            ),
          ]),
        );
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Rutin per bulan',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
        const SizedBox(height: 10),
        Row(children: [
          col('↓ Masuk', income, AppColors.income),
          const SizedBox(width: 12),
          col('↑ Keluar', expense, AppColors.expense),
        ]),
      ]),
    );
  }
}

class _RuleTile extends ConsumerWidget {
  const _RuleTile({required this.item, required this.onTap});
  final RecurringWithCategory item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = item.rule;
    final isIncome = r.type == TxType.income;
    final title = (r.note == null || r.note!.trim().isEmpty)
        ? item.category.name
        : r.note!;
    final subtitle = r.active
        ? '${scheduleLabel(r.firstDate)} · berikutnya ${_dateFmt.format(item.nextDate)}'
        : 'Dijeda · ${scheduleLabel(r.firstDate)}';

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 4, 10),
        child: Row(children: [
          Opacity(
            opacity: r.active ? 1 : 0.45,
            child: CategoryBadge(
                name: item.category.name, color: item.category.color, size: 36),
          ),
          const SizedBox(width: 12),
          Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: r.active ? AppColors.text : AppColors.textMuted)),
              const SizedBox(height: 2),
              Text(subtitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 12, color: AppColors.textMuted)),
              const SizedBox(height: 2),
              Text('${isIncome ? '+' : '−'} ${formatRupiah(r.amount)}',
                  style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: !r.active
                          ? AppColors.textMuted
                          : isIncome
                              ? AppColors.income
                              : AppColors.expense)),
            ]),
          ),
          Switch(
            value: r.active,
            activeTrackColor: AppColors.primary,
            onChanged: (v) => ref
                .read(databaseProvider)
                .setRecurringActive(r.id, v, now: DateTime.now()),
          ),
        ]),
      ),
    );
  }
}

/// Tambah / ubah satu aturan berulang.
class RecurringEditorScreen extends ConsumerStatefulWidget {
  const RecurringEditorScreen({super.key, this.existing});
  final RecurringWithCategory? existing;

  @override
  ConsumerState<RecurringEditorScreen> createState() =>
      _RecurringEditorScreenState();
}

class _RecurringEditorScreenState extends ConsumerState<RecurringEditorScreen> {
  late TxType _type;
  int? _categoryId;
  late DateTime _nextDate;
  late final DateTime _originalNextDate;
  late final TextEditingController _amount;
  late final TextEditingController _note;
  bool _busy = false;
  String? _amountError;

  bool get _isEdit => widget.existing != null;

  static DateTime _today() {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  @override
  void initState() {
    super.initState();
    final r = widget.existing?.rule;
    _type = r?.type ?? TxType.expense;
    _categoryId = r?.categoryId;
    var next = widget.existing?.nextDate;
    // Aturan yang dijeda (atau belum sempat dicatat) bisa punya "berikutnya"
    // di masa lalu. Tampilkan kejadian berikutnya yang tetap sesuai jadwal,
    // agar menyimpan tanpa mengubah tanggal tidak menggeser jadwalnya.
    if (r != null && next != null && dateOnly(next).isBefore(_today())) {
      next = occurrenceDate(
          r.firstDate,
          firstIndexFromToday(
              firstDate: r.firstDate,
              generatedCount: r.generatedCount,
              now: DateTime.now()));
    }
    _originalNextDate = next == null ? _today() : dateOnly(next);
    _nextDate = _originalNextDate;
    _amount = TextEditingController(
        text: RupiahInputFormatter.format(r?.amount ?? 0));
    _note = TextEditingController(text: r?.note ?? '');
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final today = _today();
    final yearAhead = DateTime(today.year + 1, today.month, today.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: _nextDate,
      firstDate: today,
      // Jaga initialDate <= lastDate (mis. jadwal dari backup lebih jauh).
      lastDate: _nextDate.isAfter(yearAhead) ? _nextDate : yearAhead,
      helpText: 'Tanggal transaksi berikutnya',
    );
    if (picked != null) setState(() => _nextDate = picked);
  }

  Future<void> _save() async {
    if (_busy) return;
    final messenger = ScaffoldMessenger.of(context);
    final amount = RupiahInputFormatter.parse(_amount.text);
    if (amount <= 0) {
      setState(() => _amountError = 'Isi nominal');
      return;
    }
    if (_categoryId == null) {
      messenger.showSnackBar(const SnackBar(content: Text('Pilih kategori')));
      return;
    }
    final note = _note.text.trim().isEmpty ? null : _note.text.trim();
    final db = ref.read(databaseProvider);
    setState(() => _busy = true);
    try {
      if (_isEdit) {
        final dateChanged = _nextDate != _originalNextDate;
        await db.updateRecurring(
          widget.existing!.rule.id,
          amount: amount,
          type: _type,
          categoryId: _categoryId!,
          note: note,
          nextDate: dateChanged ? _nextDate : null,
        );
      } else {
        await db.addRecurring(
          amount: amount,
          type: _type,
          categoryId: _categoryId!,
          firstDate: _nextDate,
          note: note,
        );
      }
      // Jika tanggalnya hari ini, langsung catat.
      final n = await db.generateDueRecurring(DateTime.now());
      if (n > 0) {
        messenger.showSnackBar(
            SnackBar(content: Text('$n transaksi berulang dicatat hari ini')));
      }
    } catch (e) {
      if (mounted) setState(() => _busy = false);
      messenger.showSnackBar(SnackBar(content: Text('Gagal menyimpan: $e')));
      return;
    }
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Hapus transaksi berulang?'),
        content: const Text(
            'Jadwal ini berhenti. Transaksi yang sudah tercatat tidak ikut terhapus.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(d).pop(false),
              child: const Text('Batal')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.expense),
            onPressed: () => Navigator.of(d).pop(true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    await ref.read(databaseProvider).deleteRecurring(widget.existing!.rule.id);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final categories = ref.watch(categoriesProvider(_type));
    final isToday = _nextDate == _today();

    return Scaffold(
      appBar: AppBar(
          title: Text(
              _isEdit ? 'Ubah transaksi berulang' : 'Transaksi berulang baru')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          children: [
            TypeToggle(
              value: _type,
              onChanged: (t) => setState(() {
                if (t != _type) _categoryId = null;
                _type = t;
              }),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _amount,
              autofocus: !_isEdit,
              keyboardType: TextInputType.number,
              inputFormatters: [RupiahInputFormatter()],
              decoration: InputDecoration(
                labelText: 'Nominal per bulan',
                prefixText: 'Rp ',
                errorText: _amountError,
              ),
              onChanged: (_) {
                if (_amountError != null) setState(() => _amountError = null);
              },
            ),
            const SizedBox(height: 16),
            const SectionLabel('Kategori'),
            const SizedBox(height: 8),
            categories.when(
              loading: () => const LinearProgressIndicator(),
              error: (e, _) => Text('$e'),
              data: (list) => Wrap(spacing: 8, runSpacing: 8, children: [
                for (final c in list)
                  ChoiceChip(
                    label: Text(c.name),
                    selected: c.id == _categoryId,
                    onSelected: (_) => setState(() => _categoryId = c.id),
                    showCheckmark: false,
                    selectedColor: AppColors.primarySoft,
                    backgroundColor: AppColors.surface,
                    side: BorderSide(
                        color: c.id == _categoryId
                            ? AppColors.primary
                            : AppColors.border),
                    shape: const StadiumBorder(),
                  ),
                ActionChip(
                  label: const Text('+ Kategori'),
                  backgroundColor: Colors.transparent,
                  shape: const StadiumBorder(),
                  onPressed: () async {
                    final id =
                        await showCategoryEditor(context, ref, type: _type);
                    if (id != null) setState(() => _categoryId = id);
                  },
                ),
              ]),
            ),
            const SizedBox(height: 16),
            InkWell(
              onTap: _pickDate,
              borderRadius: BorderRadius.circular(12),
              child: InputDecorator(
                decoration: const InputDecoration(
                    labelText: 'Tanggal berikutnya',
                    suffixIcon: Icon(Icons.calendar_today_outlined, size: 18)),
                child: Text(_dateFmt.format(_nextDate)),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '${scheduleLabel(_nextDate)}.'
              '${isToday ? ' Transaksi pertama langsung dicatat hari ini.' : ''}',
              style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _note,
              maxLength: 60,
              decoration: const InputDecoration(
                labelText: 'Catatan',
                hintText: 'Mis. Gaji, Kos, Internet',
                counterText: '',
              ),
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _busy ? null : _save,
              child: Text(_isEdit ? 'Simpan perubahan' : 'Simpan'),
            ),
            if (_isEdit) ...[
              const SizedBox(height: 8),
              TextButton(
                onPressed: _busy ? null : _delete,
                style: TextButton.styleFrom(foregroundColor: AppColors.expense),
                child: const Text('Hapus transaksi berulang'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
