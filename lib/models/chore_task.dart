import 'package:cloud_firestore/cloud_firestore.dart';

enum ScheduleType {
  once('ONCE', 'Once'),
  daily('DAILY', 'Daily'),
  weekly('WEEKLY', 'Weekly'),
  biweekly('BIWEEKLY', 'Bi-Weekly'),
  monthly('MONTHLY', 'Monthly'),
  yearly('YEARLY', 'Yearly');

  final String value;
  final String label;
  const ScheduleType(this.value, this.label);

  static ScheduleType fromString(String? raw) => ScheduleType.values.firstWhere(
        (e) => e.value == raw,
        orElse: () => ScheduleType.once,
      );
}

enum TimeMode {
  anytimeToday('ANYTIME_TODAY', 'Anytime Today'),
  timeWindow('TIME_WINDOW', 'Specific Time Window');

  final String value;
  final String label;
  const TimeMode(this.value, this.label);

  static TimeMode fromString(String? raw) => TimeMode.values.firstWhere(
        (e) => e.value == raw,
        orElse: () => TimeMode.anytimeToday,
      );
}

enum AllAssignmentMode {
  anyOne('ANY_ONE', 'First to finish claims it'),
  everyone('EVERYONE', 'Everyone must do it');

  final String value;
  final String label;
  const AllAssignmentMode(this.value, this.label);

  static AllAssignmentMode fromString(String? raw) =>
      AllAssignmentMode.values.firstWhere(
        (e) => e.value == raw,
        orElse: () => AllAssignmentMode.anyOne,
      );
}

enum TaskStrictness {
  flexible('FLEXIBLE', 'Flexible (Can complete late)'),
  strict('STRICT', 'Strict Deadline');

  final String value;
  final String label;
  const TaskStrictness(this.value, this.label);

  static TaskStrictness fromString(String? raw) =>
      TaskStrictness.values.firstWhere(
        (e) => e.value == raw,
        orElse: () => TaskStrictness.flexible,
      );
}

enum TaskStatus {
  pending('PENDING'),
  completed('COMPLETED'),
  missed('MISSED');

  final String value;
  const TaskStatus(this.value);

  static TaskStatus fromString(String? raw) => TaskStatus.values.firstWhere(
        (e) => e.value == raw,
        orElse: () => TaskStatus.pending,
      );
}

enum TaskPriority {
  low('LOW', 'Low'),
  normal('NORMAL', 'Normal'),
  high('HIGH', 'High');

  final String value;
  final String label;
  const TaskPriority(this.value, this.label);

  static TaskPriority fromString(String? raw) => TaskPriority.values.firstWhere(
        (e) => e.value == raw,
        orElse: () => TaskPriority.normal,
      );
}

enum RotationMode {
  none('NONE', 'No Rotation'),
  eachOccurrence('ROTATE_EACH_OCCURRENCE', 'Rotate Each Occurrence'),
  byWeekday('ROTATE_BY_WEEKDAY', 'Assign by Day of Week');

  final String value;
  final String label;
  const RotationMode(this.value, this.label);

  static RotationMode fromString(String? raw) => RotationMode.values.firstWhere(
        (e) => e.value == raw,
        orElse: () => RotationMode.none,
      );
}

class RoundCompletion {
  final int roundIndex;
  final String uid;
  final DateTime? completedAt;

  const RoundCompletion({
    required this.roundIndex,
    required this.uid,
    this.completedAt,
  });

  factory RoundCompletion.fromMap(Map<String, dynamic> map) {
    final ts = map['completedAt'];
    return RoundCompletion(
      roundIndex: (map['roundIndex'] as num?)?.toInt() ?? 0,
      uid: (map['uid'] as String?) ?? '',
      completedAt: ts is Timestamp
          ? ts.toDate()
          : (ts is String ? DateTime.tryParse(ts) : null),
    );
  }

  Map<String, dynamic> toMap() => {
        'roundIndex': roundIndex,
        'uid': uid,
        'completedAt': (completedAt ?? DateTime.now()).toUtc().toIso8601String(),
      };
}

