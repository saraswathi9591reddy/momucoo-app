import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Native Android AlarmClock + Heads-Up Notification + Alarm Ringtone + Voice TTS bridge.
/// Uses zero external plugins — calls Android AlarmManager, NotificationManager,
/// RingtoneManager, and TextToSpeech directly via MethodChannel.
class AlarmService {
  AlarmService._();

  static const MethodChannel _channel = MethodChannel('com.momucoo.momucoo/alarms');

  static bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Requests Android 13+ POST_NOTIFICATIONS permission and creates the alarm channel.
  static Future<bool> requestPermissions() async {
    if (!_isAndroid) return false;
    try {
      final res = await _channel.invokeMethod<bool>('requestPermissions');
      return res ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Computes the next DateTime matching [hour] (0-23) and [minute] (0-59).
  /// If that time has already passed today, returns tomorrow's date.
  static DateTime nextTriggerDateTime(int hour, int minute) {
    final now = DateTime.now();
    var target = DateTime(now.year, now.month, now.day, hour, minute);
    if (!target.isAfter(now.add(const Duration(seconds: 2)))) {
      target = target.add(const Duration(days: 1));
    }
    return target;
  }

  /// Human-readable countdown like "in 2h 15m" or "in 10s".
  static String formatCountdown(DateTime target) {
    final diff = target.difference(DateTime.now());
    if (diff.inSeconds <= 0) return 'now';
    if (diff.inSeconds < 60) return 'in ${diff.inSeconds}s';
    final totalMinutes = diff.inMinutes;
    if (totalMinutes < 60) return 'in ${totalMinutes}m';
    final h = totalMinutes ~/ 60;
    final m = totalMinutes % 60;
    return m == 0 ? 'in ${h}h' : 'in ${h}h ${m}m';
  }

  /// Schedules an exact daily AlarmClock alarm (fires even when app is closed / screen locked).
  static Future<DateTime?> scheduleDailyAlarm({
    required int id,
    required String title,
    required String body,
    required int hour,
    required int minute,
  }) async {
    final target = nextTriggerDateTime(hour, minute);
    if (!_isAndroid) return target;
    try {
      await _channel.invokeMethod<int>('scheduleAlarm', {
        'id': id,
        'title': title,
        'body': body,
        'hour': hour,
        'minute': minute,
        'repeatDaily': true,
        'triggerAtMillis': target.millisecondsSinceEpoch,
      });
      return target;
    } catch (_) {
      return null;
    }
  }

  /// Schedules a one-shot exact alarm [seconds] from now (useful to test with app closed/locked).
  static Future<DateTime?> scheduleInSeconds({
    required int id,
    required String title,
    required String body,
    required int seconds,
  }) async {
    final target = DateTime.now().add(Duration(seconds: seconds));
    if (!_isAndroid) return target;
    try {
      await _channel.invokeMethod<int>('scheduleAlarm', {
        'id': id,
        'title': title,
        'body': body,
        'hour': target.hour,
        'minute': target.minute,
        'repeatDaily': false,
        'triggerAtMillis': target.millisecondsSinceEpoch,
      });
      return target;
    } catch (_) {
      return null;
    }
  }

  /// Cancels a scheduled alarm and stops any active ringing for [id].
  static Future<void> cancelAlarm(int id) async {
    if (!_isAndroid) return;
    try {
      await _channel.invokeMethod<bool>('cancelAlarm', {'id': id});
    } catch (_) {}
  }

  /// Immediately fires the real Android heads-up popup notification + alarm sound + voice TTS.
  static Future<void> triggerNow({
    required int id,
    required String title,
    required String body,
  }) async {
    if (!_isAndroid) return;
    try {
      await _channel.invokeMethod<bool>('testAlarmNow', {
        'id': id,
        'title': title,
        'body': body,
      });
    } catch (_) {}
  }

  /// Stops active alarm ringtone, vibration, and spoken TTS.
  static Future<void> stopAlarm({int? id}) async {
    if (!_isAndroid) return;
    try {
      await _channel.invokeMethod<bool>('stopAlarm', {'id': id});
    } catch (_) {}
  }
}
