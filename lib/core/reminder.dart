import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// Pengingat harian untuk mencatat transaksi (notifikasi lokal terjadwal).
/// Hanya tersedia di Android & iOS.
class ReminderService {
  ReminderService._();

  static const _id = 1;
  static final _plugin = FlutterLocalNotificationsPlugin();
  static Future<void>? _init;

  static bool get supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  static Future<void> _ensureInit() => _init ??= () async {
        tzdata.initializeTimeZones();
        try {
          final info = await FlutterTimezone.getLocalTimezone();
          tz.setLocalLocation(tz.getLocation(info.identifier));
        } catch (_) {
          // Zona tidak dikenali: pakai WIB, zona mayoritas pengguna.
          tz.setLocalLocation(tz.getLocation('Asia/Jakarta'));
        }
        await _plugin.initialize(
          settings: const InitializationSettings(
            android: AndroidInitializationSettings('@mipmap/ic_launcher'),
            iOS: DarwinInitializationSettings(
              requestAlertPermission: false,
              requestBadgePermission: false,
              requestSoundPermission: false,
            ),
          ),
        );
      }();

  /// Minta izin notifikasi. True jika diizinkan.
  static Future<bool> requestPermission() async {
    if (!supported) return false;
    await _ensureInit();
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (android != null) {
      return await android.requestNotificationsPermission() ?? false;
    }
    final ios = _plugin.resolvePlatformSpecificImplementation<
        IOSFlutterLocalNotificationsPlugin>();
    return await ios?.requestPermissions(
            alert: true, badge: true, sound: true) ??
        false;
  }

  /// Jadwalkan (atau ganti) pengingat setiap hari pada [minutes] menit
  /// setelah tengah malam.
  static Future<void> schedule(int minutes) async {
    if (!supported) return;
    await _ensureInit();
    final now = tz.TZDateTime.now(tz.local);
    var at = tz.TZDateTime(
        tz.local, now.year, now.month, now.day, minutes ~/ 60, minutes % 60);
    if (!at.isAfter(now)) {
      at = tz.TZDateTime(tz.local, now.year, now.month, now.day + 1,
          minutes ~/ 60, minutes % 60);
    }
    await _plugin.zonedSchedule(
      id: _id,
      scheduledDate: at,
      title: 'Sudah mencatat hari ini?',
      body: 'Luangkan sebentar untuk mencatat pemasukan & pengeluaranmu.',
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          'pengingat_harian',
          'Pengingat harian',
          channelDescription: 'Pengingat untuk mencatat transaksi setiap hari',
          importance: Importance.defaultImportance,
        ),
        iOS: DarwinNotificationDetails(),
      ),
      // Tidak butuh izin alarm tepat waktu; selisih beberapa menit tidak masalah.
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      matchDateTimeComponents: DateTimeComponents.time,
    );
  }

  static Future<void> cancel() async {
    if (!supported) return;
    await _ensureInit();
    await _plugin.cancel(id: _id);
  }
}
