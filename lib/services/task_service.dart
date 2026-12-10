import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:timezone/timezone.dart' as tz;

import '../logic/recurrence_engine.dart';
import '../models/activity_log.dart';
import '../models/chore_task.dart';
import '../models/household.dart';

class TaskService {
  final FirebaseFirestore _db;

  TaskService({FirebaseFirestore? db}) : _db = db ?? FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> _tasksCol(String householdId) =>
      _db.collection('households').doc(householdId).collection('tasks');

  CollectionReference<Map<String, dynamic>> _logsCol(String householdId) =>
      _db.collection('households').doc(householdId).collection('activityLogs');

  Stream<List<ChoreTask>> watchTasks(String householdId) {
    return _tasksCol(householdId).snapshots().map(
          (q) => q.docs.map((d) => ChoreTask.fromMap(d.id, d.data())).toList(),
        );
  }

  Stream<List<ActivityLog>> watchActivityLogs(
    String householdId, {
    int limit = 50,
  }) {
    return _logsCol(householdId)
        .orderBy('timestamp', descending: true)
        .limit(limit)
        .snapshots()
        .map(
          (q) => q.docs.map((d) => ActivityLog.fromMap(d.id, d.data())).toList(),
        );
  }

  Future<List<ChoreTask>> fetchTasksOnce(String householdId) async {
    final snap = await _tasksCol(householdId).get();
    return snap.docs.map((d) => ChoreTask.fromMap(d.id, d.data())).toList();
  }

  Future<void> saveTask(String householdId, ChoreTask task) async {
    final col = _tasksCol(householdId);
    if (task.id.isEmpty) {
      await col.add(task.toMap());
    } else {
      await col.doc(task.id).set(task.toMap(), SetOptions(merge: true));
    }
  }

  Future<void> deleteTask(String householdId, String taskId) async {
    await _tasksCol(householdId).doc(taskId).delete();
  }

  Future<void> completeTask({
    required Household household,
    required ChoreTask task,
    required String actorUid,
    int? roundIndex,
    bool isExtraWash = false,
  }) async {
    final now = DateTime.now();
    final isLate = now.isAfter(task.deadlineAt);
    final taskRef = _tasksCol(household.id).doc(task.id);
    final logRef = _logsCol(household.id).doc();

    final batch = _db.batch();

    if (isExtraWash) {
      batch.update(taskRef, {
        'extraCountToday': task.extraCountToday + 1,
      });
      batch.set(logRef, {
        'taskId': task.id,
        'taskTitle': '${task.title} (Extra)',
        'targetUid': actorUid,
        'actorUid': actorUid,
        'dueDateStr': task.dueDateStr,
        'reason': LogReason.completedExtra.value,
        'resolution': LogResolution.unresolved.value,
        'pointsDelta': household.enablePoints ? task.rewardPoints : 0,
        'timestamp': FieldValue.serverTimestamp(),
      });
      await batch.commit();
      return;
    }

    if (task.isMultiRound && roundIndex != null) {
      final updatedRounds = [
        ...task.roundCompletions.where((r) => r.roundIndex != roundIndex),
        RoundCompletion(roundIndex: roundIndex, uid: actorUid, completedAt: now),
      ];
      final reachedTarget = updatedRounds.length >= task.dailyTargetCount;
      batch.update(taskRef, {
        'roundCompletions': updatedRounds.map((e) => e.toMap()).toList(),
        'status':
            reachedTarget ? TaskStatus.completed.value : TaskStatus.pending.value,
        if (reachedTarget) 'completedBy': actorUid,
        if (reachedTarget) 'completedAt': FieldValue.serverTimestamp(),
        if (reachedTarget) 'completedLate': isLate,
      });
      batch.set(logRef, {
        'taskId': task.id,
        'taskTitle': '${task.title} (${task.labelForRound(roundIndex)})',
        'targetUid': actorUid,
        'actorUid': actorUid,
        'dueDateStr': task.dueDateStr,
        'reason': isLate
            ? LogReason.completedLate.value
            : LogReason.completed.value,
        'resolution': LogResolution.unresolved.value,
        'pointsDelta': 0,
        'timestamp': FieldValue.serverTimestamp(),
      });
      await batch.commit();
      return;
    }

    if (task.isEveryoneMode) {
      final updatedUids = {...task.completedByUids, actorUid}.toList();
      batch.update(taskRef, {'completedByUids': updatedUids});
    } else {
      batch.update(taskRef, {
        'status': TaskStatus.completed.value,
        'completedBy': actorUid,
        'completedAt': FieldValue.serverTimestamp(),
        'completedLate': isLate,
      });
    }

    batch.set(logRef, {
      'taskId': task.id,
      'taskTitle': task.title,
      'targetUid': actorUid,
      'actorUid': actorUid,
      'dueDateStr': task.dueDateStr,
      'reason':
          isLate ? LogReason.completedLate.value : LogReason.completed.value,
      'resolution': LogResolution.unresolved.value,
      'pointsDelta': 0,
      'timestamp': FieldValue.serverTimestamp(),
    });

    await batch.commit();
  }

