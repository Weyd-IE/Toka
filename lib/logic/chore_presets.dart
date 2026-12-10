import '../models/chore_task.dart';

class ChorePreset {
  final String title;
  final String description;
  final ScheduleType scheduleType;
  final TimeMode timeMode;
  final String? windowStart;
  final String? windowEnd;
  final TaskStrictness strictness;
  final int dailyTargetCount;
  final List<String> roundLabels;
  final List<String> completionCriteria;

  const ChorePreset({
    required this.title,
    this.description = '',
    this.scheduleType = ScheduleType.daily,
    this.timeMode = TimeMode.anytimeToday,
    this.windowStart,
    this.windowEnd,
    this.strictness = TaskStrictness.flexible,
    this.dailyTargetCount = 1,
    this.roundLabels = const [],
    this.completionCriteria = const [],
  });
}

const kChorePresets = <ChorePreset>[
  ChorePreset(
    title: 'Wash dishes',
    description: 'Keep kitchen sink clear after meals',
    scheduleType: ScheduleType.daily,
    dailyTargetCount: 3,
    roundLabels: ['Breakfast', 'Lunch', 'Dinner'],
    completionCriteria: [
      'Sink rinsed and wiped clean',
      'Plates dried and put into place',
    ],
  ),
  ChorePreset(
    title: 'Take out trash',
    description: 'Bring bags to main bin and replace liner',
    scheduleType: ScheduleType.daily,
    timeMode: TimeMode.timeWindow,
    windowStart: '18:00',
    windowEnd: '20:30',
    strictness: TaskStrictness.strict,
    completionCriteria: ['New trash bag placed in bin'],
  ),
  ChorePreset(
    title: 'Make bed & tidy room',
    scheduleType: ScheduleType.daily,
    completionCriteria: [
      'Blankets folded neatly',
      'No clothes on the floor',
    ],
  ),
  ChorePreset(
    title: 'Sweep kitchen & dining',
    scheduleType: ScheduleType.daily,
    completionCriteria: ['Sweep under table and chairs'],
  ),
  ChorePreset(
    title: 'Feed pets & refill water',
    scheduleType: ScheduleType.daily,
    dailyTargetCount: 2,
    roundLabels: ['Morning', 'Evening'],
    completionCriteria: ['Fresh water in bowl'],
  ),
];
