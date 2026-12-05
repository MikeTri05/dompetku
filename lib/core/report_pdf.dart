import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../data/database.dart';
import 'budget.dart';
import 'format.dart';
import 'period.dart';

/// Semua data yang dibutuhkan laporan satu bulan.
class MonthlyReportData {
  MonthlyReportData({
    required this.month,
    required this.generatedAt,
    required List<TxWithCategory> transactions,
    required this.expenseByCategory,
    required this.budgets,
    this.startDay = 1,
  }) : transactions = [...transactions]..sort((a, b) {
            final c = a.tx.date.compareTo(b.tx.date);
            return c != 0 ? c : a.tx.id.compareTo(b.tx.id);
          });

  final DateTime month;
  final DateTime generatedAt;

  /// Tanggal mulai periode bulanan (1 = bulan kalender).
  final int startDay;

  /// Urut dari yang terlama.
  final List<TxWithCategory> transactions;
  final List<CategoryTotal> expenseByCategory;
  final List<BudgetStatus> budgets;

  int get income => transactions
      .where((t) => t.tx.type == TxType.income)
      .fold(0, (a, t) => a + t.tx.amount);
  int get expense => transactions
      .where((t) => t.tx.type == TxType.expense)
      .fold(0, (a, t) => a + t.tx.amount);
  int get balance => income - expense;
}

String reportFileName(DateTime month) =>
    'dompetku-laporan-${DateFormat('yyyy-MM').format(month)}.pdf';

// Warna disamakan dengan AppColors.
final _primary = PdfColor.fromInt(0xFF2F6B63);
final _text = PdfColor.fromInt(0xFF1D2826);
final _muted = PdfColor.fromInt(0xFF5F6B68);
final _border = PdfColor.fromInt(0xFFE3E6E1);
final _soft = PdfColor.fromInt(0xFFF6F7F4);
final _track = PdfColor.fromInt(0xFFE9ECE7);
final _income = PdfColor.fromInt(0xFF2E7D5B);
final _expense = PdfColor.fromInt(0xFFB5523B);
final _warning = PdfColor.fromInt(0xFFC08A2E);

PdfColor _levelColor(BudgetLevel l) => switch (l) {
      BudgetLevel.safe => _primary,
      BudgetLevel.warning => _warning,
      BudgetLevel.over => _expense,
    };

