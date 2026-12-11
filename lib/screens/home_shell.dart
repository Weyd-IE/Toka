import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/calendar_event.dart';
import '../models/member.dart';
import '../providers/app_providers.dart';
import '../services/notification_service.dart';
import '../theme/toka_theme.dart';
import '../widgets/toka_widgets.dart';
import 'calendar_screen.dart';
import 'event_editor_modal.dart';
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
  bool _evictionScheduled = false;
  DateTime? _lastSweepAt;
  String _lastNotifSignature = '';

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

  bool _isPermissionDenied(Object? error) {
    return error is FirebaseException && error.code == 'permission-denied';
  }

  void _scheduleReturnToOnboarding(String reason) {
    if (_evictionScheduled) return;
    _evictionScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      ref.read(sessionNoticeProvider.notifier).setNotice(reason);
      await ref.read(activeHouseholdIdProvider.notifier).setHousehold(null);
    });
  }

  Future<void> _manualRefresh() async {
    final household = ref.read(householdStreamProvider).value;
    final members = ref.read(membersStreamProvider).value ?? const <Member>[];
    final tasks = ref.read(tasksStreamProvider).value ?? const [];
    final events =
        ref.read(calendarEventsStreamProvider).value ?? const <CalendarEvent>[];
    final allMemberUids = members.map((m) => m.uid).toList();

    _lastSweepAt = DateTime.now();
    if (household != null && !household.deleting && members.isNotEmpty) {
      await ref.read(taskServiceProvider).runRolloverSweep(
            household: household,
            tasks: tasks,
            allMemberUids: allMemberUids,
          );
      await NotificationService.instance.rescheduleForMember(
        tasks: tasks,
        events: events,
        memberUid: widget.myUid,
        allMemberUids: allMemberUids,
      );
    }
    ref.invalidate(minuteTickProvider);
  }

  @override
  Widget build(BuildContext context) {
    final activeId = ref.watch(activeHouseholdIdProvider);
    final householdAsync = ref.watch(householdStreamProvider);
    final myMemberAsync = ref.watch(myMemberStreamProvider);
    final membersAsync = ref.watch(membersStreamProvider);
    final tasksAsync = ref.watch(tasksStreamProvider);
    final eventsAsync = ref.watch(calendarEventsStreamProvider);
    final updateAsync = ref.watch(updateAvailableProvider);
    final tickNow = ref.watch(minuteTickProvider).value ?? DateTime.now();

    final household = householdAsync.value;
    final members = membersAsync.value ?? const <Member>[];
    final tasks = tasksAsync.value ?? const [];
    final events = eventsAsync.value ?? const <CalendarEvent>[];

    // Safe, race-free membership guard:
    // Never evict while streams are still loading/reloading (which can carry
    // stale empty values OR stale permission-denied errors from a previously
    // deleted group). Only evict on confirmed absence or active permission-denied.
    if (activeId != null && activeId.isNotEmpty) {
      final householdDenied = !householdAsync.isLoading &&
          householdAsync.hasError &&
          _isPermissionDenied(householdAsync.error);
      final memberDenied = !myMemberAsync.isLoading &&
          myMemberAsync.hasError &&
          _isPermissionDenied(myMemberAsync.error);

      if (householdDenied || memberDenied) {
        _scheduleReturnToOnboarding(
          'This group is no longer accessible. It may have been deleted or your membership ended.',
        );
      } else if (!householdAsync.isLoading &&
          householdAsync.hasValue &&
          household == null) {
        _scheduleReturnToOnboarding(
          'This group was deleted by an Admin.',
        );
      } else if (household != null &&
          household.id == activeId &&
          !myMemberAsync.isLoading &&
          myMemberAsync.hasValue &&
          myMemberAsync.value == null &&
          !membersAsync.isLoading &&
          membersAsync.hasValue &&
          !members.any((m) => m.uid == widget.myUid)) {
        _scheduleReturnToOnboarding(
          'You are no longer a member of ${household.name}.',
        );
      }
    }

    final me = myMemberAsync.value ??
        members.where((m) => m.uid == widget.myUid).firstOrNull;
    final isAdmin = me?.isAdmin ?? false;
    final allMemberUids = members.map((m) => m.uid).toList();

    // Seamless 1-minute rollover & immediate persistent notification sync
    // whenever tasks/events change or a minute ticks.
    if (household != null &&
        !household.deleting &&
        tasksAsync.hasValue &&
        members.isNotEmpty) {
      final sig =
          '${tasks.map((t) => '${t.id}:${t.status.value}:${t.roundCompletions.length}:${t.completedByUids.length}').join(',')}|'
          '${events.map((e) => '${e.id}:${e.startAt.millisecondsSinceEpoch}:${e.endAt.millisecondsSinceEpoch}:${e.attendance[widget.myUid]?.value}').join(',')}';
      final dueForPeriodicSweep = _lastSweepAt == null ||
          tickNow.difference(_lastSweepAt!).inSeconds >= 55;
      final dataChanged = sig != _lastNotifSignature;

      if (dueForPeriodicSweep || dataChanged) {
        _lastSweepAt = tickNow;
        _lastNotifSignature = sig;
        Future.microtask(() async {
          if (dueForPeriodicSweep) {
            await ref.read(taskServiceProvider).runRolloverSweep(
                  household: household,
                  tasks: tasks,
                  allMemberUids: allMemberUids,
                );
          }
          await NotificationService.instance.rescheduleForMember(
            tasks: tasks,
            events: events,
            memberUid: widget.myUid,
            allMemberUids: allMemberUids,
          );
        });
      }
    }

    final updateInfo = updateAsync.value;

    Widget? fab;
    if (household != null && !household.deleting) {
      if (_tabIndex == 0 && isAdmin) {
        fab = FloatingActionButton.extended(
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
          icon: const Icon(Icons.add_task_rounded),
          label: const Text('New Chore'),
        );
      } else if (_tabIndex == 1) {
        fab = FloatingActionButton.extended(
          onPressed: () {
            showModalBottomSheet<void>(
              context: context,
              isScrollControlled: true,
              useSafeArea: true,
              builder: (_) => EventEditorModal(
                household: household,
                members: members,
                myUid: widget.myUid,
                isAdmin: isAdmin,
              ),
            );
          },
          icon: const Icon(Icons.add_rounded),
          label: const Text('New Event'),
        );
      }
    }

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(6),
          child: SketchWavyDivider(color: TokaColors.paperLines, strokeWidth: 1.8),
        ),
        title: Row(
          children: [
            const TokaLogo(size: 32, elevated: false),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                household?.name ?? 'Toka',
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        actions: [
          if (me != null)
            Padding(
              padding: const EdgeInsets.only(right: 14),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: me.isAdmin
                      ? TokaColors.markerOrange
                      : TokaColors.stickyYellow,
                  borderRadius: TokaColors.sketchPillRadius,
                  border: Border.all(
                    color: TokaColors.ink.withValues(alpha: 0.55),
                    width: 1.4,
                  ),
                  boxShadow: TokaColors.sketchShadow(offset: 2),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      me.isAdmin
                          ? Icons.verified_user_rounded
                          : Icons.person_rounded,
                      size: 15,
                      color: TokaColors.ink,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      me.isAdmin ? '${me.username} · Admin' : me.username,
                      style: const TextStyle(
                        fontFamily: TokaFonts.handwritten,
                        fontSize: 14,
                        color: TokaColors.ink,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
      body: SketchPaperBackground(
        child: Column(
          children: [
          if (updateInfo != null)
            MaterialBanner(
              backgroundColor: TokaColors.infoContainer,
              content: Text(
                'Update available: v${updateInfo.versionName}',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              leading: const Icon(
                Icons.system_update_alt_rounded,
                color: TokaColors.info,
              ),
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
                MyChoresScreen(
                  myUid: widget.myUid,
                  onOpenCalendar: () => setState(() => _tabIndex = 1),
                  onRefresh: _manualRefresh,
                ),
                CalendarScreen(
                  myUid: widget.myUid,
                  onRefresh: _manualRefresh,
                ),
                FamilyBoardScreen(
                  myUid: widget.myUid,
                  onRefresh: _manualRefresh,
                ),
              ],
            ),
          ),
          ],
        ),
      ),
      floatingActionButton: fab,
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SketchWavyDivider(
            color: TokaColors.paperLines,
            strokeWidth: 1.8,
            height: 4,
          ),
          NavigationBar(
            selectedIndex: _tabIndex,
            onDestinationSelected: (i) => setState(() => _tabIndex = i),
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.checklist_rounded),
                selectedIcon: Icon(Icons.checklist_rounded),
                label: 'Chores',
              ),
              NavigationDestination(
                icon: Icon(Icons.calendar_month_outlined),
                selectedIcon: Icon(Icons.calendar_month_rounded),
                label: 'Calendar',
              ),
              NavigationDestination(
                icon: Icon(Icons.groups_outlined),
                selectedIcon: Icon(Icons.groups_rounded),
                label: 'Family',
              ),
            ],
          ),
        ],
      ),
    );
  }
}