class ChoreTask {
  static const String assignAll = 'ALL';
  static const String assignUnassigned = 'UNASSIGNED';

  final String id;
  final String title;
  final String description;
  final String assignedTo;
  final AllAssignmentMode allMode;
  final String createdBy;

  final ScheduleType scheduleType;
  final int intervalDays;
  final List<int> daysOfWeek;

  final TimeMode timeMode;
  final String dueDateStr;
  final String? windowStart;
  final String? windowEnd;
  final DateTime deadlineAt;

  final TaskStrictness strictness;
  final List<String> completionCriteria;
  final String? afterCompletionNote;

  final int dailyTargetCount;
  final List<String> roundLabels;
  final List<RoundCompletion> roundCompletions;
  final int extraCountToday;

  final RotationMode rotationMode;
  final List<String> rotationUids;
  final int rotationIndex;
  final Map<int, String> weekdayAssignees;

  final int rewardPoints;
  final int penaltyPoints;
  final TaskPriority priority;
  final String category;
  final TaskStatus status;
  final String? completedBy;
  final List<String> completedByUids;
  final DateTime? completedAt;
  final bool completedLate;

  const ChoreTask({
    required this.id,
    required this.title,
    this.description = '',
    required this.assignedTo,
    this.allMode = AllAssignmentMode.anyOne,
    required this.createdBy,
    this.scheduleType = ScheduleType.once,
    this.intervalDays = 14,
    this.daysOfWeek = const [],
    this.timeMode = TimeMode.anytimeToday,
    required this.dueDateStr,
    this.windowStart,
    this.windowEnd,
    required this.deadlineAt,
    this.strictness = TaskStrictness.flexible,
    this.completionCriteria = const [],
    this.afterCompletionNote,
    this.dailyTargetCount = 1,
    this.roundLabels = const [],
    this.roundCompletions = const [],
    this.extraCountToday = 0,
    this.rotationMode = RotationMode.none,
    this.rotationUids = const [],
    this.rotationIndex = 0,
    this.weekdayAssignees = const {},
    this.rewardPoints = 10,
    this.penaltyPoints = 15,
    this.priority = TaskPriority.normal,
    this.category = 'General',
    this.status = TaskStatus.pending,
    this.completedBy,
    this.completedByUids = const [],
    this.completedAt,
    this.completedLate = false,
  });

  bool get isMultiRound => dailyTargetCount > 1;

  bool get isEveryoneMode =>
      assignedTo == assignAll && allMode == AllAssignmentMode.everyone;

  bool isCompletedFor(String uid, List<String> allMemberUids) {
    if (isEveryoneMode) {
      return completedByUids.contains(uid);
    }
    if (isMultiRound) {
      return roundCompletions.length >= dailyTargetCount ||
          status == TaskStatus.completed;
    }
    return status == TaskStatus.completed;
  }

  bool isFullyCompleted(List<String> allMemberUids) {
    if (isEveryoneMode) {
      if (allMemberUids.isEmpty) return false;
      return allMemberUids.every(completedByUids.contains);
    }
    if (isMultiRound) {
      return roundCompletions.length >= dailyTargetCount ||
          status == TaskStatus.completed;
    }
    return status == TaskStatus.completed;
  }

  bool isVisibleToMember(String uid) =>
      assignedTo == uid || assignedTo == assignAll;

  String labelForRound(int index) {
    if (index >= 0 && index < roundLabels.length && roundLabels[index].isNotEmpty) {
      return roundLabels[index];
    }
    return 'Round ${index + 1}';
  }

