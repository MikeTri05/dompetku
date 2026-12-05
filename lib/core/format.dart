import 'package:intl/intl.dart';

import 'period.dart';

final _rupiah =
    NumberFormat.currency(locale: 'id_ID', symbol: 'Rp ', decimalDigits: 0);

/// 1380000 -> "Rp 1.380.000"
String formatRupiah(int amount) => _rupiah.format(amount);

/// 3120000 -> "3,12 jt", 450000 -> "450 rb"
String formatCompact(int amount) {
  // Bulatkan dulu baru pilih satuan, agar 999.500 tidak tampil "1.000 rb".
  if (amount >= 1000) {
    final k = (amount / 1000).round();
    if (k < 1000) return '${NumberFormat('#,##0', 'id_ID').format(k)} rb';
    return '${NumberFormat('#,##0.##', 'id_ID').format(amount / 1000000)} jt';
  }
  return amount.toString();
}

/// "Desember 2026"
String formatMonth(DateTime month) =>
    DateFormat('MMMM y', 'id_ID').format(month);

/// "Mak" untuk "Makan" — inisial dua huruf untuk badge kategori.
String initials(String name) {
  final parts =
      name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
  if (parts.isEmpty) return '?';
  if (parts.length == 1) {
    final w = parts.first;
    return (w.length >= 2 ? w.substring(0, 2) : w).toUpperCase();
  }
  return (parts[0][0] + parts[1][0]).toUpperCase();
}

DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

/// True jika [month] adalah periode yang sedang berjalan (lihat period.dart).
bool isCurrentMonth(DateTime month, {DateTime? now, int startDay = 1}) {
  final p = periodOf(now ?? DateTime.now(), startDay);
  return month.year == p.year && month.month == p.month;
}

/// Label grup tanggal di Riwayat: "Hari ini · 1 Des", "Kemarin · 30 Nov", "28 Nov".
String dayLabel(DateTime day, {DateTime? now}) {
  final today = dateOnly(now ?? DateTime.now());
  final d = dateOnly(day);
  final short = DateFormat('d MMM', 'id_ID').format(d);
  if (d == today) return 'Hari ini · $short';
  // Pakai aritmetika kalender, bukan Duration(days: 1), agar aman saat pergantian DST.
  if (d == DateTime(today.year, today.month, today.day - 1)) {
    return 'Kemarin · $short';
  }
  return short;
}
