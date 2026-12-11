import 'package:flutter_test/flutter_test.dart';
import 'package:toka/models/chore_task.dart';
import 'package:toka/models/unlock_rule.dart';

void main() {
  test('ALL/ANY_ONE vs ALL/EVERYONE completion tracking', () {
    final anyOne = ChoreTask(
      id: 't1',
      title: 'Trash',
      assignedTo: ChoreTask.assignAll,
      allMode: AllAssignmentMode.anyOne,
      createdBy: 'mom',
      dueDateStr: '2026-12-10',
      deadlineAt: DateTime(2026, 12, 10, 23, 59),
      status: TaskStatus.completed,
      completedBy: 'kid1',
    );
    expect(anyOne.isCompletedFor('kid2', const ['mom', 'kid1', 'kid2']), isTrue);

    final everyone = ChoreTask(
      id: 't2',
      title: 'Make bed',
      assignedTo: ChoreTask.assignAll,
      allMode: AllAssignmentMode.everyone,
      createdBy: 'mom',
      dueDateStr: '2026-12-10',
      deadlineAt: DateTime(2026, 12, 10, 23, 59),
      completedByUids: const ['kid1'],
    );
    expect(everyone.isCompletedFor('kid1', const ['mom', 'kid1', 'kid2']), isTrue);
    expect(everyone.isCompletedFor('kid2', const ['mom', 'kid1', 'kid2']), isFalse);
    expect(everyone.isFullyCompleted(const ['mom', 'kid1', 'kid2']), isFalse);
  });

  test('Multi-round chore completes only when dailyTargetCount is reached', () {
    final dishes = ChoreTask(
      id: 'dishes',
      title: 'Wash dishes',
      assignedTo: ChoreTask.assignAll,
      createdBy: 'mom',
      dueDateStr: '2026-12-10',
      deadlineAt: DateTime(2026, 12, 10, 23, 59),
      dailyTargetCount: 3,
      roundLabels: const ['Breakfast', 'Lunch', 'Dinner'],
      roundCompletions: const [
        RoundCompletion(roundIndex: 0, uid: 'kid1'),
        RoundCompletion(roundIndex: 1, uid: 'kid2'),
      ],
    );
    expect(dishes.isCompletedFor('kid1', const ['mom', 'kid1', 'kid2']), isFalse);

    final dishesDone = ChoreTask(
      id: 'dishes',
      title: 'Wash dishes',
      assignedTo: ChoreTask.assignAll,
      createdBy: 'mom',
      dueDateStr: '2026-12-10',
      deadlineAt: DateTime(2026, 12, 10, 23, 59),
      dailyTargetCount: 3,
      roundCompletions: const [
        RoundCompletion(roundIndex: 0, uid: 'kid1'),
        RoundCompletion(roundIndex: 1, uid: 'kid2'),
        RoundCompletion(roundIndex: 2, uid: 'kid1'),
      ],
    );
    expect(dishesDone.isCompletedFor('kid1', const ['mom', 'kid1', 'kid2']), isTrue);
  });

  test('UnlockRule evaluates locked vs unlocked automatically', () {
    const rule = UnlockRule(
      id: 'r1',
      title: 'Computer & Gaming',
      lockedMessage: 'No computers until dishes are done',
      unlockedMessage: 'You can play games!',
      targetUid: 'kid1',
      requiredTaskIds: ['dishes'],
    );

    final pendingDishes = ChoreTask(
      id: 'dishes',
      title: 'Wash dishes',
      assignedTo: 'kid1',
      createdBy: 'mom',
      dueDateStr: '2026-12-10',
      deadlineAt: DateTime(2026, 12, 10, 23, 59),
    );
    expect(rule.isUnlocked([pendingDishes], 'kid1', const ['mom', 'kid1']), isFalse);

    final doneDishes = ChoreTask(
      id: 'dishes',
      title: 'Wash dishes',
      assignedTo: 'kid1',
      createdBy: 'mom',
      dueDateStr: '2026-12-10',
      deadlineAt: DateTime(2026, 12, 10, 23, 59),
      status: TaskStatus.completed,
      completedBy: 'kid1',
    );
    expect(rule.isUnlocked([doneDishes], 'kid1', const ['mom', 'kid1']), isTrue);
  });

  test('UnlockRule supports Everyone or a checklist of multiple targetUids', () {
    const multiRule = UnlockRule(
      id: 'r2',
      title: 'TV Time',
      lockedMessage: 'Finish chores first',
      unlockedMessage: 'Enjoy TV!',
      targetUid: 'kid1',
      targetUids: ['kid1', 'kid2'],
      requiredTaskIds: ['t1'],
    );
    expect(multiRule.isForEveryone, isFalse);
    expect(multiRule.appliesTo('kid1'), isTrue);
    expect(multiRule.appliesTo('kid2'), isTrue);
    expect(multiRule.appliesTo('mom'), isFalse);

    final roundTripped = UnlockRule.fromMap('r2', multiRule.toMap());
    expect(roundTripped.effectiveTargetUids, ['kid1', 'kid2']);
    expect(roundTripped.appliesTo('kid2'), isTrue);
    expect(roundTripped.appliesTo('mom'), isFalse);

    const allRule = UnlockRule(
      id: 'r3',
      title: 'Dessert',
      lockedMessage: 'Clean up',
      unlockedMessage: 'Dessert time!',
      targetUid: ChoreTask.assignAll,
      requiredTaskIds: ['t1'],
    );
    expect(allRule.isForEveryone, isTrue);
    expect(allRule.appliesTo('mom'), isTrue);
    expect(allRule.appliesTo('kid2'), isTrue);
  });
}
