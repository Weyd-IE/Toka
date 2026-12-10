import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/member.dart';
import '../providers/app_providers.dart';
import '../services/notification_service.dart';
import 'family_board_screen.dart';
import 'my_chores_screen.dart';
import 'task_editor_modal.dart';

class HomeShell extends ConsumerStatefulWidget {
  final String myUid;

  const HomeShell({super.key, required this.myUid});

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell> {
  int _tabIndex = 0;
  bool _requestedNotifPerms = false;
  DateTime? _lastSweepAt;

  @override
  void initState() {
    super.initState();
    _initNotifications();
  }

  Future<void> _initNotifications() async {
    if (_requestedNotifPerms) return;
    _requestedNotifPerms = true;
    await NotificationService.instance.init();
    await NotificationService.instance.requestPermissions();
  }

  @override
  Widget build(BuildContext context) {
    final householdAsync = ref.watch(householdStreamProvider);
    final membersAsync = ref.watch(membersStreamProvider);
    final tasksAsync = ref.watch(tasksStreamProvider);
    final updateAsync = ref.watch(updateAvailableProvider);

    final household = householdAsync.value;
    final members = membersAsync.value ?? const <Member>[];
    final tasks = tasksAsync.value ?? const [];

    // If current user's member document was deleted (removed by Admin), return to onboarding.
    if (household != null &&
        membersAsync.hasValue &&
        !members.any((m) => m.uid == widget.myUid)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        ref.read(activeHouseholdIdProvider.notifier).setHousehold(null);
      });
    }

    final me = members.where((m) => m.uid == widget.myUid).firstOrNull;
    final isAdmin = me?.isAdmin ?? false;
    final allMemberUids = members.map((m) => m.uid).toList();

    // Foreground rollover & notification rescheduling (throttled to avoid spin).
    if (household != null && tasksAsync.hasValue && members.isNotEmpty) {
      final now = DateTime.now();
      if (_lastSweepAt == null ||
          now.difference(_lastSweepAt!).inSeconds >= 30) {
        _lastSweepAt = now;
        Future.microtask(() async {
          await ref.read(taskServiceProvider).runRolloverSweep(
                household: household,
                tasks: tasks,
                allMemberUids: allMemberUids,
              );
          await NotificationService.instance.rescheduleForMember(
            tasks: tasks,
            memberUid: widget.myUid,
            allMemberUids: allMemberUids,
          );
        });
      }
    }

    final updateInfo = updateAsync.value;

    return Scaffold(
      appBar: AppBar(
        title: Text(household?.name ?? 'Household Chores'),
        actions: [
          if (me != null)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Chip(
                label: Text(me.isAdmin ? '${me.username} · Admin' : me.username),
                visualDensity: VisualDensity.compact,
              ),
            ),
        ],
      ),
      body: Column(
        children: [
          if (updateInfo != null)
            MaterialBanner(
              content: Text(
                'Update available: v${updateInfo.versionName}',
              ),
              leading: const Icon(Icons.system_update_alt),
              actions: [
                TextButton(
                  onPressed: () {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('APK URL: ${updateInfo.apkUrl}')),
                    );
                  },
                  child: const Text('Get APK'),
                ),
              ],
            ),
          Expanded(
            child: IndexedStack(
              index: _tabIndex,
              children: [
                MyChoresScreen(myUid: widget.myUid),
                FamilyBoardScreen(myUid: widget.myUid),
              ],
            ),
          ),
        ],
      ),
      floatingActionButton: isAdmin && household != null
          ? FloatingActionButton.extended(
              onPressed: () {
                showModalBottomSheet<void>(
                  context: context,
                  isScrollControlled: true,
                  useSafeArea: true,
                  builder: (_) => TaskEditorModal(
                    household: household,
                    members: members,
                    adminUid: widget.myUid,
                  ),
                );
              },
              icon: const Icon(Icons.add),
              label: const Text('New Chore'),
            )
          : null,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tabIndex,
        onDestinationSelected: (i) => setState(() => _tabIndex = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.checklist_rounded),
            label: 'My Chores',
          ),
          NavigationDestination(
            icon: Icon(Icons.groups_rounded),
            label: 'Family Board',
          ),
        ],
      ),
    );
  }
}
