import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../logic/recurrence_engine.dart';
import '../models/chore_task.dart';

class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _initialized = false;

  static const _channelId = 'chore_reminders';
  static const _channelName = 'Chore Reminders';
  static const _weeklySummaryId = 990001;

  Future<void> init({String? timezoneName}) async {
    if (_initialized) return;
    tz_data.initializeTimeZones();
    if (timezoneName != null && timezoneName.isNotEmpty) {
      try {
        tz.setLocalLocation(tz.getLocation(timezoneName));
      } catch (_) {}
    }

    try {
      const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
      const settings = InitializationSettings(android: androidInit);
      await _plugin.initialize(settings: settings);
      _initialized = true;
    } catch (_) {
      // Safe no-op in headless widget tests without platform plugin.
    }
  }

  Future<void> requestPermissions() async {
    try {
      final androidImpl = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      await androidImpl?.requestNotificationsPermission();
    } catch (_) {}
  }

  Future<void> rescheduleForMember({
    required List<ChoreTask> tasks,
    required String memberUid,
    required List<String> allMemberUids,
  }) async {
    if (!_initialized) await init();
    if (!_initialized) return;
    try {
      await _plugin.cancelAll();
    } catch (_) {
      return;
    }

    final now = tz.TZDateTime.now(tz.local);
    final todayStr = RecurrenceEngine.formatDate(now);

    for (final task in tasks) {
      if (!task.isVisibleToMember(memberUid)) continue;
      if (task.isCompletedFor(memberUid, allMemberUids)) continue;
      if (task.status == TaskStatus.missed) continue;
      if (task.dueDateStr.compareTo(todayStr) < 0) continue;

      final due = RecurrenceEngine.parseDate(task.dueDateStr);
      final baseId = task.id.hashCode & 0x00FFFFFF;

      if (task.timeMode == TimeMode.anytimeToday) {
        final morning = tz.TZDateTime(tz.local, due.year, due.month, due.day, 8, 0);
        if (morning.isAfter(now)) {
          await _scheduleZoned(
            id: baseId * 2,
            title: 'Chore for today',
            body: task.title,
            when: morning,
          );
        }
        final evening = tz.TZDateTime(tz.local, due.year, due.month, due.day, 20, 0);
        if (evening.isAfter(now)) {
          await _scheduleZoned(
            id: baseId * 2 + 1,
            title: 'Reminder: still pending',
            body: task.title,
            when: evening,
          );
        }
      } else {
        if (task.windowStart != null && task.windowStart!.contains(':')) {
          final sp = task.windowStart!.split(':');
          final startDt = tz.TZDateTime(
            tz.local,
            due.year,
            due.month,
            due.day,
            int.tryParse(sp[0]) ?? 16,
            int.tryParse(sp[1]) ?? 0,
          );
          if (startDt.isAfter(now)) {
            await _scheduleZoned(
              id: baseId * 2,
              title: 'Window open',
              body: '${task.title} (${task.windowStart}–${task.windowEnd ?? ""})',
              when: startDt,
            );
          }
        }
        final warnDt = tz.TZDateTime.from(
          task.deadlineAt.subtract(const Duration(minutes: 15)),
          tz.local,
        );
        if (warnDt.isAfter(now)) {
          await _scheduleZoned(
            id: baseId * 2 + 1,
            title: '15 minutes left!',
            body: task.title,
            when: warnDt,
          );
        }
      }
    }

    await _scheduleWeeklySummary(tasks, memberUid, allMemberUids, now);
  }

  Future<void> _scheduleWeeklySummary(
    List<ChoreTask> tasks,
    String memberUid,
    List<String> allMemberUids,
    tz.TZDateTime now,
  ) async {
    // Next Sunday at 19:00 local time
    final daysUntilSunday = (DateTime.sunday - now.weekday) % 7;
    var target = tz.TZDateTime(
      tz.local,
      now.year,
      now.month,
      now.day + daysUntilSunday,
      19,
      0,
    );
    if (!target.isAfter(now)) {
      target = target.add(const Duration(days: 7));
    }
    final mine = tasks.where((t) => t.isVisibleToMember(memberUid)).toList();
    final done =
        mine.where((t) => t.isCompletedFor(memberUid, allMemberUids)).length;
    await _scheduleZoned(
      id: _weeklySummaryId,
      title: 'Weekly Chore Recap',
      body: 'You have $done/${mine.length} chores completed. Tap to review.',
      when: target,
    );
  }

  Future<void> _scheduleZoned({
    required int id,
    required String title,
    required String body,
    required tz.TZDateTime when,
  }) async {
    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        _channelId,
        _channelName,
        channelDescription: 'Reminders for household chores and time windows',
        importance: Importance.high,
        priority: Priority.high,
      ),
    );
    try {
      await _plugin.zonedSchedule(
        id: id,
        title: title,
        body: body,
        scheduledDate: when,
        notificationDetails: details,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
    } catch (_) {
      // Safe no-op if platform notification scheduling isn't available in tests.
    }
  }
}
