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

/// Ekspor CSV: pilih bulan yang sedang dilihat atau semua transaksi.
Future<void> exportCsv(BuildContext context, WidgetRef ref) async {
  final messenger = ScaffoldMessenger.of(context);
  final month = ref.read(selectedMonthProvider);
  final allTime = await showModalBottomSheet<bool>(
    context: context,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (sheet) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 20, 20, 8),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text('Ekspor CSV',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          ),
        ),
        ListTile(
          leading: const Icon(Icons.calendar_month_outlined,
              color: AppColors.primary),
          title: Text(formatMonth(month)),
          subtitle: const Text('Transaksi bulan yang sedang dilihat'),
          onTap: () => Navigator.of(sheet).pop(false),
        ),
        ListTile(
          leading:
              const Icon(Icons.all_inclusive_rounded, color: AppColors.primary),
          title: const Text('Semua transaksi'),
          subtitle: const Text('Seluruh riwayat sejak awal'),
          onTap: () => Navigator.of(sheet).pop(true),
        ),
        const SizedBox(height: 8),
      ]),
    ),
  );
  if (allTime == null) return;

  try {
    final db = ref.read(databaseProvider);
    final items = allTime
        ? await db.watchTransactions(_allStart, _allEnd).first
        : await db
            .watchTransactions(month, DateTime(month.year, month.month + 1))
            .first;
    if (items.isEmpty) {
      _toast(messenger, 'Tidak ada transaksi untuk diekspor');
      return;
    }
    final saved = await _save(
      csvFileName(month: allTime ? null : month, now: DateTime.now()),
      utf8WithBom(buildTransactionsCsv(items)),
      'text/csv',
    );
    if (saved) _toast(messenger, '${items.length} transaksi diekspor ke CSV');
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

/// Laporan PDF untuk bulan yang sedang dilihat.
Future<void> exportMonthlyPdf(BuildContext context, WidgetRef ref) async {
  final messenger = ScaffoldMessenger.of(context);
  final month = ref.read(selectedMonthProvider);
  final next = DateTime(month.year, month.month + 1);
  try {
    final db = ref.read(databaseProvider);
    final transactions = await db.watchTransactions(month, next).first;
    if (transactions.isEmpty) {
      _toast(messenger, 'Tidak ada transaksi di ${formatMonth(month)}');
      return;
    }
    _toast(messenger, 'Menyiapkan laporan ${formatMonth(month)}…');
    final totals = await db.watchExpenseByCategory(month, next).first;
    final data = MonthlyReportData(
      month: month,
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
