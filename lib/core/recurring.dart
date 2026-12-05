import 'dart:math' as math;

/// Jam pencatatan transaksi berulang (agar urut wajar di hari yang sama).
const kRecurringHour = 7;

/// Batas pengaman jumlah kejadian yang dicatat sekaligus per aturan
/// (mis. aplikasi tidak dibuka bertahun-tahun).
const kMaxCatchUp = 120;

/// Tanggal kejadian ke-[index] (0 = [firstDate]) untuk aturan bulanan.
/// Hari mengikuti [firstDate].day; bila bulan itu lebih pendek, dipakai hari
/// terakhirnya (31 Jan -> 28/29 Feb -> 31 Mar).
DateTime occurrenceDate(DateTime firstDate, int index) {
  final y = firstDate.year;
  final m = firstDate.month + index;
  final lastDay = DateTime(y, m + 1, 0).day;
  return DateTime(y, m, math.min(firstDate.day, lastDay), kRecurringHour);
}

/// Kejadian yang sudah jatuh tempo (tanggalnya <= hari ini) dan belum dicatat,
/// mulai dari indeks [generatedCount].
List<DateTime> dueOccurrences(
    {required DateTime firstDate,
    required int generatedCount,
    required DateTime now}) {
  final today = DateTime(now.year, now.month, now.day);
  final result = <DateTime>[];
  for (var i = generatedCount; result.length < kMaxCatchUp; i++) {
    final d = occurrenceDate(firstDate, i);
    if (DateTime(d.year, d.month, d.day).isAfter(today)) break;
    result.add(d);
  }
  return result;
}

/// Indeks kejadian pertama yang tanggalnya >= hari ini. Dipakai saat aturan
/// yang dijeda diaktifkan kembali: bulan-bulan yang terlewat tidak ditagih.
int firstIndexFromToday(
    {required DateTime firstDate,
    required int generatedCount,
    required DateTime now}) {
  final today = DateTime(now.year, now.month, now.day);
  var i = generatedCount;
  while (true) {
    final d = occurrenceDate(firstDate, i);
    if (!DateTime(d.year, d.month, d.day).isBefore(today)) return i;
    i++;
  }
}

/// "Setiap tanggal 25", "Setiap tanggal 31 (atau hari terakhir bulan)"
String scheduleLabel(DateTime firstDate) {
  final day = firstDate.day;
  return day >= 29
      ? 'Setiap tanggal $day (atau hari terakhir bulan)'
      : 'Setiap tanggal $day';
}
