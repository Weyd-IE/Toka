import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../logic/recurrence_engine.dart';
import '../models/activity_log.dart';
import '../models/chore_task.dart';
import '../models/household.dart';
import '../models/member.dart';
import '../models/unlock_rule.dart';
import '../providers/app_providers.dart';
import 'task_editor_modal.dart';

class MyChoresScreen extends ConsumerWidget {
  final String myUid;

  const MyChoresScreen({super.key, required this.myUid});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final household = ref.watch(householdStreamProvider).value;
    final members = ref.watch(membersStreamProvider).value ?? const <Member>[];
    final tasks = ref.watch(tasksStreamProvider).value ?? const <ChoreTask>[];
    final logs = ref.watch(activityLogsStreamProvider).value ?? const <ActivityLog>[];
    final rules = ref.watch(unlockRulesStreamProvider).value ?? const <UnlockRule>[];

    if (household == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final me = members.where((m) => m.uid == myUid).firstOrNull;
    final isAdmin = me?.isAdmin ?? false;
    final allMemberUids = members.map((m) => m.uid).toList();
    final memberNames = {for (final m in members) m.uid: m.username};
    final now = DateTime.now();
    final todayStr = RecurrenceEngine.formatDate(now);

    final myTasks = tasks
        .where((t) => isAdmin || t.isVisibleToMember(myUid))
        .toList();

    final dueToday = <ChoreTask>[];
    final doneToday = <ChoreTask>[];
    final upcoming = <ChoreTask>[];

    for (final t in myTasks) {
      if (t.dueDateStr.compareTo(todayStr) > 0) {
        upcoming.add(t);
      } else if (t.isCompletedFor(myUid, allMemberUids)) {
        doneToday.add(t);
      } else {
        dueToday.add(t);
      }
    }

    final timedWindows = dueToday
        .where((t) => t.timeMode == TimeMode.timeWindow)
        .toList()
      ..sort((a, b) => a.deadlineAt.compareTo(b.deadlineAt));

    final anytimeToday = dueToday
        .where((t) => t.timeMode == TimeMode.anytimeToday)
        .toList();

    final myRules = rules.where((r) => r.appliesTo(myUid)).toList();
    final unresolvedOverdue = logs
        .where((l) =>
            l.isMissed &&
            l.resolution == LogResolution.unresolved &&
            (isAdmin || l.targetUid == myUid || l.targetUid == ChoreTask.assignAll))
        .toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
      children: [
        if (household.enablePoints && me != null)
          Card(
            color: Theme.of(context).colorScheme.primaryContainer,
            child: ListTile(
              leading: const Icon(Icons.stars_rounded),
              title: Text(
                '${me.points} pts',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: const Text('Household points balance (optional mode)'),
            ),
          ),
        if (myRules.isNotEmpty) ...[
          const SizedBox(height: 8),
          ...myRules.map((rule) {
            final remaining = rule.remainingTasks(tasks, myUid, allMemberUids);
            final unlocked = remaining.isEmpty;
            return Card(
              color: unlocked
                  ? Colors.green.withValues(alpha: 0.12)
                  : Colors.orange.withValues(alpha: 0.12),
              child: ListTile(
                leading: Icon(
                  unlocked ? Icons.lock_open_rounded : Icons.lock_rounded,
                  color: unlocked ? Colors.green.shade700 : Colors.orange.shade800,
                ),
                title: Text(
                  rule.title,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  unlocked
                      ? rule.unlockedMessage
                      : '${rule.lockedMessage}\nRemaining: ${remaining.map((e) => e.title).join(', ')}',
                ),
              ),
            );
          }),
        ],
        const SizedBox(height: 12),
        if (timedWindows.isNotEmpty) ...[
          _SectionHeader(
            title: 'Due Now / Timed Windows',
            count: timedWindows.length,
          ),
          ...timedWindows.map(
            (t) => _ChoreCard(
              household: household,
              task: t,
              myUid: myUid,
              isAdmin: isAdmin,
              members: members,
              memberNames: memberNames,
              now: now,
            ),
          ),
          const SizedBox(height: 12),
        ],
        _SectionHeader(
          title: 'Anytime Today',
          count: anytimeToday.length,
        ),
        if (anytimeToday.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Text('Nothing pending for today!'),
          )
        else
          ...anytimeToday.map(
            (t) => _ChoreCard(
              household: household,
              task: t,
              myUid: myUid,
              isAdmin: isAdmin,
              members: members,
              memberNames: memberNames,
              now: now,
            ),
          ),
        if (doneToday.isNotEmpty) ...[
          const SizedBox(height: 12),
          ExpansionTile(
            initiallyExpanded: false,
            title: Text('Done Today (${doneToday.length})'),
            children: doneToday
                .map(
                  (t) => _ChoreCard(
                    household: household,
                    task: t,
                    myUid: myUid,
                    isAdmin: isAdmin,
                    members: members,
                    memberNames: memberNames,
                    now: now,
                    isDoneView: true,
                  ),
                )
                .toList(),
          ),
        ],
        if (upcoming.isNotEmpty) ...[
          const SizedBox(height: 8),
          ExpansionTile(
            initiallyExpanded: false,
            title: Text('Upcoming (${upcoming.length})'),
            children: upcoming
                .map(
                  (t) => ListTile(
                    title: Text(t.title),
                    subtitle: Text(
                      '${t.dueDateStr} · ${t.scheduleType.label}',
                    ),
                    trailing: Text(
                      t.assignedTo == ChoreTask.assignAll
                          ? 'Everyone'
                          : (memberNames[t.assignedTo] ?? 'Unassigned'),
                    ),
                  ),
                )
                .toList(),
          ),
        ],
        if (unresolvedOverdue.isNotEmpty) ...[
          const SizedBox(height: 8),
          ExpansionTile(
            initiallyExpanded: false,
            leading: Icon(
              Icons.warning_amber_rounded,
              color: Theme.of(context).colorScheme.error,
            ),
            title: Text('Overdue Records (${unresolvedOverdue.length})'),
            subtitle: Text(
              isAdmin ? 'Admin can excuse or resolve' : 'Read-only accountability log',
            ),
            children: unresolvedOverdue.map((log) {
              final targetName = log.targetUid == ChoreTask.assignAll
                  ? 'Everyone'
                  : (memberNames[log.targetUid] ?? 'Member');
              return ListTile(
                title: Text(log.taskTitle),
                subtitle: Text('$targetName · Missed on ${log.dueDateStr}'),
                trailing: isAdmin
                    ? TextButton(
                        onPressed: () {
                          ref.read(taskServiceProvider).resolveOverdueLog(
                                householdId: household.id,
                                logId: log.id,
                                adminUid: myUid,
                                resolution: LogResolution.excused,
                              );
                        },
                        child: const Text('Excuse'),
                      )
                    : null,
              );
            }).toList(),
          ),
        ],
      ],
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  final int count;

  const _SectionHeader({required this.title, required this.count});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Text(
            title,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
          ),
          const SizedBox(width: 8),
          CircleAvatar(
            radius: 11,
            child: Text('$count', style: const TextStyle(fontSize: 12)),
          ),
        ],
      ),
    );
  }
}

