import 'package:dompetku/core/format.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));

  test('format rupiah', () {
    expect(formatRupiah(1380000), 'Rp 1.380.000');
    expect(formatRupiah(0), 'Rp 0');
  });

  test('format ringkas', () {
    expect(formatCompact(3120000), '3,12 jt');
    expect(formatCompact(450000), '450 rb');
    // Regresi: dulu tampil "1.000 rb".
    expect(formatCompact(999500), '1 jt');
    expect(formatCompact(999999), '1 jt');
    expect(formatCompact(999499), '999 rb');
    expect(formatCompact(999), '999');
  });

  test('bulan berjalan', () {
    final now = DateTime(2026, 12, 5);
    expect(isCurrentMonth(DateTime(2026, 12), now: now), isTrue);
    expect(isCurrentMonth(DateTime(2026, 11), now: now), isFalse);
    expect(isCurrentMonth(DateTime(2025, 12), now: now), isFalse);
  });

  test('inisial kategori', () {
    expect(initials('Makan'), 'MA');
    expect(initials('Gaji asisten'), 'GA');
  });

  test('label hari', () {
    final now = DateTime(2026, 12, 1, 10);
    expect(
        dayLabel(DateTime(2026, 12, 1, 8), now: now), startsWith('Hari ini'));
    expect(dayLabel(DateTime(2026, 11, 30), now: now), startsWith('Kemarin'));
    // Lintas tahun.
    expect(dayLabel(DateTime(2025, 12, 31), now: DateTime(2026, 1, 1)),
        startsWith('Kemarin'));
    expect(dayLabel(DateTime(2026, 11, 29), now: now),
        isNot(startsWith('Kemarin')));
  });
}
