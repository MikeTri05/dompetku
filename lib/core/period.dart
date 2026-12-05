import 'package:intl/intl.dart';

/// Periode keuangan "bulanan" yang bisa dimulai pada tanggal 1–28.
///
/// Satu periode diberi label bulan tempat ia DIMULAI dan direpresentasikan
/// sebagai tanggal 1 bulan itu. Contoh dengan [startDay] 25: periode
/// "Desember 2026" = 25 Des 2026 s.d. 24 Jan 2027.
const kMaxMonthStartDay = 28;

int clampStartDay(int day) => day.clamp(1, kMaxMonthStartDay);

/// Awal periode berlabel [month] (inklusif).
DateTime periodStart(DateTime month, int startDay) =>
    DateTime(month.year, month.month, clampStartDay(startDay));

/// Akhir periode berlabel [month] (eksklusif) = awal periode berikutnya.
DateTime periodEnd(DateTime month, int startDay) =>
    DateTime(month.year, month.month + 1, clampStartDay(startDay));

/// Label (tanggal 1 bulan) periode yang memuat [date].
DateTime periodOf(DateTime date, int startDay) =>
    date.day >= clampStartDay(startDay)
        ? DateTime(date.year, date.month)
        : DateTime(date.year, date.month - 1);

/// "25 Des – 24 Jan"; null bila periode = bulan kalender (startDay 1).
String? periodRangeLabel(DateTime month, int startDay) {
  if (clampStartDay(startDay) == 1) return null;
  final f = DateFormat('d MMM', 'id_ID');
  final start = periodStart(month, startDay);
  // Hari terakhir = sehari sebelum awal periode berikutnya.
  final last =
      DateTime(month.year, month.month + 1, clampStartDay(startDay) - 1);
  return '${f.format(start)} – ${f.format(last)}';
}