  Future<void> reopenTask({
    required String householdId,
    required ChoreTask task,
    required String adminUid,
  }) async {
    final batch = _db.batch();
    batch.update(_tasksCol(householdId).doc(task.id), {
      'status': TaskStatus.pending.value,
      'completedBy': null,
      'completedByUids': <String>[],
      'completedAt': null,
      'completedLate': false,
      'roundCompletions': <Map<String, dynamic>>[],
    });
    batch.set(_logsCol(householdId).doc(), {
      'taskId': task.id,
      'taskTitle': task.title,
      'targetUid': task.completedBy ?? task.assignedTo,
      'actorUid': adminUid,
      'dueDateStr': task.dueDateStr,
      'reason': LogReason.reopenedByAdmin.value,
      'resolution': LogResolution.unresolved.value,
      'pointsDelta': 0,
      'timestamp': FieldValue.serverTimestamp(),
    });
    await batch.commit();
  }

  Future<void> resolveOverdueLog({
    required String householdId,
    required String logId,
    required String adminUid,
    required LogResolution resolution,
    String? adminNote,
  }) async {
    await _logsCol(householdId).doc(logId).update({
      'resolution': resolution.value,
      'resolvedBy': adminUid,
      'resolvedAt': FieldValue.serverTimestamp(),
      'adminNote': adminNote?.trim(),
    });
  }

  Future<int> runRolloverSweep({
    required Household household,
    required List<ChoreTask> tasks,
    required List<String> allMemberUids,
  }) async {
    tz.Location? location;
    try {
      location = tz.getLocation(household.timezone);
    } catch (_) {
      location = null;
    }

    final now = location != null ? tz.TZDateTime.now(location) : DateTime.now();
    var updatedCount = 0;

    for (final task in tasks) {
      final decision = RecurrenceEngine.evaluateTaskRollover(
        task,
        now,
        allMemberUids,
        location: location,
      );
      if (decision == null) continue;

      try {
        await _db.runTransaction((tx) async {
          final taskRef = _tasksCol(household.id).doc(task.id);
          final freshSnap = await tx.get(taskRef);
          if (!freshSnap.exists || freshSnap.data() == null) return;
          final fresh = ChoreTask.fromMap(freshSnap.id, freshSnap.data()!);

          // Another device already rolled this task forward.
          if (fresh.dueDateStr != task.dueDateStr ||
              fresh.status != task.status) {
            return;
          }

          if (decision.shouldLogMissed) {
            final logRef = _logsCol(household.id).doc(decision.missedLogId);
            final existingLog = await tx.get(logRef);
            if (!existingLog.exists) {
              tx.set(logRef, {
                'taskId': task.id,
                'taskTitle': task.title,
                'targetUid': task.assignedTo,
                'actorUid': task.assignedTo,
                'dueDateStr': task.dueDateStr,
                'reason': LogReason.missedDeadline.value,
                'resolution': LogResolution.unresolved.value,
                'pointsDelta':
                    household.enablePoints ? -task.penaltyPoints : 0,
                'timestamp': FieldValue.serverTimestamp(),
              });
            }
          }

          tx.update(taskRef, {
            'status': decision.nextStatus.value,
            'dueDateStr': decision.nextDueDateStr,
            'deadlineAt': Timestamp.fromDate(decision.nextDeadlineAt),
            'assignedTo': decision.nextAssignedTo,
            'rotationIndex': decision.nextRotationIndex,
            'completedBy': null,
            'completedByUids': <String>[],
            'completedAt': null,
            'completedLate': false,
            'roundCompletions': <Map<String, dynamic>>[],
            'extraCountToday': 0,
          });
          updatedCount++;
        });
      } catch (_) {
        // Offline or concurrent race — safe to skip and retry on next sync.
      }
    }

    return updatedCount;
  }
}
