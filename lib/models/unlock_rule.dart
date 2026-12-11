import 'chore_task.dart';

class UnlockRule {
  final String id;
  final String title;
  final String lockedMessage;
  final String unlockedMessage;

  /// Legacy single-target field (`'ALL'` or a single member UID).
  final String targetUid;

  /// Multi-member target list. Empty (with `targetUid == 'ALL'`) means Everyone.
  final List<String> targetUids;

  final List<String> requiredTaskIds;

  const UnlockRule({
    required this.id,
    required this.title,
    required this.lockedMessage,
    required this.unlockedMessage,
    required this.targetUid,
    this.targetUids = const [],
    required this.requiredTaskIds,
  });

  bool get isForEveryone =>
      targetUids.isEmpty && targetUid == ChoreTask.assignAll;

  List<String> get effectiveTargetUids {
    if (isForEveryone) return const [];
    if (targetUids.isNotEmpty) return targetUids;
    if (targetUid.isNotEmpty && targetUid != ChoreTask.assignAll) {
      return [targetUid];
    }
    return const [];
  }

  bool appliesTo(String uid) {
    if (isForEveryone) return true;
    return effectiveTargetUids.contains(uid);
  }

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
    final rawTargetUid = (data['targetUid'] as String?) ?? ChoreTask.assignAll;
    final rawList = (data['targetUids'] as List<dynamic>? ?? const [])
        .map((e) => e.toString())
        .where((e) => e.isNotEmpty)
        .toList();
    return UnlockRule(
      id: id,
      title: (data['title'] as String?) ?? 'Privilege',
      lockedMessage: (data['lockedMessage'] as String?) ??
          'Complete required chores to unlock',
      unlockedMessage: (data['unlockedMessage'] as String?) ?? 'Unlocked!',
      targetUid: rawList.isEmpty ? rawTargetUid : rawList.first,
      targetUids: rawList,
      requiredTaskIds: (data['requiredTaskIds'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
    );
  }

  Map<String, dynamic> toMap() => {
        'title': title,
        'lockedMessage': lockedMessage,
        'unlockedMessage': unlockedMessage,
        'targetUid': isForEveryone ? ChoreTask.assignAll : effectiveTargetUids.first,
        'targetUids': isForEveryone ? <String>[] : effectiveTargetUids,
        'requiredTaskIds': requiredTaskIds,
      };
}
