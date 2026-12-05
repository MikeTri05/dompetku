import 'package:dompetku/core/recurring.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('occurrenceDate', () {
    test('bulanan pada tanggal yang sama, lintas tahun', () {
      final first = DateTime(2026, 11, 25);
      expect(occurrenceDate(first, 0), DateTime(2026, 11, 25, 7));
      expect(occurrenceDate(first, 1), DateTime(2026, 12, 25, 7));
      expect(occurrenceDate(first, 2), DateTime(2027, 1, 25, 7));
    });

    test('tanggal 31 -> hari terakhir bulan pendek, lalu kembali ke 31', () {
      final first = DateTime(2027, 1, 31);
      expect(occurrenceDate(first, 1), DateTime(2027, 2, 28, 7));
      expect(occurrenceDate(first, 2), DateTime(2027, 3, 31, 7));
      expect(occurrenceDate(first, 3), DateTime(2027, 4, 30, 7));
      expect(occurrenceDate(DateTime(2028, 1, 30), 1),
          DateTime(2028, 2, 29, 7)); // kabisat
    });
  });

  group('dueOccurrences', () {
    test('belum jatuh tempo -> kosong', () {
      expect(
          dueOccurrences(
              firstDate: DateTime(2026, 12, 25),
              generatedCount: 0,
              now: DateTime(2026, 12, 24, 23, 59)),
          isEmpty);
    });

    test('hari H (jam berapa pun) sudah jatuh tempo', () {
      expect(
          dueOccurrences(
              firstDate: DateTime(2026, 12, 25),
              generatedCount: 0,
              now: DateTime(2026, 12, 25, 0, 1)),
          [DateTime(2026, 12, 25, 7)]);
    });

    test('mengejar bulan yang terlewat, tanpa mengulang yang sudah dicatat',
        () {
      final due = dueOccurrences(
          firstDate: DateTime(2026, 9, 1),
          generatedCount: 1, // Sep sudah
          now: DateTime(2026, 12, 5));
      expect(due, [
        DateTime(2026, 10, 1, 7),
        DateTime(2026, 11, 1, 7),
        DateTime(2026, 12, 1, 7),
      ]);
    });

    test('dibatasi kMaxCatchUp', () {
      final due = dueOccurrences(
          firstDate: DateTime(1990, 1, 1),
          generatedCount: 0,
          now: DateTime(2026, 12, 5));
      expect(due, hasLength(kMaxCatchUp));
    });
  });

  test('firstIndexFromToday: lewati bulan terlewat, hari ini ikut', () {
    final first = DateTime(2026, 6, 5);
    expect(
        firstIndexFromToday(
            firstDate: first,
            generatedCount: 2,
            now: DateTime(2026, 12, 5, 20)),
        6); // 5 Des = indeks 6
    expect(
        firstIndexFromToday(
            firstDate: first, generatedCount: 2, now: DateTime(2026, 12, 6)),
        7); // 5 Jan
    expect(
        firstIndexFromToday(
            firstDate: first, generatedCount: 9, now: DateTime(2026, 12, 6)),
        9); // tidak pernah mundur
  });

  test('scheduleLabel', () {
    expect(scheduleLabel(DateTime(2026, 12, 25)), 'Setiap tanggal 25');
    expect(scheduleLabel(DateTime(2026, 12, 31)),
        'Setiap tanggal 31 (atau hari terakhir bulan)');
  });
}
