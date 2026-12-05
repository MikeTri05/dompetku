import 'dart:io';
import 'dart:typed_data';

import 'package:dompetku/core/budget.dart';
import 'package:dompetku/core/report_pdf.dart';
import 'package:dompetku/data/database.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:pdf/widgets.dart' as pw;

pw.Font font(String weight) => pw.Font.ttf(ByteData.view(
    File('assets/google_fonts/PlusJakartaSans-$weight.ttf')
        .readAsBytesSync()
        .buffer));

CategoryEntry cat(int id, String name, int color,
        [TxType type = TxType.expense]) =>
    CategoryEntry(id: id, name: name, color: color, type: type);

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));

  final makan = cat(1, 'Makan', 0xFF5E9C93);
  final transport = cat(2, 'Transport', 0xFF7C93B5);
  final gaji = cat(3, 'Gaji', 0xFF5E9C93, TxType.income);

  MonthlyReportData sample({int extra = 0}) {
    var id = 0;
    TxWithCategory t(CategoryEntry c, int amount, int day, [String? note]) =>
        TxWithCategory(
            TxEntry(
                id: ++id,
                amount: amount,
                type: c.type,
                categoryId: c.id,
                date: DateTime(2026, 12, day, 9),
                note: note),
            c);
    final txs = [
      t(transport, 295000, 3, 'Bensin & tol'),
      t(gaji, 360000, 1, 'Gaji Desember'),
      t(makan, 85000, 5),
      for (var i = 0; i < extra; i++)
        t(makan, 1000 + i, 1 + i % 28, 'Jajan #$i'),
    ];
    final makanTotal = 85000 +
        [for (var i = 0; i < extra; i++) 1000 + i]
            .fold<int>(0, (a, b) => a + b);
    final totals = [
      CategoryTotal(
          id: 2, name: 'Transport', color: transport.color, total: 295000),
      CategoryTotal(
          id: 1, name: 'Makan', color: makan.color, total: makanTotal),
    ];
    return MonthlyReportData(
      month: DateTime(2026, 12),
      generatedAt: DateTime(2026, 12, 5, 14, 7),
      transactions: txs,
      expenseByCategory: totals,
      budgets: buildBudgetStatuses(
        budgets: const [
          BudgetEntry(categoryId: 2, amount: 250000),
          BudgetEntry(categoryId: 1, amount: 100000),
        ],
        expenseCategories: [makan, transport],
        totals: totals,
      ),
    );
  }

  test('ringkasan dihitung dari transaksi; urut terlama dulu', () {
    final d = sample();
    expect(d.income, 360000);
    expect(d.expense, 380000);
    expect(d.balance, -20000);
    expect(d.transactions.first.tx.note, 'Gaji Desember');
  });

  test('countByMonth: per bulan, terbaru dulu, lintas tahun', () {
    final r = countByMonth([
      DateTime(2026, 12, 1, 9),
      DateTime(2026, 12, 31, 23, 59),
      DateTime(2026, 11, 30),
      DateTime(2025, 12, 5),
      DateTime(2027, 1, 1),
    ]);
    expect(r.map((m) => m.month), [
      DateTime(2027, 1),
      DateTime(2026, 12),
      DateTime(2026, 11),
      DateTime(2025, 12),
    ]);
    expect(r.map((m) => m.count), [1, 2, 1, 1]);
    expect(countByMonth(const []), isEmpty);
  });

  test('nama file', () {
    expect(reportFileName(DateTime(2026, 12)), 'dompetku-laporan-2026-12.pdf');
  });

  test('menghasilkan PDF valid, termasuk banyak halaman', () async {
    final regular = font('Regular'), bold = font('Bold');
    final small =
        await buildMonthlyReportPdf(sample(), regular: regular, bold: bold);
    expect(String.fromCharCodes(small.take(5)), '%PDF-');

    final big = await buildMonthlyReportPdf(sample(extra: 60),
        regular: regular, bold: bold);
    expect(String.fromCharCodes(big.take(5)), '%PDF-');
    // Hitung halaman dari objek /Type /Page (bukan /Pages).
    final text = String.fromCharCodes(big);
    final pages = RegExp(r'/Type\s*/Page[^s]').allMatches(text).length;
    expect(pages, greaterThan(1));

    // Simpan contoh untuk diperiksa secara visual bila diminta.
    final out = Platform.environment['DOMPETKU_PDF_OUT'];
    if (out != null) {
      File('$out/laporan-contoh.pdf').writeAsBytesSync(small);
      File('$out/laporan-contoh-panjang.pdf').writeAsBytesSync(big);
    }
  });

  test('bulan tanpa pengeluaran & tanpa anggaran tetap bisa dibuat', () async {
    final d = MonthlyReportData(
      month: DateTime(2026, 11),
      generatedAt: DateTime(2026, 12, 5),
      transactions: const [],
      expenseByCategory: const [],
      budgets: const [],
    );
    final bytes = await buildMonthlyReportPdf(d,
        regular: font('Regular'), bold: font('Bold'));
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
  });
}
