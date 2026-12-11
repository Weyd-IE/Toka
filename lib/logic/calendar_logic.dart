import '../logic/recurrence_engine.dart';
import '../models/calendar_event.dart';

class EventOccurrence {
  final CalendarEvent event;
  final DateTime startAt;
  final DateTime endAt;

  const EventOccurrence({
    required this.event,
    required this.startAt,
    required this.endAt,
  });

  bool spansDay(DateTime day) {
    final dayStart = DateTime(day.year, day.month, day.day);
    final dayEnd = dayStart.add(const Duration(days: 1));
    if (event.isAllDay) {
      final s = DateTime(startAt.year, startAt.month, startAt.day);
      final e = DateTime(endAt.year, endAt.month, endAt.day);
      return !dayStart.isBefore(s) && !dayStart.isAfter(e);
    }
    return startAt.isBefore(dayEnd) && !endAt.isBefore(dayStart);
  }
}

class CalendarEventPreset {
  final String title;
  final EventCategory category;
  final bool isAllDay;
  final Duration duration;
  final int? reminderMinutesBefore;

  const CalendarEventPreset({
    required this.title,
    required this.category,
    this.isAllDay = false,
    this.duration = const Duration(hours: 2),
    this.reminderMinutesBefore = 60,
  });
}

const List<CalendarEventPreset> kEventPresets = [
  CalendarEventPreset(
    title: 'Family Outing',
    category: EventCategory.outing,
    duration: Duration(hours: 3),
    reminderMinutesBefore: 60,
  ),
  CalendarEventPreset(
    title: 'Doctor Appointment',
    category: EventCategory.appointment,
    duration: Duration(hours: 1),
    reminderMinutesBefore: 60,
  ),
  CalendarEventPreset(
    title: 'School Event',
    category: EventCategory.school,
    duration: Duration(hours: 2),
    reminderMinutesBefore: 1440,
  ),
  CalendarEventPreset(
    title: 'Family Dinner',
    category: EventCategory.gathering,
    duration: Duration(hours: 2),
    reminderMinutesBefore: 30,
  ),
  CalendarEventPreset(
    title: 'Grocery & Shopping',
    category: EventCategory.shopping,
    duration: Duration(hours: 1, minutes: 30),
    reminderMinutesBefore: 30,
  ),
  CalendarEventPreset(
    title: 'Family Holiday',
    category: EventCategory.vacation,
    isAllDay: true,
    duration: Duration(days: 1),
    reminderMinutesBefore: 1440,
  ),
];

class CalendarLogic {
  const CalendarLogic._();

  static DateTime dateOnly(DateTime dt) => DateTime(dt.year, dt.month, dt.day);

  static DateTime _advanceDate(DateTime dt, EventRecurrence recurrence) {
    switch (recurrence) {
      case EventRecurrence.none:
        return dt;
      case EventRecurrence.daily:
        return DateTime(
          dt.year,
          dt.month,
          dt.day + 1,
          dt.hour,
          dt.minute,
          dt.second,
        );
      case EventRecurrence.weekly:
        return DateTime(
          dt.year,
          dt.month,
          dt.day + 7,
          dt.hour,
          dt.minute,
          dt.second,
        );
      case EventRecurrence.monthly:
        final nextMonth = dt.month == 12 ? 1 : dt.month + 1;
        final nextYear = dt.month == 12 ? dt.year + 1 : dt.year;
        final maxDay = RecurrenceEngine.daysInMonth(nextYear, nextMonth);
        return DateTime(
          nextYear,
          nextMonth,
          dt.day.clamp(1, maxDay),
          dt.hour,
          dt.minute,
          dt.second,
        );
      case EventRecurrence.yearly:
        final nextYear = dt.year + 1;
        final maxDay = RecurrenceEngine.daysInMonth(nextYear, dt.month);
        return DateTime(
          nextYear,
          dt.month,
          dt.day.clamp(1, maxDay),
          dt.hour,
          dt.minute,
          dt.second,
        );
    }
  }

  /// Expands single, multi-day, and recurring events into concrete occurrences
  /// overlapping `[rangeStart, rangeEnd]` (inclusive of rangeEnd day).
  static List<EventOccurrence> expandEventsForRange(
    List<CalendarEvent> events,
    DateTime rangeStart,
    DateTime rangeEnd,
  ) {
    final startBound = dateOnly(rangeStart);
    final endBound = dateOnly(rangeEnd).add(const Duration(days: 1));
    final result = <EventOccurrence>[];

    for (final event in events) {
      final duration = event.endAt.difference(event.startAt);
      final safeDuration = duration.isNegative ? Duration.zero : duration;

      if (event.recurrence == EventRecurrence.none) {
        if (event.startAt.isBefore(endBound) &&
            !event.endAt.isBefore(startBound)) {
          result.add(
            EventOccurrence(
              event: event,
              startAt: event.startAt,
              endAt: event.endAt,
            ),
          );
        }
        continue;
      }

      var curStart = event.startAt;
      final until = event.recurrenceUntil;
      var guard = 0;

      while (curStart.isBefore(endBound) && guard < 400) {
        if (until != null && curStart.isAfter(until)) break;
        final curEnd = curStart.add(safeDuration);
        if (!curEnd.isBefore(startBound)) {
          result.add(
            EventOccurrence(
              event: event,
              startAt: curStart,
              endAt: curEnd,
            ),
          );
        }
        curStart = _advanceDate(curStart, event.recurrence);
        guard++;
      }
    }

    result.sort((a, b) => a.startAt.compareTo(b.startAt));
    return result;
  }

  static List<EventOccurrence> occurrencesOnDay(
    List<EventOccurrence> occurrences,
    DateTime day,
  ) {
    return occurrences.where((o) => o.spansDay(day)).toList()
      ..sort((a, b) {
        if (a.event.isAllDay != b.event.isAllDay) {
          return a.event.isAllDay ? -1 : 1;
        }
        return a.startAt.compareTo(b.startAt);
      });
  }

  static List<EventOccurrence> upcomingOccurrences(
    List<CalendarEvent> events,
    DateTime now, {
    int daysAhead = 30,
    int limit = 20,
  }) {
    final today = dateOnly(now);
    final all = expandEventsForRange(
      events,
      today,
      today.add(Duration(days: daysAhead)),
    );
    final filtered = all
        .where((o) => o.event.isAllDay
            ? !dateOnly(o.endAt).isBefore(today)
            : !o.endAt.isBefore(now))
        .toList();
    if (filtered.length <= limit) return filtered;
    return filtered.sublist(0, limit);
  }
}
