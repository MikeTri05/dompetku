import 'package:intl/intl.dart';

const kMaxMonthStartDay = 28;

int clampStartDay(int day) => day.clamp(1, kMaxMonthStartDay);

DateTime periodStart(DateTime month, int startDay) =>
    DateTime(month.year, month.month, clampStartDay(startDay));

DateTime periodEnd(DateTime month, int startDay) =>
    DateTime(month.year, month.month + 1, clampStartDay(startDay));

DateTime periodOf(DateTime date, int startDay) =>
    date.day >= clampStartDay(startDay)
        ? DateTime(date.year, date.month)
        : DateTime(date.year, date.month - 1);

String? periodRangeLabel(DateTime month, int startDay) {
  if (clampStartDay(startDay) == 1) return null;
  final f = DateFormat('d MMM', 'id_ID');
  final start = periodStart(month, startDay);
  final last =
      DateTime(month.year, month.month + 1, clampStartDay(startDay) - 1);
  return '${f.format(start)} – ${f.format(last)}';
}
