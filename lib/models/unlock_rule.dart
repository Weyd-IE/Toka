import 'chore_task.dart';

class UnlockRule {
  final String id;
  final String title;
  final String lockedMessage;
  final String unlockedMessage;
  final String targetUid;
  final List<String> requiredTaskIds;

  const UnlockRule({
    required this.id,
    required this.title,
    required this.lockedMessage,
    required this.unlockedMessage,
    required this.targetUid,
    required this.requiredTaskIds,
  });

  bool appliesTo(String uid) =>
      targetUid == ChoreTask.assignAll || targetUid == uid;

  List<ChoreTask> remainingTasks(
    List<ChoreTask> allTasks,
    String memberUid,
    List<String> allMemberUids,
  ) {
    final byId = {for (final t in allTasks) t.id: t};
    final remaining = <ChoreTask>[];
    for (final taskId in requiredTaskIds) {
      final task = byId[taskId];
      if (task == null) continue;
      if (!task.isCompletedFor(memberUid, allMemberUids)) {
        remaining.add(task);
      }
    }
    return remaining;
  }

  bool isUnlocked(
    List<ChoreTask> allTasks,
    String memberUid,
    List<String> allMemberUids,
  ) {
    if (requiredTaskIds.isEmpty) return true;
    return remainingTasks(allTasks, memberUid, allMemberUids).isEmpty;
  }

  factory UnlockRule.fromMap(String id, Map<String, dynamic> data) {
    return UnlockRule(
      id: id,
      title: (data['title'] as String?) ?? 'Privilege',
      lockedMessage: (data['lockedMessage'] as String?) ??
          'Complete required chores to unlock',
      unlockedMessage: (data['unlockedMessage'] as String?) ?? 'Unlocked!',
      targetUid: (data['targetUid'] as String?) ?? ChoreTask.assignAll,
      requiredTaskIds: (data['requiredTaskIds'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
    );
  }

  Map<String, dynamic> toMap() => {
        'title': title,
        'lockedMessage': lockedMessage,
        'unlockedMessage': unlockedMessage,
        'targetUid': targetUid,
        'requiredTaskIds': requiredTaskIds,
      };
}
