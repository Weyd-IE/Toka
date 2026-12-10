import 'package:cloud_firestore/cloud_firestore.dart';

enum LogReason {
  completed('COMPLETED'),
  completedLate('COMPLETED_LATE'),
  completedExtra('COMPLETED_EXTRA'),
  missedDeadline('MISSED_DEADLINE'),
  reopenedByAdmin('REOPENED_BY_ADMIN'),
  manualPointsAdjusted('MANUAL_POINTS_ADJUSTED');

  final String value;
  const LogReason(this.value);

  static LogReason fromString(String? raw) => LogReason.values.firstWhere(
        (e) => e.value == raw,
        orElse: () => LogReason.completed,
      );
}

enum LogResolution {
  unresolved('UNRESOLVED'),
  excused('EXCUSED'),
  completedLate('COMPLETED_LATE');

  final String value;
  const LogResolution(this.value);

  static LogResolution fromString(String? raw) =>
      LogResolution.values.firstWhere(
        (e) => e.value == raw,
        orElse: () => LogResolution.unresolved,
      );
}

class ActivityLog {
  final String id;
  final String taskId;
  final String taskTitle;
  final String targetUid;
  final String actorUid;
  final String dueDateStr;
  final LogReason reason;
  final LogResolution resolution;
  final String? resolvedBy;
  final DateTime? resolvedAt;
  final String? adminNote;
  final int pointsDelta;
  final DateTime timestamp;

  const ActivityLog({
    required this.id,
    required this.taskId,
    required this.taskTitle,
    required this.targetUid,
    required this.actorUid,
    required this.dueDateStr,
    required this.reason,
    this.resolution = LogResolution.unresolved,
    this.resolvedBy,
    this.resolvedAt,
    this.adminNote,
    this.pointsDelta = 0,
    required this.timestamp,
  });

  bool get isMissed => reason == LogReason.missedDeadline;

  factory ActivityLog.fromMap(String id, Map<String, dynamic> data) {
    final ts = data['timestamp'];
    final resTs = data['resolvedAt'];
    return ActivityLog(
      id: id,
      taskId: (data['taskId'] as String?) ?? '',
      taskTitle: (data['taskTitle'] as String?) ?? '',
      targetUid: (data['targetUid'] as String?) ?? '',
      actorUid: (data['actorUid'] as String?) ?? '',
      dueDateStr: (data['dueDateStr'] as String?) ?? '',
      reason: LogReason.fromString(data['reason'] as String?),
      resolution: LogResolution.fromString(data['resolution'] as String?),
      resolvedBy: data['resolvedBy'] as String?,
      resolvedAt: resTs is Timestamp ? resTs.toDate() : null,
      adminNote: data['adminNote'] as String?,
      pointsDelta: (data['pointsDelta'] as num?)?.toInt() ?? 0,
      timestamp: ts is Timestamp ? ts.toDate() : DateTime.now(),
    );
  }

  Map<String, dynamic> toMap() => {
        'taskId': taskId,
        'taskTitle': taskTitle,
        'targetUid': targetUid,
        'actorUid': actorUid,
        'dueDateStr': dueDateStr,
        'reason': reason.value,
        'resolution': resolution.value,
        'resolvedBy': resolvedBy,
        'resolvedAt':
            resolvedAt != null ? Timestamp.fromDate(resolvedAt!) : null,
        'adminNote': adminNote,
        'pointsDelta': pointsDelta,
        'timestamp': Timestamp.fromDate(timestamp),
      };
}
