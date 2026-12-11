import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../logic/calendar_logic.dart';
import '../logic/recurrence_engine.dart';
import '../models/activity_log.dart';
import '../models/calendar_event.dart';
import '../models/chore_task.dart';
import '../models/household.dart';
import '../models/member.dart';
import '../models/unlock_rule.dart';
import '../providers/app_providers.dart';
import '../theme/toka_theme.dart';
import '../widgets/toka_widgets.dart';
import 'task_editor_modal.dart';

class MyChoresScreen extends ConsumerWidget {
  final String myUid;
  final VoidCallback? onOpenCalendar;
  final Future<void> Function()? onRefresh;

  const MyChoresScreen({
    super.key,
    required this.myUid,
    this.onOpenCalendar,
    this.onRefresh,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final household = ref.watch(householdStreamProvider).value;
    final members = ref.watch(membersStreamProvider).value ?? const <Member>[];
    final tasks = ref.watch(tasksStreamProvider).value ?? const <ChoreTask>[];
    final events =
        ref.watch(calendarEventsStreamProvider).value ?? const <CalendarEvent>[];
    final logs =
        ref.watch(activityLogsStreamProvider).value ?? const <ActivityLog>[];
    final rules =
        ref.watch(unlockRulesStreamProvider).value ?? const <UnlockRule>[];
    final now = ref.watch(minuteTickProvider).value ?? DateTime.now();

    if (household == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final me = members.where((m) => m.uid == myUid).firstOrNull;
    final isAdmin = me?.isAdmin ?? false;
    final allMemberUids = members.map((m) => m.uid).toList();
    final memberNames = {for (final m in members) m.uid: m.username};
    final todayStr = RecurrenceEngine.formatDate(now);

    final myTasks = tasks
        .where((t) =>
            isAdmin ||
            t.isVisibleToMember(myUid) ||
            t.assignedTo == ChoreTask.assignUnassigned)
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
            (isAdmin ||
                l.targetUid == myUid ||
                l.targetUid == ChoreTask.assignAll))
        .toList();

    final upcomingEvents = CalendarLogic.upcomingOccurrences(
      events,
      now,
      daysAhead: 14,
      limit: 3,
    );

    // Count individual rounds of multi-round chores toward today's progress so
    // partial progress on multi-round / "anyone" chores is accurately reflected.
    var doneUnits = 0;
    var totalUnits = 0;
    for (final t in [...dueToday, ...doneToday]) {
      if (t.isMultiRound) {
        totalUnits += t.dailyTargetCount;
        doneUnits += t.roundCompletions.length.clamp(0, t.dailyTargetCount);
      } else {
        totalUnits += 1;
        if (t.isCompletedFor(myUid, allMemberUids)) {
          doneUnits += 1;
        }
      }
    }
    final progress = totalUnits == 0 ? 1.0 : doneUnits / totalUnits;

    return RefreshIndicator(
      onRefresh: onRefresh ?? () async {},
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(22, 12, 18, 96),
        children: [
          _DashboardProgressStrip(
            doneCount: doneUnits,
            totalCount: totalUnits,
            progress: progress,
          ),
          const SizedBox(height: 16),
          if (myRules.isNotEmpty) ...[
            ...myRules.map((rule) {
              final remaining =
                  rule.remainingTasks(tasks, myUid, allMemberUids);
              final unlocked = remaining.isEmpty;
              return StickyNoteCard(
                color: unlocked
                    ? TokaColors.stickyGreen
                    : TokaColors.stickyYellow,
                rotationRadians: -0.006,
                showTape: false,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    Icon(
                      unlocked ? Icons.lock_open_rounded : Icons.lock_rounded,
                      color: unlocked ? TokaColors.success : TokaColors.warning,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            rule.title,
                            style: const TextStyle(
                              fontFamily: TokaFonts.handwritten,
                              fontSize: 17,
                              color: TokaColors.ink,
                            ),
                          ),
                          Text(
                            unlocked
                                ? rule.unlockedMessage
                                : '${rule.lockedMessage}\nRemaining: ${remaining.map((e) => e.title).join(', ')}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            }),
          ],
          if (timedWindows.isNotEmpty) ...[
            TokaSectionHeader(
              title: 'Timed Windows',
              count: timedWindows.length,
              icon: Icons.timer_outlined,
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
            const SizedBox(height: 8),
          ],
          TokaSectionHeader(
            title: 'Anytime Today',
            count: anytimeToday.length,
            icon: Icons.wb_sunny_outlined,
          ),
          if (anytimeToday.isEmpty && timedWindows.isEmpty)
            TokaEmptyState(
              icon: doneToday.isNotEmpty
                  ? Icons.celebration_rounded
                  : Icons.check_circle_outline_rounded,
              accentColor: TokaColors.success,
              title: doneToday.isNotEmpty
                  ? 'All caught up for today!'
                  : 'No chores pending today',
              subtitle: doneToday.isNotEmpty
                  ? 'Every sticky note on your board is checked off.'
                  : (isAdmin
                      ? 'Tap "New Chore" below to pin your first chore note.'
                      : 'Enjoy your free time or check the Family Calendar.'),
            )
          else if (anytimeToday.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'No untimed chores left — just the timed windows above.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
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
            Card(
              color: TokaColors.paper,
              child: Theme(
                data: Theme.of(context)
                    .copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  initiallyExpanded: false,
                  leading: const Icon(
                    Icons.check_circle_rounded,
                    color: TokaColors.success,
                  ),
                  title: Text(
                    'Done Today (${doneToday.length})',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  childrenPadding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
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
              ),
            ),
          ],
          if (upcomingEvents.isNotEmpty) ...[
            const SizedBox(height: 12),
            _UpcomingEventsCard(
              occurrences: upcomingEvents,
              onOpenCalendar: onOpenCalendar,
            ),
          ],
          if (upcoming.isNotEmpty) ...[
            const SizedBox(height: 10),
            Card(
              color: TokaColors.paper,
              child: Theme(
                data: Theme.of(context)
                    .copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  initiallyExpanded: false,
                  leading: const Icon(
                    Icons.event_repeat_rounded,
                    color: TokaColors.primary,
                  ),
                  title: Text(
                    'Upcoming Chores (${upcoming.length})',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  children: upcoming
                      .map(
                        (t) => ListTile(
                          title: Text(
                            t.title,
                            style: const TextStyle(
                              fontFamily: TokaFonts.handwritten,
                              fontSize: 17,
                            ),
                          ),
                          subtitle: Text(
                            '${t.dueDateStr} · ${t.scheduleType.label}',
                          ),
                          trailing: Chip(
                            visualDensity: VisualDensity.compact,
                            label: Text(
                              t.assignedTo == ChoreTask.assignAll
                                  ? 'Everyone'
                                  : (memberNames[t.assignedTo] ?? 'Unassigned'),
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                        ),
                      )
                      .toList(),
                ),
              ),
            ),
          ],
          if (unresolvedOverdue.isNotEmpty) ...[
            const SizedBox(height: 10),
            Card(
              color: TokaColors.stickyPink,
              child: Theme(
                data: Theme.of(context)
                    .copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  initiallyExpanded: false,
                  leading: const Icon(
                    Icons.warning_amber_rounded,
                    color: TokaColors.danger,
                  ),
                  title: Text(
                    'Overdue Records (${unresolvedOverdue.length})',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  subtitle: Text(
                    isAdmin
                        ? 'Admin can excuse or resolve'
                        : 'Read-only accountability log',
                  ),
                  children: unresolvedOverdue.map((log) {
                    final targetName = log.targetUid == ChoreTask.assignAll
                        ? 'Everyone'
                        : (memberNames[log.targetUid] ?? 'Member');
                    return ListTile(
                      title: Text(log.taskTitle),
                      subtitle:
                          Text('$targetName · Missed on ${log.dueDateStr}'),
                      trailing: isAdmin
                          ? FilledButton.tonal(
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
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Simplified dashboard header containing ONLY the chores counter and progress
/// bar so the sticky-note chore board takes center stage immediately below.
class _DashboardProgressStrip extends StatelessWidget {
  final int doneCount;
  final int totalCount;
  final double progress;

  const _DashboardProgressStrip({
    required this.doneCount,
    required this.totalCount,
    required this.progress,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: TokaColors.cardSurface.withValues(alpha: 0.85),
        borderRadius: TokaColors.sketchRadius,
        border: Border.all(
          color: TokaColors.ink.withValues(alpha: 0.35),
          width: 1.4,
        ),
        boxShadow: TokaColors.sketchShadow(offset: 2.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                totalCount == 0
                    ? 'Nothing scheduled yet today'
                    : '$doneCount of $totalCount chores done today',
                style: const TextStyle(
                  fontFamily: TokaFonts.handwritten,
                  color: TokaColors.ink,
                  fontSize: 17,
                ),
              ),
              if (totalCount > 0)
                Text(
                  '${(progress * 100).round()}%',
                  style: const TextStyle(
                    fontFamily: TokaFonts.handwritten,
                    color: TokaColors.ink,
                    fontSize: 16,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            decoration: BoxDecoration(
              border: Border.all(
                color: TokaColors.ink.withValues(alpha: 0.7),
                width: 1.6,
              ),
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(6),
                topRight: Radius.circular(9),
                bottomLeft: Radius.circular(8),
                bottomRight: Radius.circular(6),
              ),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(5),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 11,
                backgroundColor: TokaColors.paper,
                valueColor: AlwaysStoppedAnimation<Color>(
                  progress >= 1.0
                      ? TokaColors.crayonGreen
                      : TokaColors.markerGreen,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _UpcomingEventsCard extends StatelessWidget {
  final List<EventOccurrence> occurrences;
  final VoidCallback? onOpenCalendar;

  const _UpcomingEventsCard({
    required this.occurrences,
    this.onOpenCalendar,
  });

  @override
  Widget build(BuildContext context) {
    final dateFmt = DateFormat('EEE, MMM d');
    final timeFmt = DateFormat('h:mm a');
    return StickyNoteCard(
      color: TokaColors.stickyBlue,
      rotationRadians: 0.007,
      padding: const EdgeInsets.fromLTRB(16, 16, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.calendar_month_rounded,
                size: 19,
                color: TokaColors.info,
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Upcoming Family Events',
                  style: TextStyle(
                    fontFamily: TokaFonts.display,
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    color: TokaColors.ink,
                  ),
                ),
              ),
              if (onOpenCalendar != null)
                TextButton(
                  onPressed: onOpenCalendar,
                  child: const Text('Open Calendar'),
                ),
            ],
          ),
          const SketchWavyDivider(color: TokaColors.paperLines),
          const SizedBox(height: 6),
          ...occurrences.map((occ) {
            final ev = occ.event;
            final when = ev.isAllDay
                ? '${dateFmt.format(occ.startAt)} · All day'
                : '${dateFmt.format(occ.startAt)} · ${timeFmt.format(occ.startAt)}';
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(
                children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: ev.displayColor,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          ev.title,
                          style: const TextStyle(
                            fontFamily: TokaFonts.handwritten,
                            fontSize: 16,
                            color: TokaColors.ink,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          when,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    ev.category.icon,
                    size: 18,
                    color: ev.displayColor,
                  ),
                ],
              ),
            );
          }),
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

    final seed = task.id.hashCode;
    final noteColor = StickyNoteCard.colorForSeed(seed);
    final noteRotation = StickyNoteCard.rotationForSeed(seed);

    final titleText = task.isMultiRound
        ? '${task.title} (${task.roundCompletions.length}/${task.dailyTargetCount})'
        : task.title;

    return StickyNoteCard(
      color: noteColor,
      rotationRadians: noteRotation,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!task.isMultiRound)
                Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: Transform.scale(
                    scale: 1.1,
                    child: Checkbox(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(5),
                      ),
                      value: isDoneView,
                      onChanged: (isDoneView || strictBlocked)
                          ? null
                          : (_) => _complete(context, ref),
                    ),
                  ),
                ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SketchStrikethroughText(
                      titleText,
                      struck: isDoneView,
                      style: const TextStyle(
                        fontFamily: TokaFonts.display,
                        fontSize: 23,
                        fontWeight: FontWeight.w700,
                        color: TokaColors.ink,
                        height: 1.18,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '$assigneeLabel · ${task.scheduleType.label}'
                      '${task.category != 'General' ? ' · ${task.category}' : ''}'
                      '${task.timeMode == TimeMode.timeWindow ? ' · ${task.windowStart ?? ''}-${task.windowEnd ?? ''}' : ''}',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: isDoneView
                                ? TokaColors.inkDesaturated
                                : TokaColors.inkMedium,
                          ),
                    ),
                    if (!isDoneView) ...[
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          ChorePriorityStamp(
                            priority: task.priority,
                            seed: seed,
                          ),
                          if (task.timeMode == TimeMode.timeWindow)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: isOverdue
                                    ? TokaColors.markerPink
                                    : TokaColors.markerOrange,
                                borderRadius: TokaColors.sketchPillRadius,
                                border: Border.all(
                                  color: isOverdue
                                      ? TokaColors.crayonRed
                                      : TokaColors.ink.withValues(alpha: 0.45),
                                  width: 1.3,
                                ),
                              ),
                              child: Text(
                                countdown,
                                style: TextStyle(
                                  fontFamily: TokaFonts.handwritten,
                                  fontSize: 13,
                                  color: isOverdue
                                      ? TokaColors.danger
                                      : TokaColors.ink,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              if (isAdmin)
                PopupMenuButton<String>(
                  tooltip: 'Chore actions',
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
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
            const SizedBox(height: 6),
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
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Before marking done:',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: TokaColors.inkMedium,
                        ),
                  ),
                  const SizedBox(height: 3),
                  ...task.completionCriteria.map(
                    (c) => Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          const SketchStarBullet(size: 13),
                          const SizedBox(width: 7),
                          Expanded(
                            child: SketchStrikethroughText(
                              c,
                              struck: isDoneView,
                              strikeWidth: 1.8,
                              style: const TextStyle(
                                fontFamily: TokaFonts.handwritten,
                                fontSize: 15,
                                color: TokaColors.ink,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (task.afterCompletionNote != null &&
              task.afterCompletionNote!.trim().isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'After finishing: ${task.afterCompletionNote}',
                style: const TextStyle(
                  fontFamily: TokaFonts.handwritten,
                  fontSize: 14.5,
                  color: TokaColors.crayonGreen,
                ),
              ),
            ),
          if (task.isMultiRound) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (var i = 0; i < task.dailyTargetCount; i++)
                  _buildRoundChip(context, ref, i, strictBlocked),
                Builder(
                  builder: (context) {
                    final allRoundsFinished =
                        task.roundCompletions.length >= task.dailyTargetCount;
                    return Tooltip(
                      message: allRoundsFinished
                          ? 'Log an extra round'
                          : 'Complete all ${task.dailyTargetCount} rounds first',
                      child: ActionChip(
                        avatar: const Icon(Icons.add_rounded, size: 16),
                        label: Text(
                          task.extraCountToday > 0
                              ? 'Extra (${task.extraCountToday})'
                              : 'Extra',
                        ),
                        onPressed: allRoundsFinished
                            ? () => ref.read(taskServiceProvider).completeTask(
                                  household: household,
                                  task: task,
                                  actorUid: myUid,
                                  isExtraWash: true,
                                )
                            : null,
                      ),
                    );
                  },
                ),
              ],
            ),
          ],
        ],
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
    final label = done && who.isNotEmpty
        ? '${task.labelForRound(index)} · $who'
        : task.labelForRound(index);

    // Custom sketched round tag instead of disabled gray Material FilterChip:
    // keeps its crisp paper surface when completed, lowering only the text
    // saturation while painting a distinct, full-opacity wavy strikethrough.
    return InkWell(
      borderRadius: TokaColors.sketchPillRadius,
      onTap: (done || strictBlocked)
          ? null
          : () => _complete(context, ref, roundIndex: index),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        decoration: BoxDecoration(
          color: done
              ? Colors.white.withValues(alpha: 0.72)
              : TokaColors.cardSurface,
          borderRadius: TokaColors.sketchPillRadius,
          border: Border.all(
            color: done
                ? TokaColors.ink.withValues(alpha: 0.35)
                : TokaColors.ink.withValues(alpha: 0.7),
            width: 1.4,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (done) ...[
              const Icon(
                Icons.check_rounded,
                size: 15,
                color: TokaColors.crayonGreen,
              ),
              const SizedBox(width: 5),
            ],
            SketchStrikethroughText(
              label,
              struck: done,
              strikeWidth: 2.0,
              style: const TextStyle(
                fontFamily: TokaFonts.handwritten,
                fontSize: 15,
                color: TokaColors.ink,
              ),
            ),
          ],
        ),
      ),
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
