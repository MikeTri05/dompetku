import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:pdf/widgets.dart' as pw;

import '../core/budget.dart';
import '../core/export.dart';
import '../core/format.dart';
import '../core/report_pdf.dart';
import '../core/theme.dart';
import '../data/backup.dart';
import '../data/database.dart';
import '../providers.dart';

/// Rentang yang sangat lebar untuk "semua transaksi".
final _allStart = DateTime(1900);
final _allEnd = DateTime(9999);

void _toast(ScaffoldMessengerState m, String text) => m
  ..clearSnackBars()
  ..showSnackBar(SnackBar(content: Text(text)));

/// Simpan [bytes] lewat dialog simpan (Windows/Android) atau unduhan (web).
/// Mengembalikan false jika pengguna membatalkan.
Future<bool> _save(String fileName, Uint8List bytes, String mimeType) async {
  final uri = await FilePicker.saveFile(
    fileName: fileName,
    bytes: bytes,
    mimeType: mimeType,
  );
  return uri != null;
}

/// Hasil pemilihan periode: [month] null berarti "semua transaksi".
typedef _PeriodChoice = ({DateTime? month});

/// Lembar pemilih bulan: hanya bulan yang punya transaksi, terbaru dulu, bulan
/// yang sedang dilihat ditandai. Mengembalikan null bila dibatalkan / kosong.
Future<_PeriodChoice?> _pickPeriod(
  BuildContext context,
  WidgetRef ref, {
  required String title,
  required String subtitle,
  required IconData trailingIcon,
  bool includeAll = false,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final List<MonthCount> months;
  try {
    months = countByMonth(await ref.read(databaseProvider).transactionDates(),
        startDay: ref.read(monthStartDayProvider));
  } catch (e) {
    _toast(messenger, 'Gagal memuat daftar bulan: $e');
    return null;
  }
  if (months.isEmpty) {
    _toast(messenger, 'Belum ada transaksi');
    return null;
  }
  if (!context.mounted) return null;
  final selected = ref.read(selectedMonthProvider);
  final startDay = ref.read(monthStartDayProvider);
  final total = months.fold<int>(0, (a, m) => a + m.count);

  return showModalBottomSheet<_PeriodChoice>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (sheet) => ConstrainedBox(
      constraints:
          BoxConstraints(maxHeight: MediaQuery.of(sheet).size.height * 0.7),
      child: SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 4),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(title,
                  style: const TextStyle(
                      fontSize: 18, fontWeight: FontWeight.w700)),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(subtitle,
                  style: TextStyle(fontSize: 13, color: AppColors.textMuted)),
            ),
          ),
          Flexible(
            child: ListView(shrinkWrap: true, children: [
              if (includeAll) ...[
                ListTile(
                  leading: Icon(Icons.all_inclusive_rounded,
                      color: AppColors.primary),
                  title: const Text('Semua transaksi',
                      style: TextStyle(fontWeight: FontWeight.w500)),
                  subtitle: Text('$total transaksi · ${months.length} bulan'),
                  trailing: Icon(trailingIcon, color: AppColors.textMuted),
                  onTap: () => Navigator.of(sheet).pop((month: null)),
                ),
                Divider(height: 1, color: AppColors.divider),
              ],
              for (final m in months)
                ListTile(
                  leading: Icon(
                    m.month == selected
                        ? Icons.radio_button_checked
                        : Icons.calendar_month_outlined,
                    color: AppColors.primary,
                  ),
                  title: Text(formatMonth(m.month),
                      style: TextStyle(
                          fontWeight: m.month == selected
                              ? FontWeight.w700
                              : FontWeight.w500)),
                  subtitle: Text([
                    periodRangeLabel(m.month, startDay),
                    '${m.count} transaksi',
                    if (m.month == selected) 'sedang dilihat',
                  ].nonNulls.join(' · ')),
                  trailing: Icon(trailingIcon, color: AppColors.textMuted),
                  onTap: () => Navigator.of(sheet).pop((month: m.month)),
                ),
            ]),
          ),
          const SizedBox(height: 8),
        ]),
      ),
    ),
  );
}

/// Ekspor CSV: pilih satu bulan atau semua transaksi.
Future<void> exportCsv(BuildContext context, WidgetRef ref) async {
  final messenger = ScaffoldMessenger.of(context);
  final choice = await _pickPeriod(context, ref,
      title: 'Ekspor CSV',
      subtitle: 'Pilih bulan, atau ekspor semua transaksi',
      trailingIcon: Icons.table_chart_outlined,
      includeAll: true);
  if (choice == null) return;
  final month = choice.month;
  final startDay = ref.read(monthStartDayProvider);

  try {
    final db = ref.read(databaseProvider);
    final items = month == null
        ? await db.watchTransactions(_allStart, _allEnd).first
        : await db
            .watchTransactions(
                periodStart(month, startDay), periodEnd(month, startDay))
            .first;
    if (items.isEmpty) {
      _toast(messenger, 'Tidak ada transaksi untuk diekspor');
      return;
    }
    final saved = await _save(
      csvFileName(month: month, now: DateTime.now()),
      utf8WithBom(buildTransactionsCsv(items)),
      'text/csv',
    );
    if (saved) {
      _toast(
          messenger,
          '${items.length} transaksi '
          '${month == null ? '' : 'di ${formatMonth(month)} '}diekspor ke CSV');
    }
  } catch (e) {
    _toast(messenger, 'Gagal mengekspor: $e');
  }
}

