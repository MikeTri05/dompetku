import 'dart:convert';
import 'dart:typed_data';

import 'package:intl/intl.dart';

import '../data/database.dart';

const kCsvSeparator = ';';

const _csvHeader = [
  'Tanggal',
  'Jam',
  'Jenis',
  'Kategori',
  'Nominal',
  'Catatan'
];

String csvCell(String value) {
  var v = value;
  if (v.isNotEmpty && '=+-@\t\r'.contains(v[0])) v = "'$v";
  final needsQuote = v.contains(kCsvSeparator) ||
      v.contains('"') ||
      v.contains('\n') ||
      v.contains('\r');
  return needsQuote ? '"${v.replaceAll('"', '""')}"' : v;
}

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
  return '${lines.join('\r\n')}\r\n';
}

Uint8List utf8WithBom(String text) =>
    Uint8List.fromList([0xEF, 0xBB, 0xBF, ...utf8.encode(text)]);

String csvFileName({DateTime? month, required DateTime now}) => month != null
    ? 'dompetku-transaksi-${DateFormat('yyyy-MM').format(month)}.csv'
    : 'dompetku-transaksi-semua-${DateFormat('yyyy-MM-dd').format(now)}.csv';

String backupFileName(DateTime now) =>
    'dompetku-backup-${DateFormat('yyyy-MM-dd-HHmm').format(now)}.json';
