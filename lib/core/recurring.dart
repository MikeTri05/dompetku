import 'dart:math' as math;

const kRecurringHour = 7;

const kMaxCatchUp = 120;

DateTime occurrenceDate(DateTime firstDate, int index) {
  final y = firstDate.year;
  final m = firstDate.month + index;
  final lastDay = DateTime(y, m + 1, 0).day;
  return DateTime(y, m, math.min(firstDate.day, lastDay), kRecurringHour);
}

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

String scheduleLabel(DateTime firstDate) {
  final day = firstDate.day;
  return day >= 29
      ? 'Setiap tanggal $day (atau hari terakhir bulan)'
      : 'Setiap tanggal $day';
}
