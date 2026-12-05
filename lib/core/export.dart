import 'dart:convert';
import 'dart:typed_data';

import 'package:intl/intl.dart';

import '../data/database.dart';

/// Pemisah kolom CSV. Excel berbahasa Indonesia memakai `;` sebagai pemisah
/// daftar (karena `,` adalah pemisah desimal), jadi file langsung terbuka
/// per kolom. Google Sheets mendeteksinya otomatis.
const kCsvSeparator = ';';

const _csvHeader = [
  'Tanggal',
  'Jam',
  'Jenis',
  'Kategori',
  'Nominal',
  'Catatan'
];

/// Escape satu sel CSV (RFC 4180) dan cegah "formula injection": teks yang
/// diawali = + - @ akan dijalankan sebagai rumus oleh Excel/Sheets.
String csvCell(String value) {
  var v = value;
  if (v.isNotEmpty && '=+-@\t\r'.contains(v[0])) v = "'$v";
  final needsQuote = v.contains(kCsvSeparator) ||
      v.contains('"') ||
      v.contains('\n') ||
      v.contains('\r');
  return needsQuote ? '"${v.replaceAll('"', '""')}"' : v;
}

/// CSV transaksi, urut dari yang terlama. Nominal ditulis sebagai angka bulat
/// tanpa pemisah ribuan agar bisa langsung dijumlahkan di spreadsheet.
String buildTransactionsCsv(List<TxWithCategory> items) {
  final sorted = [...items]..sort((a, b) {
      final c = a.tx.date.compareTo(b.tx.date);
      return c != 0 ? c : a.tx.id.compareTo(b.tx.id);
    });
  final date = DateFormat('yyyy-MM-dd');
  final time = DateFormat('HH:mm');
  final lines = <String>[
    _csvHeader.join(kCsvSeparator),
    for (final i in sorted)
      [
        date.format(i.tx.date),
        time.format(i.tx.date),
        i.tx.type == TxType.income ? 'Pemasukan' : 'Pengeluaran',
        csvCell(i.category.name),
        '${i.tx.amount}',
        csvCell(i.tx.note ?? ''),
      ].join(kCsvSeparator),
  ];
  // CRLF: baris baru standar CSV, dibaca benar oleh Excel di Windows.
  return '${lines.join('\r\n')}\r\n';
}

/// Teks -> byte UTF-8 dengan BOM, agar Excel tidak salah membaca huruf
/// non-ASCII (mis. emoji atau "é" di catatan).
Uint8List utf8WithBom(String text) =>
    Uint8List.fromList([0xEF, 0xBB, 0xBF, ...utf8.encode(text)]);

/// "dompetku-transaksi-2026-12.csv", "dompetku-transaksi-semua-2026-12-05.csv"
String csvFileName({DateTime? month, required DateTime now}) => month != null
    ? 'dompetku-transaksi-${DateFormat('yyyy-MM').format(month)}.csv'
    : 'dompetku-transaksi-semua-${DateFormat('yyyy-MM-dd').format(now)}.csv';

String backupFileName(DateTime now) =>
    'dompetku-backup-${DateFormat('yyyy-MM-dd-HHmm').format(now)}.json';