class _ChoreCard extends ConsumerWidget {
  final Household household;
  final ChoreTask task;
  final String myUid;
  final bool isAdmin;
  final List<Member> members;
  final Map<String, String> memberNames;
  final DateTime now;
  final bool isDoneView;

  const _ChoreCard({
    required this.household,
    required this.task,
    required this.myUid,
    required this.isAdmin,
    required this.members,
    required this.memberNames,
    required this.now,
    this.isDoneView = false,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isOverdue = now.isAfter(task.deadlineAt) && !isDoneView;
    final strictBlocked =
        isOverdue && task.strictness == TaskStrictness.strict && !isAdmin;
    final assigneeLabel = task.assignedTo == ChoreTask.assignAll
        ? (task.allMode == AllAssignmentMode.everyone
            ? 'Everyone (each)'
            : 'Everyone (any one)')
        : task.assignedTo == ChoreTask.assignUnassigned
            ? 'Unassigned'
            : (memberNames[task.assignedTo] ?? 'Member');

    final countdown = RecurrenceEngine.formatCountdown(
      task.deadlineAt.difference(now),
    );

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (!task.isMultiRound)
                  Checkbox(
                    value: isDoneView,
                    onChanged: (isDoneView || strictBlocked)
                        ? null
                        : (_) => _complete(context, ref),
                  ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        task.isMultiRound
                            ? '${task.title} (${task.roundCompletions.length}/${task.dailyTargetCount})'
                            : task.title,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w600,
                              decoration: isDoneView
                                  ? TextDecoration.lineThrough
                                  : null,
                            ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '$assigneeLabel · ${task.scheduleType.label}'
                        '${task.timeMode == TimeMode.timeWindow ? ' · ${task.windowStart ?? ''}-${task.windowEnd ?? ''}' : ''}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                if (task.timeMode == TimeMode.timeWindow && !isDoneView)
                  Chip(
                    label: Text(countdown, style: const TextStyle(fontSize: 11)),
                    backgroundColor: isOverdue
                        ? Theme.of(context).colorScheme.errorContainer
                        : null,
                    visualDensity: VisualDensity.compact,
                  ),
                if (isAdmin)
                  PopupMenuButton<String>(
                    onSelected: (val) {
                      if (val == 'edit') {
                        showModalBottomSheet<void>(
                          context: context,
                          isScrollControlled: true,
                          useSafeArea: true,
                          builder: (_) => TaskEditorModal(
                            household: household,
                            members: members,
                            adminUid: myUid,
                            existingTask: task,
                          ),
                        );
                      } else if (val == 'reopen') {
                        ref.read(taskServiceProvider).reopenTask(
                              householdId: household.id,
                              task: task,
                              adminUid: myUid,
                            );
                      }
                    },
                    itemBuilder: (_) => [
                      const PopupMenuItem(value: 'edit', child: Text('Edit')),
                      if (isDoneView || task.roundCompletions.isNotEmpty)
                        const PopupMenuItem(
                          value: 'reopen',
                          child: Text('Reopen / Undo'),
                        ),
                    ],
                  ),
              ],
            ),
            if (task.isEveryoneMode && !isDoneView) ...[
              const SizedBox(height: 4),
              Text(
                'Progress: ${task.completedByUids.length}/${members.length} members done',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
            if (strictBlocked)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  'Strict deadline passed — logged to Overdue Records.',
                  style: TextStyle(
                    fontSize: 12,
                    color: Theme.of(context).colorScheme.error,
                  ),
                ),
              ),
            if (task.completionCriteria.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                'Before marking done:',
                style: Theme.of(context)
                    .textTheme
                    .labelSmall
                    ?.copyWith(fontWeight: FontWeight.bold),
              ),
              ...task.completionCriteria.map(
                (c) => Padding(
                  padding: const EdgeInsets.only(left: 4, top: 2),
                  child: Text('• $c', style: const TextStyle(fontSize: 12)),
                ),
              ),
            ],
            if (task.afterCompletionNote != null &&
                task.afterCompletionNote!.trim().isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  'After finishing: ${task.afterCompletionNote}',
                  style: TextStyle(
                    fontSize: 12,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
              ),
            if (task.isMultiRound) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (var i = 0; i < task.dailyTargetCount; i++)
                    _buildRoundChip(context, ref, i, strictBlocked),
                  ActionChip(
                    avatar: const Icon(Icons.add, size: 16),
                    label: Text(
                      task.extraCountToday > 0
                          ? 'Extra (${task.extraCountToday})'
                          : 'Extra',
                    ),
                    onPressed: () => ref.read(taskServiceProvider).completeTask(
                          household: household,
                          task: task,
                          actorUid: myUid,
                          isExtraWash: true,
                        ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildRoundChip(
    BuildContext context,
    WidgetRef ref,
    int index,
    bool strictBlocked,
  ) {
    final comp = task.roundCompletions
        .where((r) => r.roundIndex == index)
        .firstOrNull;
    final done = comp != null;
    final who = done ? (memberNames[comp.uid] ?? '') : '';
    return FilterChip(
      selected: done,
      label: Text(
        done && who.isNotEmpty
            ? '${task.labelForRound(index)} · $who'
            : task.labelForRound(index),
      ),
      onSelected: (done || strictBlocked)
          ? null
          : (_) => _complete(context, ref, roundIndex: index),
    );
  }

  Future<void> _complete(
    BuildContext context,
    WidgetRef ref, {
    int? roundIndex,
  }) async {
    await ref.read(taskServiceProvider).completeTask(
          household: household,
          task: task,
          actorUid: myUid,
          roundIndex: roundIndex,
        );
  }
}
