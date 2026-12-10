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

class FamilyBoardScreen extends ConsumerWidget {
  final String myUid;

  const FamilyBoardScreen({super.key, required this.myUid});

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

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
      children: [
        Card(
          child: ListTile(
            leading: const Icon(Icons.vpn_key_rounded),
            title: Text('Invite Code: $formattedCode'),
            subtitle: Text(
              'Members: ${household.memberCount}/${household.maxMembers}',
            ),
            trailing: Wrap(
              spacing: 4,
              children: [
                IconButton(
                  tooltip: 'Copy invite code',
                  icon: const Icon(Icons.copy),
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: formattedCode));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Invite code copied')),
                    );
                  },
                ),
                if (isAdmin)
                  IconButton(
                    tooltip: 'Regenerate code',
                    icon: const Icon(Icons.refresh),
                    onPressed: () => ref
                        .read(householdServiceProvider)
                        .regenerateInviteCode(household),
                  ),
                if (isAdmin)
                  IconButton(
                    tooltip: 'Household settings',
                    icon: const Icon(Icons.settings),
                    onPressed: () => _showSettingsDialog(context, ref, household),
                  ),
              ],
            ),
          ),
        ),
        if (isAdmin && adminCount <= 1 && members.length > 1) ...[
          const SizedBox(height: 8),
          Card(
            color: Theme.of(context).colorScheme.secondaryContainer,
            child: const ListTile(
              leading: Icon(Icons.info_outline),
              title: Text('Tip: Promote a second Admin'),
              subtitle: Text(
                'If the only Admin loses their phone or clears app data, '
                'another Admin can still manage the household.',
              ),
            ),
          ),
        ],
        const SizedBox(height: 16),
        Text(
          'Family Members',
          style: Theme.of(context)
              .textTheme
              .titleMedium
              ?.copyWith(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        ...members.map((m) {
          final mTasks = tasks.where((t) => t.isVisibleToMember(m.uid)).toList();
          final doneCount = mTasks
              .where((t) => t.isCompletedFor(m.uid, allMemberUids))
              .length;
          return Card(
            child: ListTile(
              leading: CircleAvatar(
                child: Text(
                  m.username.isNotEmpty ? m.username[0].toUpperCase() : '?',
                ),
              ),
              title: Text('${m.username}${m.uid == myUid ? ' (You)' : ''}'),
              subtitle: Text(
                '${m.isAdmin ? 'Admin' : 'Member'} · $doneCount/${mTasks.length} done'
                '${household.enablePoints ? ' · ${m.points} pts' : ''}',
              ),
              trailing: isAdmin && m.uid != myUid
                  ? PopupMenuButton<String>(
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
                            m.isAdmin ? 'Demote to Member' : 'Promote to Admin',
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
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Privilege Gate Rules',
              style: Theme.of(context)
                  .textTheme
                  .titleMedium
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
            if (isAdmin)
              TextButton.icon(
                onPressed: () =>
                    _showUnlockRuleDialog(context, ref, household, members, tasks),
                icon: const Icon(Icons.add),
                label: const Text('Add Rule'),
              ),
          ],
        ),
        if (rules.isEmpty)
          const Text('No privilege rules set (e.g., "No gaming until dishes are done").')
        else
          ...rules.map((r) {
            final targetName = r.targetUid == ChoreTask.assignAll
                ? 'Everyone'
                : (memberNames[r.targetUid] ?? 'Member');
            return Card(
              child: ListTile(
                leading: const Icon(Icons.lock_clock_rounded),
                title: Text(r.title),
                subtitle: Text('$targetName · ${r.lockedMessage}'),
                trailing: isAdmin
                    ? IconButton(
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () => ref
                            .read(householdServiceProvider)
                            .deleteUnlockRule(household.id, r.id),
                      )
                    : null,
              ),
            );
          }),
        const SizedBox(height: 16),
        Text(
          'Activity & Overdue Feed',
          style: Theme.of(context)
              .textTheme
              .titleMedium
              ?.copyWith(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        if (logs.isEmpty)
          const Text('No activity recorded yet.')
        else
          ...logs.map((log) {
            final who = log.actorUid == ChoreTask.assignAll
                ? 'Everyone'
                : (memberNames[log.actorUid] ?? 'Member');
            final label = switch (log.reason) {
              LogReason.completed => '$who completed ${log.taskTitle}',
              LogReason.completedLate => '$who completed ${log.taskTitle} (late)',
              LogReason.completedExtra => '$who did extra: ${log.taskTitle}',
              LogReason.missedDeadline =>
                'Missed: ${log.taskTitle} (${log.dueDateStr})',
              LogReason.reopenedByAdmin => '$who reopened ${log.taskTitle}',
              LogReason.manualPointsAdjusted =>
                '${log.taskTitle} (${log.pointsDelta >= 0 ? '+' : ''}${log.pointsDelta} pts)',
            };
            return ListTile(
              dense: true,
              leading: Icon(
                log.isMissed ? Icons.error_outline : Icons.check_circle_outline,
                color: log.isMissed
                    ? (log.resolution == LogResolution.excused
                        ? Colors.grey
                        : Theme.of(context).colorScheme.error)
                    : Colors.green,
              ),
              title: Text(label),
              subtitle: log.isMissed && log.resolution != LogResolution.unresolved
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
          }),
        const SizedBox(height: 24),
        OutlinedButton.icon(
          onPressed: () async {
            try {
              await ref.read(householdServiceProvider).leaveHousehold(
                    household: household,
                    myUid: myUid,
                    currentMembers: members,
                  );
              await ref
                  .read(activeHouseholdIdProvider.notifier)
                  .setHousehold(null);
            } catch (e) {
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text(e.toString())),
              );
            }
          },
          icon: const Icon(Icons.logout),
          label: const Text('Leave Household'),
        ),
      ],
    );
  }

  void _showSettingsDialog(
    BuildContext context,
    WidgetRef ref,
    Household household,
  ) {
    var enablePoints = household.enablePoints;
    var maxMembers = household.maxMembers;
    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Household Settings'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SwitchListTile(
                title: const Text('Enable Points & Penalties'),
                subtitle: const Text('Optional (off by default)'),
                value: enablePoints,
                onChanged: (v) => setState(() => enablePoints = v),
              ),
              ListTile(
                title: Text('Max Members: $maxMembers'),
                subtitle: Slider(
                  min: 2,
                  max: 20,
                  divisions: 18,
                  value: maxMembers.toDouble(),
                  onChanged: (v) => setState(() => maxMembers = v.round()),
                ),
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
                await ref.read(householdServiceProvider).updateSettings(
                      householdId: household.id,
                      enablePoints: enablePoints,
                      maxMembers: maxMembers,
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
            const SizedBox(height: 8),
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
    final lockedCtrl =
        TextEditingController(text: 'No computers until these chores are done');
    final unlockedCtrl =
        TextEditingController(text: 'All done — you can play your games!');
    var targetUid = ChoreTask.assignAll;
    final selectedTaskIds = <String>{};

    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('New Privilege Rule'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(labelText: 'Privilege Name'),
                ),
                TextField(
                  controller: lockedCtrl,
                  decoration: const InputDecoration(labelText: 'Locked Message'),
                ),
                TextField(
                  controller: unlockedCtrl,
                  decoration: const InputDecoration(labelText: 'Unlocked Message'),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: targetUid,
                  decoration: const InputDecoration(labelText: 'Applies To'),
                  items: [
                    const DropdownMenuItem(
                      value: ChoreTask.assignAll,
                      child: Text('Everyone'),
                    ),
                    ...members.map(
                      (m) => DropdownMenuItem(
                        value: m.uid,
                        child: Text(m.username),
                      ),
                    ),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => targetUid = v);
                  },
                ),
                const SizedBox(height: 8),
                const Align(
                  alignment: Alignment.centerLeft,
                  child: Text('Required Chores:'),
                ),
                ...tasks.map(
                  (t) => CheckboxListTile(
                    dense: true,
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
                await ref.read(householdServiceProvider).saveUnlockRule(
                      household.id,
                      UnlockRule(
                        id: '',
                        title: titleCtrl.text.trim(),
                        lockedMessage: lockedCtrl.text.trim(),
                        unlockedMessage: unlockedCtrl.text.trim(),
                        targetUid: targetUid,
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
