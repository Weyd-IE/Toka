import 'package:flutter_test/flutter_test.dart';
import 'package:household_chores/models/chore_task.dart';
import 'package:household_chores/models/unlock_rule.dart';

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
}
