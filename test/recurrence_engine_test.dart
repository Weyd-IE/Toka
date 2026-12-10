import 'package:flutter_test/flutter_test.dart';
import 'package:household_chores/logic/recurrence_engine.dart';
import 'package:household_chores/models/chore_task.dart';

void main() {
  group('RecurrenceEngine.nextOccurrenceDate', () {
    test('daily advances by 1 day', () {
      final next = RecurrenceEngine.nextOccurrenceDate(
        DateTime(2026, 12, 10),
        ScheduleType.daily,
      );
      expect(next, DateTime(2026, 12, 11));
    });

    test('weekly with daysOfWeek advances to next matching weekday', () {
      // 2026-12-10 is Thursday (4); days [1, 3, 5] -> Friday (5) = Dec 11
      final next = RecurrenceEngine.nextOccurrenceDate(
        DateTime(2026, 12, 10),
        ScheduleType.weekly,
        daysOfWeek: const [1, 3, 5],
      );
      expect(next, DateTime(2026, 12, 11));
    });

    test('monthly clamps Jan 31 to Feb 28 in non-leap year and Feb 29 in leap year', () {
      expect(
        RecurrenceEngine.nextOccurrenceDate(
          DateTime(2026, 1, 31),
          ScheduleType.monthly,
        ),
        DateTime(2026, 2, 28),
      );
      expect(
        RecurrenceEngine.nextOccurrenceDate(
          DateTime(2024, 1, 31),
          ScheduleType.monthly,
        ),
        DateTime(2024, 2, 29),
      );
    });

    test('yearly clamps Feb 29 to Feb 28', () {
      expect(
        RecurrenceEngine.nextOccurrenceDate(
          DateTime(2024, 2, 29),
          ScheduleType.yearly,
        ),
        DateTime(2025, 2, 28),
      );
    });
  });

  group('RecurrenceEngine rotation', () {
    test('ROTATE_BY_WEEKDAY assigns Mon-Tue, Wed-Thu, Fri-Sun correctly', () {
      final task = ChoreTask(
        id: 'dishes',
        title: 'Wash dishes',
        assignedTo: 'sib1',
        createdBy: 'mom',
        scheduleType: ScheduleType.daily,
        dueDateStr: '2026-12-08', // Tuesday
        deadlineAt: DateTime(2026, 12, 8, 23, 59),
        rotationMode: RotationMode.byWeekday,
        weekdayAssignees: const {
          1: 'sib1',
          2: 'sib1',
          3: 'sib2',
          4: 'sib2',
          5: 'sib3',
          6: 'sib3',
          7: 'sib3',
        },
      );

      // Next day is Wednesday (3) -> sib2
      final wed = RecurrenceEngine.resolveNextAssignee(
        task,
        DateTime(2026, 12, 9),
      );
      expect(wed.assignedTo, 'sib2');

      // Friday (5) -> sib3
      final fri = RecurrenceEngine.resolveNextAssignee(
        task,
        DateTime(2026, 12, 11),
      );
      expect(fri.assignedTo, 'sib3');
    });

    test('ROTATE_EACH_OCCURRENCE cycles through rotationUids', () {
      final task = ChoreTask(
        id: 'trash',
        title: 'Trash',
        assignedTo: 'sib1',
        createdBy: 'mom',
        scheduleType: ScheduleType.daily,
        dueDateStr: '2026-12-09',
        deadlineAt: DateTime(2026, 12, 9, 23, 59),
        rotationMode: RotationMode.eachOccurrence,
        rotationUids: const ['sib1', 'sib2', 'sib3'],
        rotationIndex: 0,
      );

      final next = RecurrenceEngine.resolveNextAssignee(
        task,
        DateTime(2026, 12, 10),
      );
      expect(next.assignedTo, 'sib2');
      expect(next.rotationIndex, 1);
    });
  });

  group('RecurrenceEngine.evaluateTaskRollover', () {
    test('completed daily task from yesterday resets to PENDING for today without missed log', () {
      final task = ChoreTask(
        id: 't1',
        title: 'Sweep',
        assignedTo: 'kid1',
        createdBy: 'mom',
        scheduleType: ScheduleType.daily,
        dueDateStr: '2026-12-09',
        deadlineAt: DateTime(2026, 12, 9, 23, 59, 59),
        status: TaskStatus.completed,
        completedBy: 'kid1',
      );

      final decision = RecurrenceEngine.evaluateTaskRollover(
        task,
        DateTime(2026, 12, 10, 8, 0),
        const ['mom', 'kid1'],
      );
      expect(decision, isNotNull);
      expect(decision!.shouldLogMissed, isFalse);
      expect(decision.nextStatus, TaskStatus.pending);
      expect(decision.nextDueDateStr, '2026-12-10');
    });

    test('overdue ONCE task becomes MISSED with missed log', () {
      final task = ChoreTask(
        id: 't2',
        title: 'Clean garage',
        assignedTo: 'kid1',
        createdBy: 'mom',
        scheduleType: ScheduleType.once,
        dueDateStr: '2026-12-09',
        deadlineAt: DateTime(2026, 12, 9, 18, 0),
        status: TaskStatus.pending,
      );

      final decision = RecurrenceEngine.evaluateTaskRollover(
        task,
        DateTime(2026, 12, 9, 18, 5),
        const ['mom', 'kid1'],
      );
      expect(decision, isNotNull);
      expect(decision!.shouldLogMissed, isTrue);
      expect(decision.missedLogId, 't2_2026-12-09_MISSED');
      expect(decision.nextStatus, TaskStatus.missed);
    });

    test('overdue multi-day stale daily task logs missed and jumps to today', () {
      final task = ChoreTask(
        id: 't3',
        title: 'Dishes',
        assignedTo: 'kid1',
        createdBy: 'mom',
        scheduleType: ScheduleType.daily,
        dueDateStr: '2026-12-06',
        deadlineAt: DateTime(2026, 12, 6, 23, 59, 59),
        status: TaskStatus.pending,
      );

      final decision = RecurrenceEngine.evaluateTaskRollover(
        task,
        DateTime(2026, 12, 10, 9, 0),
        const ['mom', 'kid1'],
      );
      expect(decision, isNotNull);
      expect(decision!.shouldLogMissed, isTrue);
      expect(decision.nextStatus, TaskStatus.pending);
      expect(decision.nextDueDateStr, '2026-12-10');
    });
  });
}
