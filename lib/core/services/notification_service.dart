import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

class RandomNotificationPlanner {
  /// Generates [days] random local DateTimes strictly between 06:00 and 23:59.
  static List<DateTime> pickRandomCashflowTimes({
    required DateTime now,
    int days = 7,
    Random? random,
  }) {
    final rng = random ?? Random();
    final slots = <DateTime>[];

    for (var offset = 0; offset < days; offset++) {
      final day = DateTime(now.year, now.month, now.day).add(Duration(days: offset));
      // Pick random minute from 06:00 (360) to 23:59 (1439)
      var totalMinutes = 6 * 60 + rng.nextInt(18 * 60);
      var candidate = DateTime(
        day.year,
        day.month,
        day.day,
        totalMinutes ~/ 60,
        totalMinutes % 60,
      );

      // If today's random slot is already in the past, either pick remaining window up to 23:59 or shift to day + days
      if (offset == 0 && !candidate.isAfter(now.add(const Duration(minutes: 1)))) {
        final nowMinutes = now.hour * 60 + now.minute;
        if (nowMinutes >= 6 * 60 && nowMinutes < 23 * 60 + 50) {
          final minAllowed = nowMinutes + 2;
          totalMinutes = minAllowed + rng.nextInt((23 * 60 + 59) - minAllowed + 1);
          candidate = DateTime(
            day.year,
            day.month,
            day.day,
            totalMinutes ~/ 60,
            totalMinutes % 60,
          );
        } else {
          final extraDay = DateTime(now.year, now.month, now.day).add(Duration(days: days));
          totalMinutes = 6 * 60 + rng.nextInt(18 * 60);
          candidate = DateTime(
            extraDay.year,
            extraDay.month,
            extraDay.day,
            totalMinutes ~/ 60,
            totalMinutes % 60,
          );
        }
      }
      slots.add(candidate);
    }

    slots.sort();
    return slots;
  }
}

abstract class INotificationService {
  Future<void> initialize();
  Future<bool> requestPermissionOnStartup();
  Future<List<DateTime>> syncReminders({required bool enabled});
  Future<void> sendTestNotification();
}

class LocalNotificationService implements INotificationService {
  static const int _dailyAttendanceId = 100;
  static const int _cashflowBaseId = 200;
  static const String _channelId = 'timekeeping_reminders';
  static const String _channelName = 'Nhắc nhở Timekeeping';

  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  bool _initialized = false;

  @override
  Future<void> initialize() async {
    if (_initialized) return;
    try {
      tz_data.initializeTimeZones();
      final tzInfo = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(tzInfo.identifier));
    } catch (_) {
      try {
        tz_data.initializeTimeZones();
        tz.setLocalLocation(tz.getLocation('Asia/Ho_Chi_Minh'));
      } catch (_) {}
    }

    try {
      const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
      const initSettings = InitializationSettings(android: androidInit);
      await _plugin.initialize(settings: initSettings);
      _initialized = true;
    } catch (e) {
      debugPrint('Notification init skipped: $e');
    }
  }

  @override
  Future<bool> requestPermissionOnStartup() async {
    await initialize();
    try {
      final androidPlugin = _plugin
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      final granted = await androidPlugin?.requestNotificationsPermission();
      await androidPlugin?.requestExactAlarmsPermission();
      return granted ?? true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<List<DateTime>> syncReminders({required bool enabled}) async {
    await initialize();
    try {
      await _plugin.cancelAll();
    } catch (_) {}

    if (!enabled) return const [];

    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        _channelId,
        _channelName,
        channelDescription: 'Nhắc nhở chấm công 8h sáng và cập nhật dòng tiền hàng ngày',
        importance: Importance.high,
        priority: Priority.high,
      ),
    );

    // 1. Daily 08:00 AM Attendance reminder
    try {
      final nowTz = tz.TZDateTime.now(tz.local);
      var next8Am = tz.TZDateTime(tz.local, nowTz.year, nowTz.month, nowTz.day, 8, 0);
      if (!next8Am.isAfter(nowTz)) {
        next8Am = next8Am.add(const Duration(days: 1));
      }
      await _plugin.zonedSchedule(
        id: _dailyAttendanceId,
        title: 'Timekeeping · Chấm công 8h sáng',
        body: 'Nhớ bấm vân tay và đánh dấu ngày công hôm nay nhé!',
        scheduledDate: next8Am,
        notificationDetails: details,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        matchDateTimeComponents: DateTimeComponents.time,
      );
    } catch (e) {
      debugPrint('Schedule 8am attendance failed: $e');
    }

    // 2. Random daily cashflow reminders between 06:00 and 23:59 (next 7 days)
    final randomSlots = RandomNotificationPlanner.pickRandomCashflowTimes(
      now: DateTime.now(),
      days: 7,
    );

    for (var i = 0; i < randomSlots.length; i++) {
      final slot = randomSlots[i];
      try {
        final tzSlot = tz.TZDateTime.from(slot, tz.local);
        await _plugin.zonedSchedule(
          id: _cashflowBaseId + i,
          title: 'Timekeeping · Cập nhật thu chi',
          body: 'Đến giờ thêm khoản thu chi hôm nay rồi — bạn vừa mua gì hay có khoản thu nào không?',
          scheduledDate: tzSlot,
          notificationDetails: details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        );
      } catch (e) {
        debugPrint('Schedule random cashflow #$i failed: $e');
      }
    }

    return randomSlots;
  }

  @override
  Future<void> sendTestNotification() async {
    await initialize();
    try {
      await _plugin.show(
        id: 999,
        title: 'Timekeeping · Kiểm tra thông báo',
        body: 'Thông báo chấm công 8h sáng và nhắc thu chi ngẫu nhiên đã sẵn sàng!',
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            _channelId,
            _channelName,
            importance: Importance.high,
            priority: Priority.high,
          ),
        ),
      );
    } catch (_) {}
  }
}

class NoopNotificationService implements INotificationService {
  @override
  Future<void> initialize() async {}

  @override
  Future<bool> requestPermissionOnStartup() async => true;

  @override
  Future<void> sendTestNotification() async {}

  @override
  Future<List<DateTime>> syncReminders({required bool enabled}) async =>
      enabled ? RandomNotificationPlanner.pickRandomCashflowTimes(now: DateTime.now()) : const [];
}
