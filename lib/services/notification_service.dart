import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:intl/intl.dart';
import 'package:timezone/data/latest_10y.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../logic/calendar_logic.dart';
import '../logic/recurrence_engine.dart';
import '../models/calendar_event.dart';
import '../models/chore_task.dart';

class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _initialized = false;

  static const _nagChannelId = 'toka_persistent_nag';
  static const _nagChannelName = 'Active Chores & Events (Persistent)';
  static const _alertChannelId = 'toka_scheduled_alerts';
  static const _alertChannelName = 'Chore & Event Alerts';

  static const _persistentChoreNagId = 100001;
  static const _persistentEventNagId = 100002;
  static const _weeklySummaryId = 990001;

  static final DateFormat _timeFmt = DateFormat('h:mm a');

  final Set<String> _endedEventNotifiedKeys = {};

  Future<void> init({String? timezoneName}) async {
    if (_initialized) return;
    tz_data.initializeTimeZones();
    _configureLocalTimezone(timezoneName);

    try {
      const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
      const settings = InitializationSettings(android: androidInit);
      await _plugin.initialize(settings: settings);

      final androidImpl = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      await androidImpl?.createNotificationChannel(
        const AndroidNotificationChannel(
          _nagChannelId,
          _nagChannelName,
          description:
              'Persistent reminders for pending chores and ongoing/upcoming events',
          importance: Importance.high,
        ),
      );
      await androidImpl?.createNotificationChannel(
        const AndroidNotificationChannel(
          _alertChannelId,
          _alertChannelName,
          description:
              'Scheduled alerts for chore deadlines and family calendar events',
          importance: Importance.max,
        ),
      );

      _initialized = true;
    } catch (_) {
      // Safe no-op in headless widget tests without platform plugin.
    }
  }

  /// Resolves a usable `tz.Location` matching either a valid IANA name or the
  /// device's real UTC offset so scheduled notifications never drift to UTC.
  void _configureLocalTimezone(String? timezoneName) {
    if (timezoneName != null && timezoneName.isNotEmpty) {
      try {
        tz.setLocalLocation(tz.getLocation(timezoneName));
        return;
      } catch (_) {}
    }

    final offset = DateTime.now().timeZoneOffset;
    for (final loc in tz.timeZoneDatabase.locations.values) {
      if (loc.currentTimeZone.offset == offset) {
        tz.setLocalLocation(loc);
        return;
      }
    }
  }

  Future<void> requestPermissions() async {
    try {
      final androidImpl = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      await androidImpl?.requestNotificationsPermission();
      await androidImpl?.requestExactAlarmsPermission();
    } catch (_) {}
  }

  Future<void> cancelAll() async {
    if (!_initialized) return;
    try {
      await _plugin.cancelAll();
    } catch (_) {}
  }

  tz.TZDateTime _toTz(DateTime localDt) =>
      tz.TZDateTime.from(localDt.toUtc(), tz.local);

  /// Lightweight refresh for minute ticks: updates only the 1–2 persistent
  /// notifications (pending chores & ongoing/upcoming events) without
  /// re-scheduling dozens of future OS alarms.
  Future<void> refreshPersistentNags({
    required List<ChoreTask> tasks,
    required String memberUid,
    required List<String> allMemberUids,
    List<CalendarEvent> events = const [],
  }) async {
    if (!_initialized) await init();
    if (!_initialized) return;

    final nowLocal = DateTime.now();
    final todayStr = RecurrenceEngine.formatDate(nowLocal);

    await _updatePersistentChoreNag(
      tasks: tasks,
      memberUid: memberUid,
      allMemberUids: allMemberUids,
      now: nowLocal,
      todayStr: todayStr,
    );

    await _updatePersistentEventNotifications(
      events: events,
      memberUid: memberUid,
      now: nowLocal,
    );
  }

  Future<void> rescheduleForMember({
    required List<ChoreTask> tasks,
    required String memberUid,
    required List<String> allMemberUids,
    List<CalendarEvent> events = const [],
  }) async {
    if (!_initialized) await init();
    if (!_initialized) return;

    final nowLocal = DateTime.now();
    final nowTz = _toTz(nowLocal);
    final todayStr = RecurrenceEngine.formatDate(nowLocal);

    // 1. Update persistent nagging notification for pending/overdue chores.
    await _updatePersistentChoreNag(
      tasks: tasks,
      memberUid: memberUid,
      allMemberUids: allMemberUids,
      now: nowLocal,
      todayStr: todayStr,
    );

    // 2. Update persistent notification for upcoming / ongoing / ended events.
    await _updatePersistentEventNotifications(
      events: events,
      memberUid: memberUid,
      now: nowLocal,
    );

    // 3. Schedule future chore reminders (time windows, morning/evening nags).
    for (final task in tasks) {
      if (!task.isVisibleToMember(memberUid)) continue;
      if (task.isCompletedFor(memberUid, allMemberUids)) continue;
      if (task.status == TaskStatus.missed) continue;
      if (task.dueDateStr.compareTo(todayStr) < 0) continue;

      final due = RecurrenceEngine.parseDate(task.dueDateStr);
      final baseId = 200000 + ((task.id.hashCode & 0x0003FFFF) * 3);

      if (task.timeMode == TimeMode.anytimeToday) {
        final morning = _toTz(DateTime(due.year, due.month, due.day, 8, 0));
        if (morning.isAfter(nowTz)) {
          await _scheduleZoned(
            id: baseId,
            title: 'Chore for today',
            body: task.title,
            when: morning,
            ongoing: true,
          );
        }
        final evening = _toTz(DateTime(due.year, due.month, due.day, 20, 0));
        if (evening.isAfter(nowTz)) {
          await _scheduleZoned(
            id: baseId + 1,
            title: 'Still pending: ${task.title}',
            body: 'Finish before the day ends!',
            when: evening,
            ongoing: true,
          );
        }
      } else {
        if (task.windowStart != null && task.windowStart!.contains(':')) {
          final sp = task.windowStart!.split(':');
          final startDt = _toTz(
            DateTime(
              due.year,
              due.month,
              due.day,
              int.tryParse(sp[0]) ?? 16,
              int.tryParse(sp[1]) ?? 0,
            ),
          );
          if (startDt.isAfter(nowTz)) {
            await _scheduleZoned(
              id: baseId,
              title: 'Chore window open: ${task.title}',
              body: '${task.windowStart}–${task.windowEnd ?? ""}',
              when: startDt,
              ongoing: true,
            );
          }
        }
        final warnDt =
            _toTz(task.deadlineAt.subtract(const Duration(minutes: 15)));
        if (warnDt.isAfter(nowTz)) {
          await _scheduleZoned(
            id: baseId + 1,
            title: '15 minutes left: ${task.title}',
            body: 'Complete before the deadline!',
            when: warnDt,
            ongoing: true,
          );
        }
      }
    }

    // 4. Schedule future calendar event alerts (upcoming, started/ongoing, ended).
    await _scheduleCalendarAlerts(events, memberUid, nowLocal, nowTz);

    // 5. Weekly summary recap.
    await _scheduleWeeklySummary(tasks, memberUid, allMemberUids, nowLocal);
  }

  Future<void> _updatePersistentChoreNag({
    required List<ChoreTask> tasks,
    required String memberUid,
    required List<String> allMemberUids,
    required DateTime now,
    required String todayStr,
  }) async {
    final pendingToday = tasks.where((t) {
      if (!t.isVisibleToMember(memberUid)) return false;
      if (t.dueDateStr.compareTo(todayStr) > 0) return false;
      if (t.isCompletedFor(memberUid, allMemberUids)) return false;
      return true;
    }).toList();

    if (pendingToday.isEmpty) {
      try {
        await _plugin.cancel(id: _persistentChoreNagId);
      } catch (_) {}
      return;
    }

    final overdueCount =
        pendingToday.where((t) => now.isAfter(t.deadlineAt)).length;
    var remainingUnits = 0;
    final summaries = <String>[];
    for (final t in pendingToday) {
      if (t.isMultiRound) {
        final left =
            (t.dailyTargetCount - t.roundCompletions.length).clamp(1, t.dailyTargetCount);
        remainingUnits += left;
        summaries.add(
          '${t.title} (${t.roundCompletions.length}/${t.dailyTargetCount})',
        );
      } else {
        remainingUnits += 1;
        summaries.add(t.title);
      }
    }

    final title = overdueCount > 0
        ? 'Overdue! $remainingUnits chore${remainingUnits == 1 ? '' : 's'} left today'
        : '$remainingUnits chore${remainingUnits == 1 ? '' : 's'} left today';
    final body = summaries.take(4).join(' · ') +
        (summaries.length > 4 ? ' +${summaries.length - 4} more' : '');

    await _showPersistent(
      id: _persistentChoreNagId,
      title: title,
      body: body,
      ongoing: true,
      onlyAlertOnce: true,
    );
  }

  Future<void> _updatePersistentEventNotifications({
    required List<CalendarEvent> events,
    required String memberUid,
    required DateTime now,
  }) async {
    if (events.isEmpty) {
      try {
        await _plugin.cancel(id: _persistentEventNagId);
      } catch (_) {}
      return;
    }

    final windowOccs = CalendarLogic.expandEventsForRange(
      events,
      now.subtract(const Duration(days: 1)),
      now.add(const Duration(days: 2)),
    );

    final ongoing = <EventOccurrence>[];
    final upcomingSoon = <EventOccurrence>[];
    final recentlyEnded = <EventOccurrence>[];

    for (final occ in windowOccs) {
      final ev = occ.event;
      if (!ev.isParticipant(memberUid)) continue;
      if (ev.attendance[memberUid] == AttendanceStatus.declined) continue;

      if (!now.isBefore(occ.startAt) && !now.isAfter(occ.endAt)) {
        ongoing.add(occ);
      } else if (occ.startAt.isAfter(now)) {
        final reminderMins = ev.reminderMinutesBefore ?? 60;
        final minsUntil = occ.startAt.difference(now).inMinutes;
        if (minsUntil <= reminderMins) {
          upcomingSoon.add(occ);
        }
      } else if (now.isAfter(occ.endAt) &&
          now.difference(occ.endAt).inMinutes <= 15) {
        recentlyEnded.add(occ);
      }
    }

    if (ongoing.isNotEmpty) {
      final first = ongoing.first;
      final extra =
          ongoing.length > 1 ? ' (+${ongoing.length - 1} more)' : '';
      final loc =
          first.event.location.isNotEmpty ? ' · ${first.event.location}' : '';
      await _showPersistent(
        id: _persistentEventNagId,
        title: 'Happening now: ${first.event.title}$extra',
        body: first.event.isAllDay
            ? 'All-day event$loc'
            : 'Ends at ${_timeFmt.format(first.endAt)}$loc',
        ongoing: true,
        onlyAlertOnce: true,
      );
    } else if (upcomingSoon.isNotEmpty) {
      final first = upcomingSoon.first;
      final mins = first.startAt.difference(now).inMinutes.clamp(1, 1440);
      final loc =
          first.event.location.isNotEmpty ? ' · ${first.event.location}' : '';
      await _showPersistent(
        id: _persistentEventNagId,
        title: 'Upcoming: ${first.event.title}',
        body: 'Starts in $mins min (${_timeFmt.format(first.startAt)})$loc',
        ongoing: true,
        onlyAlertOnce: true,
      );
    } else {
      try {
        await _plugin.cancel(id: _persistentEventNagId);
      } catch (_) {}
    }

    for (final occ in recentlyEnded) {
      final key = '${occ.event.id}_${occ.endAt.millisecondsSinceEpoch}';
      if (_endedEventNotifiedKeys.contains(key)) continue;
      _endedEventNotifiedKeys.add(key);
      final endId = 700000 + (key.hashCode & 0x0003FFFF);
      await _showPersistent(
        id: endId,
        title: 'Event ended: ${occ.event.title}',
        body: 'Finished at ${_timeFmt.format(occ.endAt)}',
        ongoing: false,
        onlyAlertOnce: false,
      );
    }
  }

  Future<void> _scheduleCalendarAlerts(
    List<CalendarEvent> events,
    String memberUid,
    DateTime nowLocal,
    tz.TZDateTime nowTz,
  ) async {
    if (events.isEmpty) return;
    final upcoming = CalendarLogic.upcomingOccurrences(
      events,
      nowLocal,
      daysAhead: 14,
      limit: 15,
    );

    for (final occ in upcoming) {
      final ev = occ.event;
      if (!ev.isParticipant(memberUid)) continue;
      if (ev.attendance[memberUid] == AttendanceStatus.declined) continue;

      final baseId = 500000 +
          (((ev.id.hashCode ^ occ.startAt.millisecondsSinceEpoch) & 0x0001FFFF) *
              3);
      final locSuffix = ev.location.isNotEmpty ? ' · ${ev.location}' : '';

      // 1. Upcoming reminder alert
      final mins = ev.reminderMinutesBefore ?? 30;
      final reminderDt = ev.isAllDay
          ? _toTz(
              DateTime(occ.startAt.year, occ.startAt.month, occ.startAt.day, 8, 0),
            )
          : _toTz(occ.startAt.subtract(Duration(minutes: mins)));
      if (reminderDt.isAfter(nowTz)) {
        await _scheduleZoned(
          id: baseId,
          title: 'Upcoming: ${ev.title}',
          body: ev.isAllDay
              ? 'All-day event today$locSuffix'
              : 'Starts at ${_timeFmt.format(occ.startAt)}$locSuffix',
          when: reminderDt,
          ongoing: true,
        );
      }

      // 2. Ongoing (event start) alert
      if (!ev.isAllDay) {
        final startTz = _toTz(occ.startAt);
        if (startTz.isAfter(nowTz)) {
          await _scheduleZoned(
            id: baseId + 1,
            title: 'Happening now: ${ev.title}',
            body: 'Ends at ${_timeFmt.format(occ.endAt)}$locSuffix',
            when: startTz,
            ongoing: true,
          );
        }

        // 3. Ended alert
        final endTz = _toTz(occ.endAt);
        if (endTz.isAfter(nowTz)) {
          await _scheduleZoned(
            id: baseId + 2,
            title: 'Event ended: ${ev.title}',
            body: 'Finished at ${_timeFmt.format(occ.endAt)}',
            when: endTz,
            ongoing: false,
          );
        }
      }
    }
  }

  Future<void> _scheduleWeeklySummary(
    List<ChoreTask> tasks,
    String memberUid,
    List<String> allMemberUids,
    DateTime nowLocal,
  ) async {
    final daysUntilSunday = (DateTime.sunday - nowLocal.weekday) % 7;
    var targetLocal = DateTime(
      nowLocal.year,
      nowLocal.month,
      nowLocal.day + daysUntilSunday,
      19,
      0,
    );
    if (!targetLocal.isAfter(nowLocal)) {
      targetLocal = targetLocal.add(const Duration(days: 7));
    }
    final mine = tasks.where((t) => t.isVisibleToMember(memberUid)).toList();
    final done =
        mine.where((t) => t.isCompletedFor(memberUid, allMemberUids)).length;
    await _scheduleZoned(
      id: _weeklySummaryId,
      title: 'Weekly Chore Recap',
      body: 'You have $done/${mine.length} chores completed. Tap to review.',
      when: _toTz(targetLocal),
      ongoing: false,
    );
  }

  Future<void> _showPersistent({
    required int id,
    required String title,
    required String body,
    required bool ongoing,
    required bool onlyAlertOnce,
  }) async {
    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        _nagChannelId,
        _nagChannelName,
        channelDescription:
            'Persistent reminders for pending chores and ongoing/upcoming events',
        importance: Importance.high,
        priority: Priority.high,
        ongoing: ongoing,
        autoCancel: !ongoing,
        onlyAlertOnce: onlyAlertOnce,
      ),
    );
    try {
      await _plugin.show(
        id: id,
        title: title,
        body: body,
        notificationDetails: details,
      );
    } catch (_) {}
  }

  Future<void> _scheduleZoned({
    required int id,
    required String title,
    required String body,
    required tz.TZDateTime when,
    required bool ongoing,
  }) async {
    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        _alertChannelId,
        _alertChannelName,
        channelDescription:
            'Scheduled alerts for chore deadlines and family calendar events',
        importance: Importance.max,
        priority: Priority.max,
        ongoing: ongoing,
        autoCancel: !ongoing,
      ),
    );
    try {
      await _plugin.zonedSchedule(
        id: id,
        title: title,
        body: body,
        scheduledDate: when,
        notificationDetails: details,
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      );
    } catch (_) {
      // Fallback to inexact if exact alarms are not permitted on this device.
      try {
        await _plugin.zonedSchedule(
          id: id,
          title: title,
          body: body,
          scheduledDate: when,
          notificationDetails: details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        );
      } catch (_) {}
    }
  }
}
