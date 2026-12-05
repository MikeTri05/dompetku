import 'package:dompetku/core/budget.dart';
import 'package:dompetku/core/format.dart';
import 'package:dompetku/core/period.dart';
import 'package:dompetku/core/report_pdf.dart';
import 'package:dompetku/core/settings.dart';
import 'package:dompetku/data/database.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));

  group('periode bulanan', () {
    test('startDay 1 = bulan kalender', () {
      final m = DateTime(2026, 12);
      expect(periodStart(m, 1), DateTime(2026, 12, 1));
      expect(periodEnd(m, 1), DateTime(2027, 1, 1));
      expect(periodOf(DateTime(2026, 12, 31, 23), 1), m);
      expect(periodRangeLabel(m, 1), isNull);
    });

    test('startDay 25: 25 Des – 24 Jan, lintas tahun', () {
      final m = DateTime(2026, 12);
      expect(periodStart(m, 25), DateTime(2026, 12, 25));
      expect(periodEnd(m, 25), DateTime(2027, 1, 25));
      expect(periodOf(DateTime(2027, 1, 24, 23, 59), 25), m);
      expect(periodOf(DateTime(2027, 1, 25), 25), DateTime(2027, 1));
      expect(periodOf(DateTime(2026, 1, 3), 25), DateTime(2025, 12));
      expect(periodRangeLabel(m, 25), '25 Des – 24 Jan');
    });

    test('startDay di luar 1–28 dibatasi', () {
      expect(clampStartDay(0), 1);
      expect(clampStartDay(31), 28);
      // Februari tetap aman.
      expect(periodEnd(DateTime(2027, 1), 31), DateTime(2027, 2, 28));
    });

    test('isCurrentMonth & balanceContribution mengikuti periode', () {
      final now = DateTime(2027, 1, 10);
      expect(
          isCurrentMonth(DateTime(2026, 12), now: now, startDay: 25), isTrue);
      expect(
          isCurrentMonth(DateTime(2027, 1), now: now, startDay: 25), isFalse);
      expect(
          balanceContribution(
              type: TxType.expense,
              amount: 5000,
              date: DateTime(2027, 1, 10),
              month: DateTime(2026, 12),
              startDay: 25),
          -5000);
      expect(
          balanceContribution(
              type: TxType.expense,
              amount: 5000,
              date: DateTime(2027, 1, 10),
              month: DateTime(2026, 12)),
          0);
    });

    test('countByMonth mengelompokkan per periode', () {
      final r = countByMonth([
        DateTime(2026, 12, 24),
        DateTime(2026, 12, 25),
        DateTime(2027, 1, 24),
      ], startDay: 25);
      expect(r.map((m) => m.month), [DateTime(2026, 12), DateTime(2026, 11)]);
      expect(r.map((m) => m.count), [2, 1]);
    });
  });

  group('pengaturan', () {
    Future<ProviderContainer> make(Map<String, Object> initial) async {
      SharedPreferences.setMockInitialValues(initial);
      final prefs = await SharedPreferences.getInstance();
      final c = ProviderContainer(
          overrides: [sharedPrefsProvider.overrideWithValue(prefs)]);
      addTearDown(c.dispose);
      return c;
    }

    test('nilai bawaan & firstUse tersimpan', () async {
      final c = await make({});
      final s = c.read(settingsProvider);
      expect(s.darkMode, isFalse);
      expect(s.monthStartDay, 1);
      expect(s.reminderOn, isFalse);
      expect(s.reminderMinutes, kDefaultReminderMinutes);
      expect(s.introSeen, isFalse);
      expect(s.firstUse, isNotNull);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('firstUse'), isNotNull);
    });

    test('perubahan disimpan & nilai rusak diperbaiki', () async {
      final c = await make({'monthStartDay': 40, 'reminderMinutes': 99999});
      expect(c.read(settingsProvider).monthStartDay, 28);
      expect(c.read(settingsProvider).reminderMinutes, kDefaultReminderMinutes);

      final n = c.read(settingsProvider.notifier);
      await n.setDarkMode(true);
      await n.setMonthStartDay(25);
      await n.setReminder(on: true, minutes: 21 * 60 + 30);
      await n.markIntroSeen();
      expect(c.read(monthStartDayProvider), 25);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('darkMode'), isTrue);
      expect(prefs.getInt('monthStartDay'), 25);
      expect(prefs.getBool('reminderOn'), isTrue);
      expect(prefs.getInt('reminderMinutes'), 21 * 60 + 30);
      expect(prefs.getBool('introSeen'), isTrue);
    });
  });
}
