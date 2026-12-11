import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/activity_log.dart';
import '../models/chore_task.dart';
import '../models/household.dart';
import '../models/member.dart';
import '../models/unlock_rule.dart';
import '../providers/app_providers.dart';
import '../services/household_service.dart';
import '../theme/toka_theme.dart';
import '../widgets/toka_widgets.dart';

class FamilyBoardScreen extends ConsumerWidget {
  final String myUid;
  final Future<void> Function()? onRefresh;

  const FamilyBoardScreen({
    super.key,
    required this.myUid,
    this.onRefresh,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final household = ref.watch(householdStreamProvider).value;
    final members = ref.watch(membersStreamProvider).value ?? const <Member>[];
    final tasks = ref.watch(tasksStreamProvider).value ?? const <ChoreTask>[];
    final logs =
        ref.watch(activityLogsStreamProvider).value ?? const <ActivityLog>[];
    final rules =
        ref.watch(unlockRulesStreamProvider).value ?? const <UnlockRule>[];

    if (household == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final me = members.where((m) => m.uid == myUid).firstOrNull;
    final isAdmin = me?.isAdmin ?? false;
    final adminCount = members.where((m) => m.isAdmin).length;
    final allMemberUids = members.map((m) => m.uid).toList();
    final memberNames = {for (final m in members) m.uid: m.username};
    final formattedCode =
        HouseholdService.formatCodeForDisplay(household.inviteCode);

    return RefreshIndicator(
      onRefresh: onRefresh ?? () async {},
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
        children: [
        StickyNoteCard(
          color: TokaColors.stickyYellow,
          rotationRadians: -0.008,
          showTape: true,
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 14),
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: TokaColors.primary.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Icon(
                        Icons.vpn_key_rounded,
                        color: TokaColors.primary,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Family Invite Code',
                            style: Theme.of(context).textTheme.labelMedium
                                ?.copyWith(color: TokaColors.inkMuted),
                          ),
                          Text(
                            formattedCode,
                            style: Theme.of(context)
                                .textTheme
                                .headlineSmall
                                ?.copyWith(letterSpacing: 1.5),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: TokaColors.cardSurface,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: TokaColors.border),
                      ),
                      child: Text(
                        '${household.memberCount}/${household.maxMembers} members',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.tonalIcon(
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: formattedCode));
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Invite code copied')),
                        );
                      },
                      icon: const Icon(Icons.copy_rounded, size: 18),
                      label: const Text('Copy Code'),
                    ),
                    if (isAdmin)
                      OutlinedButton.icon(
                        onPressed: () =>
                            _showSettingsSheet(context, ref, household),
                        icon: const Icon(Icons.settings_rounded, size: 18),
                        label: const Text('Group Settings'),
                      ),
                  ],
                ),
              ],
            ),
        ),
        if (isAdmin && adminCount <= 1 && members.length > 1) ...[
          const SizedBox(height: 6),
          Card(
            color: TokaColors.infoContainer,
            child: const ListTile(
              leading: Icon(Icons.info_outline_rounded, color: TokaColors.info),
              title: Text(
                'Tip: Promote a second Admin',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                'If the only Admin loses their phone or clears app data, '
                'another Admin can still manage the household.',
              ),
            ),
          ),
        ],
        const SizedBox(height: 16),
        TokaSectionHeader(
          title: 'Family Members',
          count: members.length,
          icon: Icons.groups_rounded,
        ),
        ...members.map((m) {
          final mTasks =
              tasks.where((t) => t.isVisibleToMember(m.uid)).toList();
          var doneUnits = 0;
          var totalUnits = 0;
          for (final t in mTasks) {
            if (t.isMultiRound) {
              totalUnits += t.dailyTargetCount;
              doneUnits += t.roundCompletions.length.clamp(0, t.dailyTargetCount);
            } else {
              totalUnits += 1;
              if (t.isCompletedFor(m.uid, allMemberUids)) doneUnits += 1;
            }
          }
          return Card(
            child: ListTile(
              leading: CircleAvatar(
                backgroundColor: m.isAdmin
                    ? TokaColors.primary
                    : TokaColors.surfaceContainerHigh,
                foregroundColor:
                    m.isAdmin ? Colors.white : TokaColors.primary,
                child: Text(
                  m.username.isNotEmpty ? m.username[0].toUpperCase() : '?',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
              title: Text(
                '${m.username}${m.uid == myUid ? ' (You)' : ''}',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                '${m.isAdmin ? 'Admin' : 'Member'} · $doneUnits/$totalUnits chores done'
                '${household.enablePoints ? ' · ${m.points} pts' : ''}',
              ),
              trailing: isAdmin && m.uid != myUid
                  ? PopupMenuButton<String>(
                      tooltip: 'Member actions',
                      onSelected: (action) async {
                        final hhService = ref.read(householdServiceProvider);
                        if (action == 'toggle_role') {
                          await hhService.setMemberRole(
                            householdId: household.id,
                            targetUid: m.uid,
                            role: m.isAdmin
                                ? MemberRole.member
                                : MemberRole.admin,
                            currentMembers: members,
                          );
                        } else if (action == 'remove') {
                          await hhService.removeMember(
                            household: household,
                            targetUid: m.uid,
                            currentMembers: members,
                          );
                        } else if (action == 'points') {
                          if (!context.mounted) return;
                          _showPointsDialog(context, ref, household, m);
                        }
                      },
                      itemBuilder: (_) => [
                        PopupMenuItem(
                          value: 'toggle_role',
                          child: Text(
                            m.isAdmin
                                ? 'Demote to Member'
                                : 'Promote to Admin',
                          ),
                        ),
                        if (household.enablePoints)
                          const PopupMenuItem(
                            value: 'points',
                            child: Text('Adjust Points'),
                          ),
                        const PopupMenuItem(
                          value: 'remove',
                          child: Text('Remove Member'),
                        ),
                      ],
                    )
                  : null,
            ),
          );
        }),
        const SizedBox(height: 16),
        TokaSectionHeader(
          title: 'Privilege Gate Rules',
          count: rules.length,
          icon: Icons.lock_clock_rounded,
          trailing: isAdmin
              ? TextButton.icon(
                  onPressed: () => _showUnlockRuleDialog(
                    context,
                    ref,
                    household,
                    members,
                    tasks,
                  ),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Add Rule'),
                )
              : null,
        ),
        if (rules.isEmpty)
          TokaEmptyState(
            icon: Icons.lock_open_rounded,
            title: 'No privilege rules yet',
            subtitle:
                'Optionally link chores to privileges (e.g. "No gaming until dishes are done").',
            actionLabel: isAdmin ? 'Add Rule' : null,
            onAction: isAdmin
                ? () => _showUnlockRuleDialog(
                      context,
                      ref,
                      household,
                      members,
                      tasks,
                    )
                : null,
          )
        else
          ...rules.map((r) {
            final targetName = r.isForEveryone
                ? 'Everyone'
                : r.effectiveTargetUids
                    .map((u) => memberNames[u] ?? 'Member')
                    .join(', ');
            return Card(
              child: ListTile(
                leading: const Icon(
                  Icons.lock_clock_rounded,
                  color: TokaColors.primary,
                ),
                title: Text(
                  r.title,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text('$targetName · ${r.lockedMessage}'),
                trailing: isAdmin
                    ? IconButton(
                        tooltip: 'Delete rule',
                        icon: const Icon(Icons.delete_outline_rounded),
                        onPressed: () => ref
                            .read(householdServiceProvider)
                            .deleteUnlockRule(household.id, r.id),
                      )
                    : null,
              ),
            );
          }),
        const SizedBox(height: 16),
        TokaSectionHeader(
          title: 'Activity & Overdue Feed',
          icon: Icons.history_rounded,
        ),
        if (logs.isEmpty)
          const TokaEmptyState(
            icon: Icons.history_toggle_off_rounded,
            title: 'No activity recorded yet',
            subtitle:
                'Completed chores, extra help, and overdue records appear here.',
          )
        else
          Card(
            child: Column(
              children: logs.map((log) {
                final who = log.actorUid == ChoreTask.assignAll
                    ? 'Everyone'
                    : (memberNames[log.actorUid] ?? 'Member');
                final label = switch (log.reason) {
                  LogReason.completed => '$who completed ${log.taskTitle}',
                  LogReason.completedLate =>
                    '$who completed ${log.taskTitle} (late)',
                  LogReason.completedExtra =>
                    '$who did extra: ${log.taskTitle}',
                  LogReason.missedDeadline =>
                    'Missed: ${log.taskTitle} (${log.dueDateStr})',
                  LogReason.reopenedByAdmin => '$who reopened ${log.taskTitle}',
                  LogReason.manualPointsAdjusted =>
                    '${log.taskTitle} (${log.pointsDelta >= 0 ? '+' : ''}${log.pointsDelta} pts)',
                };
                return ListTile(
                  dense: true,
                  leading: Icon(
                    log.isMissed
                        ? Icons.error_outline_rounded
                        : Icons.check_circle_outline_rounded,
                    color: log.isMissed
                        ? (log.resolution == LogResolution.excused
                            ? Colors.grey
                            : TokaColors.danger)
                        : TokaColors.success,
                  ),
                  title: Text(label),
                  subtitle: log.isMissed &&
                          log.resolution != LogResolution.unresolved
                      ? Text('Status: ${log.resolution.value}')
                      : null,
                  trailing: isAdmin &&
                          log.isMissed &&
                          log.resolution == LogResolution.unresolved
                      ? TextButton(
                          onPressed: () =>
                              ref.read(taskServiceProvider).resolveOverdueLog(
                                    householdId: household.id,
                                    logId: log.id,
                                    adminUid: myUid,
                                    resolution: LogResolution.excused,
                                  ),
                          child: const Text('Excuse'),
                        )
                      : null,
                );
              }).toList(),
            ),
          ),
        const SizedBox(height: 20),
        OutlinedButton.icon(
          onPressed: () => _confirmLeaveHousehold(
            context,
            ref,
            household: household,
            members: members,
          ),
          icon: const Icon(Icons.logout_rounded),
          label: const Text('Leave Household'),
        ),
      ],
      ),
    );
  }

  Future<void> _confirmLeaveHousehold(
    BuildContext context,
    WidgetRef ref, {
    required Household household,
    required List<Member> members,
  }) async {
    final isLastMember = members.length <= 1;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Leave Household?'),
        content: Text(
          isLastMember
              ? 'You are the last member in "${household.name}". '
                  'If no one rejoins within 3 days, this group will be '
                  'automatically deleted.'
              : 'You will leave "${household.name}" and return to the start screen. '
                  'You can join again with an invite code or create a new group.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Leave Group'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      await ref.read(householdServiceProvider).leaveHousehold(
            household: household,
            myUid: myUid,
            currentMembers: members,
          );
      ref.read(sessionNoticeProvider.notifier).clear();
      await ref.read(activeHouseholdIdProvider.notifier).setHousehold(null);
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Bad state: ', '')),
        ),
      );
    }
  }

  void _showSettingsSheet(
    BuildContext context,
    WidgetRef ref,
    Household household,
  ) {
    final nameCtrl = TextEditingController(text: household.name);
    var enablePoints = household.enablePoints;
    var allowMembersCreateEvents = household.allowMembersCreateEvents;
    var maxMembers = household.maxMembers;
    var saving = false;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(ctx).viewInsets.bottom,
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Group Settings',
                  style: Theme.of(ctx).textTheme.titleLarge,
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Group Name',
                    prefixIcon: Icon(Icons.home_outlined),
                  ),
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Enable Points & Penalties'),
                  subtitle: const Text('Track points for chores (optional)'),
                  value: enablePoints,
                  onChanged: (v) => setState(() => enablePoints = v),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Members Can Add Calendar Events'),
                  subtitle: const Text(
                    'When off, only Admins can add shared family events',
                  ),
                  value: allowMembersCreateEvents,
                  onChanged: (v) =>
                      setState(() => allowMembersCreateEvents = v),
                ),
                const SizedBox(height: 10),
                TokaAdvancedSection(
                  title: 'Advanced',
                  subtitle: 'Member limit & invite code rotation',
                  activeHighlights: [
                    if (maxMembers != 10) 'Max $maxMembers members',
                  ],
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Max Members'),
                        Text(
                          '$maxMembers',
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            color: TokaColors.primary,
                          ),
                        ),
                      ],
                    ),
                    Slider(
                      min: 2,
                      max: 20,
                      divisions: 18,
                      value: maxMembers.toDouble(),
                      onChanged: (v) => setState(() => maxMembers = v.round()),
                    ),
                    const SizedBox(height: 6),
                    OutlinedButton.icon(
                      onPressed: () async {
                        await ref
                            .read(householdServiceProvider)
                            .regenerateInviteCode(household);
                        if (ctx.mounted) {
                          ScaffoldMessenger.of(ctx).showSnackBar(
                            const SnackBar(
                              content: Text('Invite code regenerated'),
                            ),
                          );
                        }
                      },
                      icon: const Icon(Icons.refresh_rounded),
                      label: const Text('Regenerate Invite Code'),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: saving
                      ? null
                      : () async {
                          setState(() => saving = true);
                          await ref
                              .read(householdServiceProvider)
                              .updateSettings(
                                householdId: household.id,
                                name: nameCtrl.text,
                                enablePoints: enablePoints,
                                allowMembersCreateEvents:
                                    allowMembersCreateEvents,
                                maxMembers: maxMembers,
                              );
                          if (ctx.mounted) Navigator.pop(ctx);
                        },
                  icon: const Icon(Icons.check_rounded),
                  label: const Text('Save Settings'),
                ),
                const SizedBox(height: 20),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: TokaColors.dangerContainer,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: TokaColors.danger.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Row(
                        children: [
                          Icon(
                            Icons.warning_amber_rounded,
                            color: TokaColors.danger,
                          ),
                          SizedBox(width: 8),
                          Text(
                            'Danger Zone',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              color: TokaColors.danger,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Permanently delete this group and all shared chores, '
                        'calendar events, rules, and activity logs. Individual '
                        'user accounts are never deleted.',
                        style: TextStyle(fontSize: 13),
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: TokaColors.danger,
                          side: const BorderSide(color: TokaColors.danger),
                        ),
                        onPressed: () {
                          Navigator.pop(ctx);
                          _showDeleteGroupDialog(context, ref, household);
                        },
                        icon: const Icon(Icons.delete_forever_rounded),
                        label: const Text('Delete Group'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Deliberate, multi-step Admin Delete Group confirmation workflow:
  /// 1. Destructive warning listing affected data.
  /// 2. Manual exact-name re-entry (button disabled until exact match).
  /// 3. Final confirmation step before executing backend-verified deletion.
  void _showDeleteGroupDialog(
    BuildContext context,
    WidgetRef ref,
    Household household,
  ) {
    final confirmCtrl = TextEditingController();
    var step = 1; // 1 = type exact name, 2 = final confirmation
    var deleting = false;
    String? error;

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) {
          final exactMatch = confirmCtrl.text.trim() == household.name.trim();
          return AlertDialog(
            title: Row(
              children: [
                const Icon(Icons.delete_forever_rounded, color: TokaColors.danger),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    step == 1 ? 'Delete Group' : 'Final Confirmation',
                    style: const TextStyle(color: TokaColors.danger),
                  ),
                ),
              ],
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (step == 1) ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: TokaColors.dangerContainer,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Text(
                        'This action is permanent and cannot be undone.\n\n'
                        'Deleting this group will permanently remove:\n'
                        '• All group memberships & invite code\n'
                        '• All chores and schedules\n'
                        '• All shared family calendar events\n'
                        '• All privilege rules and activity logs\n\n'
                        'Members\' personal accounts are NOT deleted.',
                        style: TextStyle(fontSize: 13, height: 1.4),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'To confirm, type the exact group name below:',
                      style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w600,
                            color: TokaColors.ink,
                          ),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: TokaColors.surfaceContainer,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: TokaColors.border),
                      ),
                      child: Text(
                        household.name,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: confirmCtrl,
                      autofocus: true,
                      decoration: const InputDecoration(
                        labelText: 'Type exact group name',
                        hintText: 'Exact match required',
                      ),
                      onChanged: (_) => setState(() => error = null),
                    ),
                  ] else ...[
                    Text(
                      'Are you completely sure you want to permanently delete '
                      '"${household.name}" for all ${household.memberCount} member(s)?',
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'This cannot be undone once confirmed.',
                      style: TextStyle(color: TokaColors.danger, fontSize: 13),
                    ),
                  ],
                  if (error != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      error!,
                      style: const TextStyle(
                        color: TokaColors.danger,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: deleting
                    ? null
                    : () {
                        if (step == 2) {
                          setState(() => step = 1);
                        } else {
                          Navigator.pop(ctx);
                        }
                      },
                child: Text(step == 2 ? 'Back' : 'Cancel'),
              ),
              if (step == 1)
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: TokaColors.danger,
                  ),
                  onPressed: exactMatch ? () => setState(() => step = 2) : null,
                  child: const Text('Continue'),
                )
              else
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: TokaColors.danger,
                  ),
                  onPressed: deleting
                      ? null
                      : () async {
                          setState(() {
                            deleting = true;
                            error = null;
                          });
                          try {
                            await ref
                                .read(householdServiceProvider)
                                .deleteHousehold(
                                  householdId: household.id,
                                  adminUid: myUid,
                                  confirmedGroupName: confirmCtrl.text,
                                );
                            if (ctx.mounted) Navigator.pop(ctx);
                            ref.read(sessionNoticeProvider.notifier).setNotice(
                                  'Group "${household.name}" was permanently deleted.',
                                );
                            await ref
                                .read(activeHouseholdIdProvider.notifier)
                                .setHousehold(null);
                          } catch (e) {
                            if (ctx.mounted) {
                              setState(() {
                                deleting = false;
                                error = e
                                    .toString()
                                    .replaceFirst('Bad state: ', '');
                              });
                            }
                          }
                        },
                  child: deleting
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text('Permanently Delete'),
                ),
            ],
          );
        },
      ),
    );
  }

  void _showPointsDialog(
    BuildContext context,
    WidgetRef ref,
    Household household,
    Member target,
  ) {
    final deltaCtrl = TextEditingController(text: '10');
    final noteCtrl = TextEditingController();
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Adjust Points: ${target.username}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: deltaCtrl,
              keyboardType:
                  const TextInputType.numberWithOptions(signed: true),
              decoration: const InputDecoration(
                labelText: 'Points (+/-)',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: noteCtrl,
              decoration: const InputDecoration(labelText: 'Reason'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              final delta = int.tryParse(deltaCtrl.text.trim()) ?? 0;
              await ref.read(householdServiceProvider).adjustMemberPoints(
                    householdId: household.id,
                    targetUid: target.uid,
                    adminUid: myUid,
                    delta: delta,
                    note: noteCtrl.text,
                  );
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Apply'),
          ),
        ],
      ),
    );
  }

  void _showUnlockRuleDialog(
    BuildContext context,
    WidgetRef ref,
    Household household,
    List<Member> members,
    List<ChoreTask> tasks,
  ) {
    final titleCtrl = TextEditingController(text: 'Computer & Gaming');
    final lockedCtrl = TextEditingController(
      text: 'No computers until these chores are done',
    );
    final unlockedCtrl = TextEditingController(
      text: 'All done — you can play your games!',
    );
    var appliesToEveryone = true;
    final selectedMemberUids = <String>{};
    final selectedTaskIds = <String>{};

    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('New Privilege Rule'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Privilege Name',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: lockedCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Locked Message',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: unlockedCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Unlocked Message',
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Applies To:',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 6),
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: true, label: Text('Everyone')),
                    ButtonSegment(value: false, label: Text('Select Members')),
                  ],
                  selected: {appliesToEveryone},
                  onSelectionChanged: (s) =>
                      setState(() => appliesToEveryone = s.first),
                ),
                if (!appliesToEveryone) ...[
                  const SizedBox(height: 6),
                  ...members.map(
                    (m) => CheckboxListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(m.username),
                      value: selectedMemberUids.contains(m.uid),
                      onChanged: (checked) {
                        setState(() {
                          if (checked == true) {
                            selectedMemberUids.add(m.uid);
                          } else {
                            selectedMemberUids.remove(m.uid);
                          }
                        });
                      },
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                const Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Required Chores:',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                ...tasks.map(
                  (t) => CheckboxListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(t.title),
                    value: selectedTaskIds.contains(t.id),
                    onChanged: (checked) {
                      setState(() {
                        if (checked == true) {
                          selectedTaskIds.add(t.id);
                        } else {
                          selectedTaskIds.remove(t.id);
                        }
                      });
                    },
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                if (titleCtrl.text.trim().isEmpty || selectedTaskIds.isEmpty) {
                  return;
                }
                if (!appliesToEveryone && selectedMemberUids.isEmpty) {
                  return;
                }
                await ref.read(householdServiceProvider).saveUnlockRule(
                      household.id,
                      UnlockRule(
                        id: '',
                        title: titleCtrl.text.trim(),
                        lockedMessage: lockedCtrl.text.trim(),
                        unlockedMessage: unlockedCtrl.text.trim(),
                        targetUid: appliesToEveryone
                            ? ChoreTask.assignAll
                            : selectedMemberUids.first,
                        targetUids: appliesToEveryone
                            ? const []
                            : selectedMemberUids.toList(),
                        requiredTaskIds: selectedTaskIds.toList(),
                      ),
                    );
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }
}
