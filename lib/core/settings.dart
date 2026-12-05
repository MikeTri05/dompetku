import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'period.dart';

/// Preferensi pengguna yang disimpan di perangkat.
class AppSettings {
  const AppSettings({
    this.darkMode = false,
    this.monthStartDay = 1,
    this.reminderOn = false,
    this.reminderMinutes = kDefaultReminderMinutes,
    this.introSeen = false,
    this.guest = false,
    this.firstUse,
  });

  final bool darkMode;

  /// 1–28. Lihat period.dart.
  final int monthStartDay;

  final bool reminderOn;

  /// Jam pengingat harian sebagai menit sejak tengah malam.
  final int reminderMinutes;

  final bool introSeen;

  /// Memilih "Lanjut tanpa akun" (data hanya di perangkat).
  final bool guest;

  /// Pertama kali aplikasi dibuka di perangkat ini.
  final DateTime? firstUse;

  AppSettings copyWith({
    bool? darkMode,
    int? monthStartDay,
    bool? reminderOn,
    int? reminderMinutes,
    bool? introSeen,
    bool? guest,
  }) =>
      AppSettings(
        darkMode: darkMode ?? this.darkMode,
        monthStartDay: monthStartDay ?? this.monthStartDay,
        reminderOn: reminderOn ?? this.reminderOn,
        reminderMinutes: reminderMinutes ?? this.reminderMinutes,
        introSeen: introSeen ?? this.introSeen,
        guest: guest ?? this.guest,
        firstUse: firstUse,
      );
}

/// 20.00
const kDefaultReminderMinutes = 20 * 60;

const _kDark = 'darkMode';
const _kStartDay = 'monthStartDay';
const _kReminderOn = 'reminderOn';
const _kReminderMinutes = 'reminderMinutes';
const _kIntroSeen = 'introSeen';
const _kFirstUse = 'firstUse';
const _kGuest = 'guest';

/// Diisi di main() lewat override, setelah SharedPreferences dimuat.
final sharedPrefsProvider = Provider<SharedPreferences>(
    (ref) => throw UnimplementedError('sharedPrefsProvider belum di-override'));

class SettingsNotifier extends StateNotifier<AppSettings> {
  SettingsNotifier(this._prefs) : super(_load(_prefs));

  final SharedPreferences _prefs;

  static AppSettings _load(SharedPreferences p) {
    var firstUse = DateTime.tryParse(p.getString(_kFirstUse) ?? '');
    if (firstUse == null) {
      firstUse = DateTime.now();
      // Tidak perlu ditunggu; nilai di memori sudah benar.
      p.setString(_kFirstUse, firstUse.toIso8601String());
    }
    final minutes = p.getInt(_kReminderMinutes) ?? kDefaultReminderMinutes;
    return AppSettings(
      darkMode: p.getBool(_kDark) ?? false,
      monthStartDay: clampStartDay(p.getInt(_kStartDay) ?? 1),
      reminderOn: p.getBool(_kReminderOn) ?? false,
      reminderMinutes:
          minutes >= 0 && minutes < 24 * 60 ? minutes : kDefaultReminderMinutes,
      introSeen: p.getBool(_kIntroSeen) ?? false,
      guest: p.getBool(_kGuest) ?? false,
      firstUse: firstUse,
    );
  }

  Future<void> setDarkMode(bool v) async {
    state = state.copyWith(darkMode: v);
    await _prefs.setBool(_kDark, v);
  }

  Future<void> setMonthStartDay(int day) async {
    state = state.copyWith(monthStartDay: clampStartDay(day));
    await _prefs.setInt(_kStartDay, state.monthStartDay);
  }

  Future<void> setReminder({required bool on, int? minutes}) async {
    state = state.copyWith(reminderOn: on, reminderMinutes: minutes);
    await _prefs.setBool(_kReminderOn, on);
    await _prefs.setInt(_kReminderMinutes, state.reminderMinutes);
  }

  Future<void> setGuest(bool v) async {
    state = state.copyWith(guest: v);
    await _prefs.setBool(_kGuest, v);
  }

  Future<void> markIntroSeen() async {
    state = state.copyWith(introSeen: true);
    await _prefs.setBool(_kIntroSeen, true);
  }
}

final settingsProvider = StateNotifierProvider<SettingsNotifier, AppSettings>(
    (ref) => SettingsNotifier(ref.watch(sharedPrefsProvider)));

/// Tanggal mulai periode bulanan yang dipakai di seluruh aplikasi.
final monthStartDayProvider =
    Provider<int>((ref) => ref.watch(settingsProvider).monthStartDay);
