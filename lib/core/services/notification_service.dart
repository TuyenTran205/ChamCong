import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

class DailyReminderPlanner {
  static const int attendanceHour = 9;
  static const int attendanceMinute = 0;
  static const int cashflowHour = 19;
  static const int cashflowMinute = 0;

  /// Computes the next daily occurrence strictly in the future relative to [now].
  static DateTime nextTriggerTime({
    required DateTime now,
    required int hour,
    required int minute,
  }) {
    var candidate = DateTime(now.year, now.month, now.day, hour, minute);
    if (!candidate.isAfter(now)) {
      candidate = candidate.add(const Duration(days: 1));
    }
    return candidate;
  }

  static List<DateTime> nextDailySlots({required DateTime now}) => [
        nextTriggerTime(now: now, hour: attendanceHour, minute: attendanceMinute),
        nextTriggerTime(now: now, hour: cashflowHour, minute: cashflowMinute),
      ];
}

abstract class INotificationService {
  Future<void> initialize();
  Future<bool> requestPermissionOnStartup();
  Future<List<DateTime>> syncReminders({required bool enabled});
  Future<bool> sendTestNotification();
  Future<void> showUpdateAvailableNotification({
    required String tagName,
    String? releaseNotes,
  });
}

class LocalNotificationService implements INotificationService {
  static const int _dailyAttendanceId = 100;
  static const int _dailyCashflowId = 200;
  static const String _channelId = 'timekeeping_reminders';
  static const String _channelName = 'Nhắc nhở Timekeeping';
  static const String _updateChannelId = 'timekeeping_updates';
  static const String _updateChannelName = 'Cập nhật ứng dụng';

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

      final androidPlugin = _plugin
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      await androidPlugin?.createNotificationChannel(
        const AndroidNotificationChannel(
          _channelId,
          _channelName,
          description: 'Nhắc chấm công 09:00 sáng và ghi thu chi tiêu 19:00 tối hàng ngày',
          importance: Importance.high,
          playSound: true,
          enableVibration: true,
        ),
      );
      await androidPlugin?.createNotificationChannel(
        const AndroidNotificationChannel(
          _updateChannelId,
          _updateChannelName,
          description: 'Thông báo khi có phiên bản Timekeeping mới trên GitHub',
          importance: Importance.high,
        ),
      );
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
      final canExact = await androidPlugin?.canScheduleExactNotifications() ?? false;
      if (!canExact) {
        await androidPlugin?.requestExactAlarmsPermission();
      }
      if (granted != null) return granted;
      return await androidPlugin?.areNotificationsEnabled() ?? true;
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

    final androidPlugin = _plugin
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    var canExact = false;
    try {
      canExact = await androidPlugin?.canScheduleExactNotifications() ?? false;
    } catch (_) {}
    final scheduleMode = canExact
        ? AndroidScheduleMode.exactAllowWhileIdle
        : AndroidScheduleMode.inexactAllowWhileIdle;

    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        _channelId,
        _channelName,
        channelDescription: 'Nhắc chấm công 09:00 sáng và ghi thu chi tiêu 19:00 tối hàng ngày',
        importance: Importance.high,
        priority: Priority.high,
        icon: '@mipmap/ic_launcher',
      ),
    );

    final scheduled = <DateTime>[];
    final nowTz = tz.TZDateTime.now(tz.local);

    // 1. Daily 09:00 AM Attendance reminder
    try {
      final nextAttendance = DailyReminderPlanner.nextTriggerTime(
        now: nowTz,
        hour: DailyReminderPlanner.attendanceHour,
        minute: DailyReminderPlanner.attendanceMinute,
      );
      final tzAttendance = tz.TZDateTime(
        tz.local,
        nextAttendance.year,
        nextAttendance.month,
        nextAttendance.day,
        nextAttendance.hour,
        nextAttendance.minute,
      );
      await _plugin.zonedSchedule(
        id: _dailyAttendanceId,
        title: 'Timekeeping · Chấm công 9h sáng',
        body: 'Đừng quên bấm chấm công và ghi nhận ngày công hôm nay nhé!',
        scheduledDate: tzAttendance,
        notificationDetails: details,
        androidScheduleMode: scheduleMode,
        matchDateTimeComponents: DateTimeComponents.time,
      );
      scheduled.add(nextAttendance);
    } catch (e) {
      debugPrint('Schedule 09:00 attendance failed: $e');
    }

    // 2. Daily 19:00 PM Cashflow reminder
    try {
      final nextCashflow = DailyReminderPlanner.nextTriggerTime(
        now: nowTz,
        hour: DailyReminderPlanner.cashflowHour,
        minute: DailyReminderPlanner.cashflowMinute,
      );
      final tzCashflow = tz.TZDateTime(
        tz.local,
        nextCashflow.year,
        nextCashflow.month,
        nextCashflow.day,
        nextCashflow.hour,
        nextCashflow.minute,
      );
      await _plugin.zonedSchedule(
        id: _dailyCashflowId,
        title: 'Timekeeping · Ghi thu chi 19h tối',
        body: 'Cuối ngày rồi — bạn đã ghi lại các khoản thu, chi tiêu hôm nay chưa?',
        scheduledDate: tzCashflow,
        notificationDetails: details,
        androidScheduleMode: scheduleMode,
        matchDateTimeComponents: DateTimeComponents.time,
      );
      scheduled.add(nextCashflow);
    } catch (e) {
      debugPrint('Schedule 19:00 cashflow failed: $e');
    }

    return scheduled;
  }

  @override
  Future<bool> sendTestNotification() async {
    await initialize();
    try {
      final androidPlugin = _plugin
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      var enabled = await androidPlugin?.areNotificationsEnabled() ?? true;
      if (!enabled) {
        enabled = await androidPlugin?.requestNotificationsPermission() ?? false;
      }
      if (!enabled) return false;

      await _plugin.show(
        id: 999,
        title: 'Timekeeping · Kiểm tra thông báo',
        body: 'Lịch nhắc chấm công 09:00 sáng & ghi thu chi 19:00 tối đã hoạt động!',
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            _channelId,
            _channelName,
            importance: Importance.high,
            priority: Priority.high,
            icon: '@mipmap/ic_launcher',
          ),
        ),
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> showUpdateAvailableNotification({
    required String tagName,
    String? releaseNotes,
  }) async {
    await initialize();
    final notesSummary = (releaseNotes ?? '').trim().replaceAll(RegExp(r'\s+'), ' ');
    final body = notesSummary.isNotEmpty
        ? 'Đã có phiên bản $tagName: $notesSummary'
        : 'Đã có phiên bản $tagName trên GitHub. Mở Cài đặt → Hệ thống để cập nhật và giữ nguyên dữ liệu.';
    try {
      await _plugin.show(
        id: 950,
        title: 'Timekeeping · Có bản cập nhật mới $tagName',
        body: body,
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            _updateChannelId,
            _updateChannelName,
            channelDescription: 'Thông báo khi có phiên bản Timekeeping mới trên GitHub',
            importance: Importance.high,
            priority: Priority.high,
            icon: '@mipmap/ic_launcher',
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
  Future<bool> sendTestNotification() async => true;

  @override
  Future<void> showUpdateAvailableNotification({
    required String tagName,
    String? releaseNotes,
  }) async {}

  @override
  Future<List<DateTime>> syncReminders({required bool enabled}) async =>
      enabled ? DailyReminderPlanner.nextDailySlots(now: DateTime.now()) : const [];
}