/// Bangun PDF laporan bulanan (A4). [regular] dan [bold] harus mendukung
/// karakter Indonesia serta "−", "·" (Plus Jakarta Sans yang dibundel).
Future<Uint8List> buildMonthlyReportPdf(
  MonthlyReportData d, {
  required pw.Font regular,
  required pw.Font bold,
}) {
  final monthName = formatMonth(d.month);
  final doc = pw.Document(
    title: 'Laporan Keuangan $monthName',
    author: 'DompetKu',
    creator: 'DompetKu',
  );
  final dayFmt = DateFormat('d MMM', 'id_ID');
  final genFmt = DateFormat('d MMM y, HH.mm', 'id_ID');

  pw.TextStyle st(double size,
          {bool isBold = false, PdfColor? color, double? height}) =>
      pw.TextStyle(
          fontSize: size,
          font: isBold ? bold : regular,
          fontBold: bold,
          color: color ?? _text,
          lineSpacing: height);

  pw.Widget sectionTitle(String t) => pw.Padding(
        padding: const pw.EdgeInsets.only(top: 18, bottom: 8),
        child: pw.Text(t, style: st(12, isBold: true)),
      );

  pw.Widget box(String label, String value, PdfColor color,
          {PdfColor? background, PdfColor? labelColor}) =>
      pw.Expanded(
        child: pw.Container(
          padding: const pw.EdgeInsets.all(12),
          decoration: pw.BoxDecoration(
            color: background ?? _soft,
            borderRadius: pw.BorderRadius.circular(8),
            border: background == null ? pw.Border.all(color: _border) : null,
          ),
          child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(label, style: st(9, color: labelColor ?? _muted)),
                pw.SizedBox(height: 4),
                pw.Text(value, style: st(14, isBold: true, color: color)),
              ]),
        ),
      );

  pw.Widget bar(double ratio, PdfColor color) => pw.Container(
        height: 6,
        decoration: pw.BoxDecoration(
            color: _track, borderRadius: pw.BorderRadius.circular(3)),
        alignment: pw.Alignment.centerLeft,
        child: pw.LayoutBuilder(
          builder: (context, constraints) => pw.Container(
            width: (constraints?.maxWidth ?? 0) * ratio.clamp(0.0, 1.0),
            height: 6,
            decoration: pw.BoxDecoration(
                color: color, borderRadius: pw.BorderRadius.circular(3)),
          ),
        ),
      );

  final deficit = d.balance < 0;
  final balanceText = '${deficit ? '− ' : ''}${formatRupiah(d.balance.abs())}';
  final totalExpense = d.expenseByCategory.fold<int>(0, (a, t) => a + t.total);

  final cellPad = const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5);
  pw.Widget cell(String text,
          {bool isBold = false,
          PdfColor? color,
          pw.TextAlign align = pw.TextAlign.left}) =>
      pw.Padding(
        padding: cellPad,
        child: pw.Text(text,
            style: st(9, isBold: isBold, color: color), textAlign: align),
      );

  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(36, 36, 36, 30),
      theme: pw.ThemeData.withFont(base: regular, bold: bold),
      footer: (context) => pw.Container(
        margin: const pw.EdgeInsets.only(top: 12),
        padding: const pw.EdgeInsets.only(top: 6),
        decoration: pw.BoxDecoration(
            border: pw.Border(top: pw.BorderSide(color: _border))),
        child: pw.Row(children: [
          pw.Expanded(
              child: pw.Text('DompetKu · Laporan $monthName',
                  style: st(8, color: _muted))),
          pw.Text('Halaman ${context.pageNumber} dari ${context.pagesCount}',
              style: st(8, color: _muted)),
        ]),
      ),
      build: (context) => [
        // ---------- Judul ----------
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.end,
          children: [
            pw.Expanded(
              child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text('DompetKu', style: st(10, color: _primary)),
                    pw.SizedBox(height: 2),
                    pw.Text('Laporan Keuangan', style: st(20, isBold: true)),
                    pw.Text(
                        [monthName, periodRangeLabel(d.month, d.startDay)]
                            .nonNulls
                            .join(' · '),
                        style: st(13, color: _muted)),
                  ]),
            ),
            pw.Text('Dibuat ${genFmt.format(d.generatedAt)}',
                style: st(8, color: _muted)),
          ],
        ),
        pw.SizedBox(height: 16),

        // ---------- Ringkasan ----------
        pw.Row(children: [
          box('↓ Pemasukan', formatRupiah(d.income), _income),
          pw.SizedBox(width: 8),
          box('↑ Pengeluaran', formatRupiah(d.expense), _expense),
          pw.SizedBox(width: 8),
          box(deficit ? 'Defisit' : 'Saldo bersih', balanceText,
              PdfColors.white,
              background: deficit ? _expense : _primary,
              labelColor: PdfColors.white),
        ]),
        if (deficit)
          pw.Padding(
            padding: const pw.EdgeInsets.only(top: 6),
            child: pw.Text(
                'Pengeluaran bulan ini melebihi pemasukan sebesar ${formatRupiah(-d.balance)}.',
                style: st(9, color: _expense)),
          ),

        // ---------- Per kategori ----------
        sectionTitle('Pengeluaran per kategori'),
        if (d.expenseByCategory.isEmpty)
          pw.Text('Tidak ada pengeluaran.', style: st(9, color: _muted))
        else
          pw.Table(
            columnWidths: {
              0: const pw.FixedColumnWidth(130),
              1: const pw.FlexColumnWidth(),
              2: const pw.FixedColumnWidth(90),
              3: const pw.FixedColumnWidth(40),
            },
            defaultVerticalAlignment: pw.TableCellVerticalAlignment.middle,
            children: [
              for (final t in d.expenseByCategory)
                pw.TableRow(children: [
                  pw.Padding(
                    padding: cellPad,
                    child: pw.Row(children: [
                      pw.Container(
                          width: 8,
                          height: 8,
                          decoration: pw.BoxDecoration(
                              color: PdfColor.fromInt(t.color),
                              borderRadius: pw.BorderRadius.circular(2))),
                      pw.SizedBox(width: 6),
                      pw.Expanded(child: pw.Text(t.name, style: st(9))),
                    ]),
                  ),
                  pw.Padding(
                      padding: cellPad,
                      child: bar(totalExpense == 0 ? 0 : t.total / totalExpense,
                          PdfColor.fromInt(t.color))),
                  cell(formatRupiah(t.total), align: pw.TextAlign.right),
                  cell(
                      totalExpense == 0
                          ? '0%'
                          : '${(t.total * 100 / totalExpense).round()}%',
                      isBold: true,
                      align: pw.TextAlign.right),
                ]),
            ],
          ),

        // ---------- Anggaran ----------
        if (d.budgets.isNotEmpty) ...[
          sectionTitle('Anggaran'),
          pw.Table(
            border: pw.TableBorder(
                horizontalInside: pw.BorderSide(color: _border, width: 0.5)),
            columnWidths: {
              0: const pw.FlexColumnWidth(1.4),
              1: const pw.FlexColumnWidth(),
              2: const pw.FlexColumnWidth(),
              3: const pw.FlexColumnWidth(),
              4: const pw.FixedColumnWidth(44),
            },
            children: [
              pw.TableRow(
                decoration: pw.BoxDecoration(color: _soft),
                children: [
                  cell('Kategori', isBold: true),
                  cell('Anggaran', isBold: true, align: pw.TextAlign.right),
                  cell('Terpakai', isBold: true, align: pw.TextAlign.right),
                  cell('Sisa', isBold: true, align: pw.TextAlign.right),
                  cell('%', isBold: true, align: pw.TextAlign.right),
                ],
              ),
              for (final b in d.budgets)
                pw.TableRow(children: [
                  cell(b.category.name),
                  cell(formatRupiah(b.limit), align: pw.TextAlign.right),
                  cell(formatRupiah(b.spent), align: pw.TextAlign.right),
                  cell(
                      b.remaining >= 0
                          ? formatRupiah(b.remaining)
                          : '− ${formatRupiah(-b.remaining)}',
                      color: b.remaining < 0 ? _expense : null,
                      align: pw.TextAlign.right),
                  cell('${b.percent}%',
                      isBold: true,
                      color: _levelColor(b.level),
                      align: pw.TextAlign.right),
                ]),
            ],
          ),
        ],

        // ---------- Transaksi ----------
        sectionTitle('Daftar transaksi (${d.transactions.length})'),
        pw.Table(
          border: pw.TableBorder(
              horizontalInside: pw.BorderSide(color: _border, width: 0.5)),
          columnWidths: {
            0: const pw.FixedColumnWidth(48),
            1: const pw.FixedColumnWidth(80),
            2: const pw.FlexColumnWidth(),
            3: const pw.FixedColumnWidth(78),
            4: const pw.FixedColumnWidth(78),
          },
          children: [
            pw.TableRow(
              repeat: true,
              decoration: pw.BoxDecoration(color: _soft),
              children: [
                cell('Tanggal', isBold: true),
                cell('Kategori', isBold: true),
                cell('Catatan', isBold: true),
                cell('Masuk', isBold: true, align: pw.TextAlign.right),
                cell('Keluar', isBold: true, align: pw.TextAlign.right),
              ],
            ),
            for (final t in d.transactions)
              pw.TableRow(children: [
                cell(dayFmt.format(t.tx.date)),
                cell(t.category.name),
                cell(t.tx.note ?? '', color: _muted),
                cell(
                    t.tx.type == TxType.income ? formatRupiah(t.tx.amount) : '',
                    color: _income,
                    align: pw.TextAlign.right),
                cell(
                    t.tx.type == TxType.expense
                        ? formatRupiah(t.tx.amount)
                        : '',
                    color: _expense,
                    align: pw.TextAlign.right),
              ]),
            pw.TableRow(
              decoration: pw.BoxDecoration(color: _soft),
              children: [
                cell('Total', isBold: true),
                cell(''),
                cell(''),
                cell(formatRupiah(d.income),
                    isBold: true, color: _income, align: pw.TextAlign.right),
                cell(formatRupiah(d.expense),
                    isBold: true, color: _expense, align: pw.TextAlign.right),
              ],
            ),
          ],
        ),
      ],
    ),
  );
  return doc.save();
}

/// Jumlah transaksi dalam satu bulan.
class MonthCount {
  const MonthCount(this.month, this.count);

  /// Selalu tanggal 1 bulan itu.
  final DateTime month;
  final int count;
}

/// Kelompokkan tanggal transaksi per periode bulan, terbaru dulu.
List<MonthCount> countByMonth(Iterable<DateTime> dates, {int startDay = 1}) {
  final counts = <DateTime, int>{};
  for (final d in dates) {
    final m = periodOf(d, startDay);
    counts[m] = (counts[m] ?? 0) + 1;
  }
  final months = counts.keys.toList()..sort((a, b) => b.compareTo(a));
  return [for (final m in months) MonthCount(m, counts[m]!)];
}
