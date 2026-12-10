import 'package:timezone/timezone.dart' as tz;

import '../models/chore_task.dart';

class RolloverDecision {
  final bool shouldLogMissed;
  final String missedLogId;
  final TaskStatus nextStatus;
  final String nextDueDateStr;
  final DateTime nextDeadlineAt;
  final String nextAssignedTo;
  final int nextRotationIndex;

  const RolloverDecision({
    required this.shouldLogMissed,
    required this.missedLogId,
    required this.nextStatus,
    required this.nextDueDateStr,
    required this.nextDeadlineAt,
    required this.nextAssignedTo,
    required this.nextRotationIndex,
  });
}

class RecurrenceEngine {
  const RecurrenceEngine._();

  static DateTime parseDate(String yyyyMmDd) {
    final parts = yyyyMmDd.split('-');
    if (parts.length != 3) {
      final now = DateTime.now();
      return DateTime(now.year, now.month, now.day);
    }
    final y = int.tryParse(parts[0]) ?? DateTime.now().year;
    final m = int.tryParse(parts[1]) ?? 1;
    final d = int.tryParse(parts[2]) ?? 1;
    return DateTime(y, m, d);
  }

  static String formatDate(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static int daysInMonth(int year, int month) {
    // Day 0 of next month is the last day of `month`.
    return DateTime(year, month + 1, 0).day;
  }

  static DateTime computeDeadlineAt(
    String dueDateStr,
    TimeMode timeMode,
    String? windowEnd, {
    tz.Location? location,
  }) {
    final date = parseDate(dueDateStr);
    int hour = 23;
    int minute = 59;
    int second = 59;

    if (timeMode == TimeMode.timeWindow &&
        windowEnd != null &&
        windowEnd.contains(':')) {
      final parts = windowEnd.split(':');
      hour = (int.tryParse(parts[0]) ?? 23).clamp(0, 23);
      minute = (int.tryParse(parts[1]) ?? 59).clamp(0, 59);
      second = 0;
    }

    if (location != null) {
      return tz.TZDateTime(
        location,
        date.year,
        date.month,
        date.day,
        hour,
        minute,
        second,
      );
    }
    return DateTime(date.year, date.month, date.day, hour, minute, second);
  }

  static DateTime nextOccurrenceDate(
    DateTime currentDue,
    ScheduleType type, {
    int intervalDays = 14,
    List<int> daysOfWeek = const [],
  }) {
    final base = DateTime(currentDue.year, currentDue.month, currentDue.day);
    switch (type) {
      case ScheduleType.once:
        return base;
      case ScheduleType.daily:
        return base.add(const Duration(days: 1));
      case ScheduleType.weekly:
        if (daysOfWeek.isEmpty) {
          return base.add(const Duration(days: 7));
        }
        final sorted = ({...daysOfWeek.where((d) => d >= 1 && d <= 7)}.toList()
          ..sort());
        if (sorted.isEmpty) {
          return base.add(const Duration(days: 7));
        }
        for (var offset = 1; offset <= 7; offset++) {
          final candidate = base.add(Duration(days: offset));
          if (sorted.contains(candidate.weekday)) {
            return candidate;
          }
        }
        return base.add(const Duration(days: 7));
      case ScheduleType.biweekly:
        final step = intervalDays > 0 ? intervalDays : 14;
        return base.add(Duration(days: step));
      case ScheduleType.monthly:
        final nextMonth = base.month == 12 ? 1 : base.month + 1;
        final nextYear = base.month == 12 ? base.year + 1 : base.year;
        final maxDay = daysInMonth(nextYear, nextMonth);
        return DateTime(nextYear, nextMonth, base.day.clamp(1, maxDay));
      case ScheduleType.yearly:
        final nextYear = base.year + 1;
        final maxDay = daysInMonth(nextYear, base.month);
        return DateTime(nextYear, base.month, base.day.clamp(1, maxDay));
    }
  }

  static ({String assignedTo, int rotationIndex}) resolveNextAssignee(
    ChoreTask task,
    DateTime nextDue,
  ) {
    if (task.rotationMode == RotationMode.eachOccurrence &&
        task.rotationUids.isNotEmpty) {
      final nextIdx = (task.rotationIndex + 1) % task.rotationUids.length;
      return (assignedTo: task.rotationUids[nextIdx], rotationIndex: nextIdx);
    }
    if (task.rotationMode == RotationMode.byWeekday &&
        task.weekdayAssignees.isNotEmpty) {
      final mapped = task.weekdayAssignees[nextDue.weekday];
      if (mapped != null && mapped.isNotEmpty) {
        return (assignedTo: mapped, rotationIndex: task.rotationIndex);
      }
    }
    return (assignedTo: task.assignedTo, rotationIndex: task.rotationIndex);
  }

  static RolloverDecision? evaluateTaskRollover(
    ChoreTask task,
    DateTime now,
    List<String> allMemberUids, {
    tz.Location? location,
  }) {
    final today = DateTime(now.year, now.month, now.day);
    final todayStr = formatDate(today);
    final isRecurring = task.scheduleType != ScheduleType.once;
    final completed = task.isFullyCompleted(allMemberUids);

    // 1. Completed recurring task whose cycle date has passed -> reset for next occurrence.
    if (isRecurring && completed && task.dueDateStr.compareTo(todayStr) < 0) {
      var nextDate = nextOccurrenceDate(
        parseDate(task.dueDateStr),
        task.scheduleType,
        intervalDays: task.intervalDays,
        daysOfWeek: task.daysOfWeek,
      );
      while (nextDate.isBefore(today)) {
        nextDate = nextOccurrenceDate(
          nextDate,
          task.scheduleType,
          intervalDays: task.intervalDays,
          daysOfWeek: task.daysOfWeek,
        );
      }
      final nextStr = formatDate(nextDate);
      final nextDl = computeDeadlineAt(
        nextStr,
        task.timeMode,
        task.windowEnd,
        location: location,
      );
      final rot = resolveNextAssignee(task, nextDate);
      return RolloverDecision(
        shouldLogMissed: false,
        missedLogId: '${task.id}_${task.dueDateStr}_MISSED',
        nextStatus: TaskStatus.pending,
        nextDueDateStr: nextStr,
        nextDeadlineAt: nextDl,
        nextAssignedTo: rot.assignedTo,
        nextRotationIndex: rot.rotationIndex,
      );
    }

    // 2. Uncompleted task past its server/household deadline -> log MISSED and roll forward.
    if (!completed &&
        task.status == TaskStatus.pending &&
        now.isAfter(task.deadlineAt)) {
      if (!isRecurring) {
        return RolloverDecision(
          shouldLogMissed: true,
          missedLogId: '${task.id}_${task.dueDateStr}_MISSED',
          nextStatus: TaskStatus.missed,
          nextDueDateStr: task.dueDateStr,
          nextDeadlineAt: task.deadlineAt,
          nextAssignedTo: task.assignedTo,
          nextRotationIndex: task.rotationIndex,
        );
      }

      var nextDate = nextOccurrenceDate(
        parseDate(task.dueDateStr),
        task.scheduleType,
        intervalDays: task.intervalDays,
        daysOfWeek: task.daysOfWeek,
      );
      var guard = 0;
      while (nextDate.isBefore(today) && guard < 400) {
        nextDate = nextOccurrenceDate(
          nextDate,
          task.scheduleType,
          intervalDays: task.intervalDays,
          daysOfWeek: task.daysOfWeek,
        );
        guard++;
      }
      final nextStr = formatDate(nextDate);
      final nextDl = computeDeadlineAt(
        nextStr,
        task.timeMode,
        task.windowEnd,
        location: location,
      );
      final rot = resolveNextAssignee(task, nextDate);
      return RolloverDecision(
        shouldLogMissed: true,
        missedLogId: '${task.id}_${task.dueDateStr}_MISSED',
        nextStatus: TaskStatus.pending,
        nextDueDateStr: nextStr,
        nextDeadlineAt: nextDl,
        nextAssignedTo: rot.assignedTo,
        nextRotationIndex: rot.rotationIndex,
      );
    }

    return null;
  }

  static String formatCountdown(Duration remaining) {
    if (remaining.isNegative) return 'Overdue';
    if (remaining.inDays >= 1) return '${remaining.inDays}d left';
    if (remaining.inHours >= 1) {
      final mins = remaining.inMinutes % 60;
      return '${remaining.inHours}h ${mins}m left';
    }
    return '${remaining.inMinutes.clamp(1, 59)}m left';
  }
}