  factory ChoreTask.fromMap(String id, Map<String, dynamic> data) {
    final dl = data['deadlineAt'];
    final compAt = data['completedAt'];
    final rawWeekdayMap = data['weekdayAssignees'] as Map<String, dynamic>?;
    final parsedWeekdays = <int, String>{};
    if (rawWeekdayMap != null) {
      for (final entry in rawWeekdayMap.entries) {
        final day = int.tryParse(entry.key);
        if (day != null && entry.value is String) {
          parsedWeekdays[day] = entry.value as String;
        }
      }
    }

    final rawRounds = data['roundCompletions'] as List<dynamic>? ?? const [];

    return ChoreTask(
      id: id,
      title: (data['title'] as String?) ?? '',
      description: (data['description'] as String?) ?? '',
      assignedTo: (data['assignedTo'] as String?) ?? assignUnassigned,
      allMode: AllAssignmentMode.fromString(data['allMode'] as String?),
      createdBy: (data['createdBy'] as String?) ?? '',
      scheduleType: ScheduleType.fromString(data['scheduleType'] as String?),
      intervalDays: (data['intervalDays'] as num?)?.toInt() ?? 14,
      daysOfWeek: (data['daysOfWeek'] as List<dynamic>? ?? const [])
          .map((e) => (e as num).toInt())
          .toList(),
      timeMode: TimeMode.fromString(data['timeMode'] as String?),
      dueDateStr: (data['dueDateStr'] as String?) ?? '',
      windowStart: data['windowStart'] as String?,
      windowEnd: data['windowEnd'] as String?,
      deadlineAt: dl is Timestamp ? dl.toDate() : DateTime.now(),
      strictness: TaskStrictness.fromString(data['strictness'] as String?),
      completionCriteria:
          (data['completionCriteria'] as List<dynamic>? ?? const [])
              .map((e) => e.toString())
              .toList(),
      afterCompletionNote: data['afterCompletionNote'] as String?,
      dailyTargetCount: (data['dailyTargetCount'] as num?)?.toInt() ?? 1,
      roundLabels: (data['roundLabels'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
      roundCompletions: rawRounds
          .whereType<Map<String, dynamic>>()
          .map(RoundCompletion.fromMap)
          .toList(),
      extraCountToday: (data['extraCountToday'] as num?)?.toInt() ?? 0,
      rotationMode: RotationMode.fromString(data['rotationMode'] as String?),
      rotationUids: (data['rotationUids'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
      rotationIndex: (data['rotationIndex'] as num?)?.toInt() ?? 0,
      weekdayAssignees: parsedWeekdays,
      rewardPoints: (data['rewardPoints'] as num?)?.toInt() ?? 10,
      penaltyPoints: (data['penaltyPoints'] as num?)?.toInt() ?? 15,
      priority: TaskPriority.fromString(data['priority'] as String?),
      category: (data['category'] as String?) ?? 'General',
      status: TaskStatus.fromString(data['status'] as String?),
      completedBy: data['completedBy'] as String?,
      completedByUids: (data['completedByUids'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
      completedAt: compAt is Timestamp ? compAt.toDate() : null,
      completedLate: (data['completedLate'] as bool?) ?? false,
    );
  }

  Map<String, dynamic> toMap() => {
        'title': title,
        'description': description,
        'assignedTo': assignedTo,
        'allMode': allMode.value,
        'createdBy': createdBy,
        'scheduleType': scheduleType.value,
        'intervalDays': intervalDays,
        'daysOfWeek': daysOfWeek,
        'timeMode': timeMode.value,
        'dueDateStr': dueDateStr,
        'windowStart': windowStart,
        'windowEnd': windowEnd,
        'deadlineAt': Timestamp.fromDate(deadlineAt),
        'strictness': strictness.value,
        'completionCriteria': completionCriteria,
        'afterCompletionNote': afterCompletionNote,
        'dailyTargetCount': dailyTargetCount,
        'roundLabels': roundLabels,
        'roundCompletions': roundCompletions.map((e) => e.toMap()).toList(),
        'extraCountToday': extraCountToday,
        'rotationMode': rotationMode.value,
        'rotationUids': rotationUids,
        'rotationIndex': rotationIndex,
        'weekdayAssignees':
            weekdayAssignees.map((k, v) => MapEntry(k.toString(), v)),
        'rewardPoints': rewardPoints,
        'penaltyPoints': penaltyPoints,
        'priority': priority.value,
        'category': category,
        'status': status.value,
        'completedBy': completedBy,
        'completedByUids': completedByUids,
        'completedAt':
            completedAt != null ? Timestamp.fromDate(completedAt!) : null,
        'completedLate': completedLate,
      };
}