/// Simpan seluruh data ke satu file .json.
Future<void> backupData(BuildContext context, WidgetRef ref) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    final now = DateTime.now();
    final backup = await ref.read(databaseProvider).createBackup(now: now);
    final saved =
        await _save(backupFileName(now), backup.encode(), 'application/json');
    if (saved) {
      _toast(messenger,
          'Backup tersimpan: ${backup.transactions.length} transaksi, ${backup.categories.length} kategori');
    }
  } catch (e) {
    _toast(messenger, 'Gagal membuat backup: $e');
  }
}

/// Pilih file backup, validasi, konfirmasi, lalu ganti seluruh data.
Future<void> restoreData(BuildContext context, WidgetRef ref) async {
  final messenger = ScaffoldMessenger.of(context);
  final BackupData data;
  try {
    // Di Android, filter ekstensi bergantung pada tipe MIME yang dilaporkan
    // aplikasi file; sebagian menandai .json sebagai octet-stream sehingga file
    // backup tidak bisa dipilih. Isi file tetap divalidasi penuh di bawah.
    final androidApp =
        !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
    final file = await FilePicker.pickFile(
      dialogTitle: 'Pilih file backup Dompetku',
      type: androidApp ? FileType.any : FileType.custom,
      allowedExtensions: androidApp ? null : const ['json'],
    );
    if (file == null) return;
    // Validasi penuh SEBELUM menyentuh database.
    data = BackupData.decode(await file.readAsBytes());
  } on FormatException catch (e) {
    _toast(messenger, e.message);
    return;
  } catch (e) {
    _toast(messenger, 'Gagal membaca file: $e');
    return;
  }
  if (!context.mounted) return;

  final when = data.exportedAt == null
      ? ''
      : ' (dibuat ${DateFormat('d MMM y, HH:mm', 'id_ID').format(data.exportedAt!.toLocal())})';
  final ok = await showDialog<bool>(
    context: context,
    builder: (dialog) => AlertDialog(
      title: const Text('Pulihkan data?'),
      content: Text(
        'Backup$when berisi ${data.transactions.length} transaksi, '
        '${data.categories.length} kategori, dan ${data.budgets.length} anggaran.\n\n'
        'SEMUA data di perangkat ini akan diganti dan tidak bisa dikembalikan. '
        'Jika ragu, buat backup data saat ini terlebih dahulu.',
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.of(dialog).pop(false),
            child: const Text('Batal')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: AppColors.expense),
          onPressed: () => Navigator.of(dialog).pop(true),
          child: const Text('Ganti data'),
        ),
      ],
    ),
  );
  if (ok != true) return;

  try {
    final db = ref.read(databaseProvider);
    await db.restoreBackup(data);
    // Jadwal berulang dari backup yang sudah jatuh tempo langsung dicatat.
    var generated = 0;
    try {
      generated = await db.generateDueRecurring(DateTime.now());
    } catch (_) {}
    _toast(
        messenger,
        generated > 0
            ? 'Data berhasil dipulihkan · $generated transaksi berulang dicatat'
            : 'Data berhasil dipulihkan');
  } catch (e) {
    // restoreBackup berjalan dalam satu transaksi: data lama tetap utuh.
    _toast(messenger, 'Gagal memulihkan, data lama tidak berubah: $e');
  }
}

Future<pw.Font> _font(String weight) async => pw.Font.ttf(
    await rootBundle.load('assets/google_fonts/PlusJakartaSans-$weight.ttf'));

/// Pilih bulan (hanya bulan yang punya transaksi), lalu buat laporan PDF-nya.
Future<void> exportMonthlyPdf(BuildContext context, WidgetRef ref) async {
  final messenger = ScaffoldMessenger.of(context);
  final choice = await _pickPeriod(context, ref,
      title: 'Laporan PDF',
      subtitle: 'Pilih bulan yang ingin dilaporkan',
      trailingIcon: Icons.picture_as_pdf_outlined);
  final month = choice?.month;
  if (month == null) return;
  await _exportPdfFor(month, ref, messenger);
}

Future<void> _exportPdfFor(
    DateTime month, WidgetRef ref, ScaffoldMessengerState messenger) async {
  final startDay = ref.read(monthStartDayProvider);
  final start = periodStart(month, startDay);
  final next = periodEnd(month, startDay);
  try {
    final db = ref.read(databaseProvider);
    final transactions = await db.watchTransactions(start, next).first;
    if (transactions.isEmpty) {
      _toast(messenger, 'Tidak ada transaksi di ${formatMonth(month)}');
      return;
    }
    _toast(messenger, 'Menyiapkan laporan ${formatMonth(month)}…');
    final totals = await db.watchExpenseByCategory(start, next).first;
    final data = MonthlyReportData(
      month: month,
      startDay: startDay,
      generatedAt: DateTime.now(),
      transactions: transactions,
      expenseByCategory: totals,
      budgets: buildBudgetStatuses(
        budgets: await db.watchBudgets().first,
        expenseCategories: await db.watchCategories(TxType.expense).first,
        totals: totals,
      ),
    );
    final bytes = await buildMonthlyReportPdf(data,
        regular: await _font('Regular'), bold: await _font('Bold'));
    final saved = await _save(reportFileName(month), bytes, 'application/pdf');
    if (saved) _toast(messenger, 'Laporan ${formatMonth(month)} tersimpan');
  } catch (e) {
    _toast(messenger, 'Gagal membuat laporan: $e');
  }
}
