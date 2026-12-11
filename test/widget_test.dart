import 'dart:async';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toka/models/activity_log.dart';
import 'package:toka/models/calendar_event.dart';
import 'package:toka/models/chore_task.dart';
import 'package:toka/models/household.dart';
import 'package:toka/models/member.dart';
import 'package:toka/models/unlock_rule.dart';
import 'package:toka/providers/app_providers.dart';
import 'package:toka/screens/calendar_screen.dart';
import 'package:toka/screens/event_editor_modal.dart';
import 'package:toka/screens/family_board_screen.dart';
import 'package:toka/screens/home_shell.dart';
import 'package:toka/screens/onboarding_screen.dart';
import 'package:toka/screens/task_editor_modal.dart';
import 'package:toka/services/household_service.dart';
import 'package:toka/services/task_service.dart';
import 'package:toka/services/update_check_service.dart';
import 'package:toka/theme/toka_theme.dart';
import 'package:toka/widgets/toka_widgets.dart';

class _FixedHouseholdNotifier extends ActiveHouseholdNotifier {
  final String? _initial;
  _FixedHouseholdNotifier(this._initial);

  @override
  String? build() => _initial;

  @override
  Future<void> loadSaved() async {}

  @override
  Future<void> setHousehold(String? id) async {
    state = id;
  }
}

void main() {
  testWidgets('OnboardingScreen validates empty display name and has collapsed Advanced section',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: TokaTheme.light(),
          home: const OnboardingScreen(),
        ),
      ),
    );

    // Advanced section is collapsed by default
    expect(find.text('Advanced'), findsOneWidget);
    expect(find.text('Enable Points & Rewards'), findsNothing);

    await tester.ensureVisible(find.text('Create Household'));
    await tester.tap(find.text('Create Household'));
    await tester.pump();
    expect(find.text('Enter your display name'), findsOneWidget);

    // Expanding Advanced reveals group options
    await tester.tap(find.text('Advanced'));
    await tester.pumpAndSettle();
    expect(find.text('Enable Points & Rewards'), findsOneWidget);
    expect(find.text('Members Can Add Calendar Events'), findsOneWidget);
  });

  testWidgets('HomeShell hides New Chore FAB for Member and shows for Admin + Calendar tab',
      (tester) async {
    final hh = Household(
      id: 'hh1',
      name: 'Home',
      inviteCode: 'FAM84X',
      createdBy: 'parent1',
      enablePoints: false,
    );
    const members = [
      Member(uid: 'parent1', username: 'Mom', role: MemberRole.admin),
      Member(uid: 'kid1', username: 'Alex', role: MemberRole.member),
    ];

    buildOverrides(String uid) => [
          taskServiceProvider.overrideWithValue(
            TaskService(db: FakeFirebaseFirestore()),
          ),
          activeHouseholdIdProvider
              .overrideWith(() => _FixedHouseholdNotifier('hh1')),
          householdStreamProvider.overrideWith((_) => Stream.value(hh)),
          myMemberStreamProvider.overrideWith(
            (_) => Stream.value(members.firstWhere((m) => m.uid == uid)),
          ),
          membersStreamProvider.overrideWith((_) => Stream.value(members)),
          tasksStreamProvider
              .overrideWith((_) => Stream.value(const <ChoreTask>[])),
          calendarEventsStreamProvider
              .overrideWith((_) => Stream.value(const <CalendarEvent>[])),
          activityLogsStreamProvider
              .overrideWith((_) => Stream.value(const <ActivityLog>[])),
          unlockRulesStreamProvider
              .overrideWith((_) => Stream.value(const <UnlockRule>[])),
          updateAvailableProvider.overrideWith((_) async => null),
          minuteTickProvider.overrideWith((_) => Stream.value(DateTime(2026, 12, 11, 10, 0))),
        ];

    // Member view: no New Chore FAB, no points badge
    await tester.pumpWidget(
      ProviderScope(
        overrides: buildOverrides('kid1'),
        child: MaterialApp(
          theme: TokaTheme.light(),
          home: const HomeShell(myUid: 'kid1'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('New Chore'), findsNothing);
    expect(find.textContaining('pts'), findsNothing);

    // Switching to Calendar tab shows New Event FAB for member
    await tester.tap(find.text('Calendar'));
    await tester.pumpAndSettle();
    expect(find.text('New Event'), findsOneWidget);

    // Admin view: New Chore FAB is visible on Chores tab
    await tester.pumpWidget(
      ProviderScope(
        key: const ValueKey('admin_scope'),
        overrides: buildOverrides('parent1'),
        child: MaterialApp(
          theme: TokaTheme.light(),
          home: const HomeShell(key: ValueKey('admin'), myUid: 'parent1'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('New Chore'), findsOneWidget);
  });

  testWidgets(
      'HomeShell does NOT bounce user back to onboarding while member stream is still loading after creating a new group',
      (tester) async {
    final hh = Household(
      id: 'hh_new',
      name: 'Fresh Group',
      inviteCode: 'NEW123',
      createdBy: 'u1',
    );
    final memberController = StreamController<Member?>.broadcast();
    final membersController = StreamController<List<Member>>.broadcast();

    final container = ProviderContainer(
      overrides: [
        taskServiceProvider.overrideWithValue(
          TaskService(db: FakeFirebaseFirestore()),
        ),
        activeHouseholdIdProvider
            .overrideWith(() => _FixedHouseholdNotifier('hh_new')),
        householdStreamProvider.overrideWith((_) => Stream.value(hh)),
        // Simulate household resolving before member stream emits
        myMemberStreamProvider.overrideWith((_) => memberController.stream),
        membersStreamProvider.overrideWith((_) => membersController.stream),
        tasksStreamProvider
            .overrideWith((_) => Stream.value(const <ChoreTask>[])),
        calendarEventsStreamProvider
            .overrideWith((_) => Stream.value(const <CalendarEvent>[])),
        activityLogsStreamProvider
            .overrideWith((_) => Stream.value(const <ActivityLog>[])),
        unlockRulesStreamProvider
            .overrideWith((_) => Stream.value(const <UnlockRule>[])),
        updateAvailableProvider.overrideWith((_) async => null),
        minuteTickProvider.overrideWith((_) => Stream.value(DateTime(2026, 12, 11, 10, 0))),
      ],
    );
    addTearDown(() async {
      container.dispose();
      await memberController.close();
      await membersController.close();
    });

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: TokaTheme.light(),
          home: const HomeShell(myUid: 'u1'),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    // Active household MUST remain 'hh_new' (not reset to null!).
    expect(container.read(activeHouseholdIdProvider), 'hh_new');

    // Now member stream emits the creator
    const creator = Member(uid: 'u1', username: 'Mom', role: MemberRole.admin);
    memberController.add(creator);
    membersController.add(const [creator]);
    await tester.pumpAndSettle();

    expect(container.read(activeHouseholdIdProvider), 'hh_new');
    expect(find.text('Fresh Group'), findsOneWidget);
  });

  testWidgets('Admin Delete Group requires exact group name before enabling Continue',
      (tester) async {
    final hhService = HouseholdService(db: FakeFirebaseFirestore());
    const hh = Household(
      id: 'hh1',
      name: 'Rivera Home',
      inviteCode: 'FAM84X',
      createdBy: 'admin1',
    );
    const members = [
      Member(uid: 'admin1', username: 'Mom', role: MemberRole.admin),
    ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          householdServiceProvider.overrideWithValue(hhService),
          activeHouseholdIdProvider
              .overrideWith(() => _FixedHouseholdNotifier('hh1')),
          householdStreamProvider.overrideWith((_) => Stream.value(hh)),
          membersStreamProvider.overrideWith((_) => Stream.value(members)),
          tasksStreamProvider
              .overrideWith((_) => Stream.value(const <ChoreTask>[])),
          activityLogsStreamProvider
              .overrideWith((_) => Stream.value(const <ActivityLog>[])),
          unlockRulesStreamProvider
              .overrideWith((_) => Stream.value(const <UnlockRule>[])),
        ],
        child: MaterialApp(
          theme: TokaTheme.light(),
          home: const Scaffold(body: FamilyBoardScreen(myUid: 'admin1')),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Group Settings'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Delete Group'));
    await tester.tap(find.text('Delete Group'));
    await tester.pumpAndSettle();

    // Continue button should be disabled initially
    FilledButton continueBtn() =>
        tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Continue'));
    expect(continueBtn().onPressed, isNull);

    // Wrong name keeps Continue disabled
    await tester.enterText(find.byType(TextField).last, 'rivera home');
    await tester.pump();
    expect(continueBtn().onPressed, isNull);

    // Exact match enables Continue
    await tester.enterText(find.byType(TextField).last, 'Rivera Home');
    await tester.pump();
    expect(continueBtn().onPressed, isNotNull);

    // Clicking Continue advances to Final Confirmation step
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.text('Final Confirmation'), findsOneWidget);
    expect(find.text('Permanently Delete'), findsOneWidget);
  });

  testWidgets('TaskEditorModal and EventEditorModal keep Advanced collapsed by default',
      (tester) async {
    final hh = Household(
      id: 'hh1',
      name: 'Home',
      inviteCode: 'FAM84X',
      createdBy: 'admin1',
    );
    const members = [
      Member(uid: 'admin1', username: 'Mom', role: MemberRole.admin),
    ];

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: TokaTheme.light(),
          home: Scaffold(
            body: TaskEditorModal(
              household: hh,
              members: members,
              adminUid: 'admin1',
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Advanced'), findsOneWidget);
    expect(find.text('Completion Condition'), findsNothing);

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: TokaTheme.light(),
          home: Scaffold(
            body: EventEditorModal(
              household: hh,
              members: members,
              myUid: 'admin1',
              isAdmin: true,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.dragUntilVisible(
      find.text('Advanced'),
      find.byType(ListView),
      const Offset(0, -200),
    );
    expect(find.text('Advanced'), findsOneWidget);
    expect(find.text('Location / Address'), findsNothing);
  });

  testWidgets(
      'Multi-round chore counts individual rounds toward today progress and disables Extra until all rounds finish',
      (tester) async {
    final now = DateTime(2026, 12, 11, 14, 0);
    const hh = Household(
      id: 'hh1',
      name: 'Home',
      inviteCode: 'FAM84X',
      createdBy: 'admin1',
    );
    const members = [
      Member(uid: 'admin1', username: 'Mom', role: MemberRole.admin),
      Member(uid: 'kid1', username: 'Alex', role: MemberRole.member),
    ];

    final partialTask = ChoreTask(
      id: 't_dishes',
      title: 'Wash Dishes',
      assignedTo: ChoreTask.assignAll,
      allMode: AllAssignmentMode.anyOne,
      createdBy: 'admin1',
      dueDateStr: '2026-12-11',
      deadlineAt: DateTime(2026, 12, 11, 23, 59),
      dailyTargetCount: 3,
      roundLabels: const ['Breakfast', 'Lunch', 'Dinner'],
      roundCompletions: [
        RoundCompletion(roundIndex: 0, uid: 'kid1', completedAt: now),
        RoundCompletion(roundIndex: 1, uid: 'admin1', completedAt: now),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          taskServiceProvider.overrideWithValue(
            TaskService(db: FakeFirebaseFirestore()),
          ),
          activeHouseholdIdProvider
              .overrideWith(() => _FixedHouseholdNotifier('hh1')),
          householdStreamProvider.overrideWith((_) => Stream.value(hh)),
          myMemberStreamProvider.overrideWith((_) => Stream.value(members[1])),
          membersStreamProvider.overrideWith((_) => Stream.value(members)),
          tasksStreamProvider.overrideWith((_) => Stream.value([partialTask])),
          calendarEventsStreamProvider
              .overrideWith((_) => Stream.value(const <CalendarEvent>[])),
          activityLogsStreamProvider
              .overrideWith((_) => Stream.value(const <ActivityLog>[])),
          unlockRulesStreamProvider
              .overrideWith((_) => Stream.value(const <UnlockRule>[])),
          updateAvailableProvider.overrideWith((_) async => null),
          minuteTickProvider.overrideWith((_) => Stream.value(now)),
        ],
        child: MaterialApp(
          theme: TokaTheme.light(),
          home: const HomeShell(key: ValueKey('rounds_test'), myUid: 'kid1'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 2 of 3 individual rounds counted toward today's total!
    expect(find.text('2 of 3 chores done today'), findsOneWidget);

    // Extra ActionChip MUST be disabled while only 2/3 rounds are done
    final extraChip = tester.widget<ActionChip>(
      find.widgetWithText(ActionChip, 'Extra'),
    );
    expect(extraChip.onPressed, isNull);

    // Completed rounds use SketchStrikethroughText (desaturated text + crisp red strike)
    final struckRounds = tester
        .widgetList<SketchStrikethroughText>(
          find.byType(SketchStrikethroughText),
        )
        .where((w) => w.struck)
        .toList();
    expect(struckRounds.length, 2);
    for (final w in struckRounds) {
      expect(w.desaturatedTextColor, TokaColors.inkDesaturated);
      expect(w.strikeColor, TokaColors.crayonRed);
      expect(w.strikeColor, isNot(equals(w.desaturatedTextColor)));
    }
  });

  testWidgets(
      'Dashboard header shows only progress bar and chores counter, renders sticky-note chores, and strikes through completed chore text independently',
      (tester) async {
    final now = DateTime(2026, 12, 11, 14, 0);
    const hh = Household(
      id: 'hh1',
      name: 'Home',
      inviteCode: 'FAM84X',
      createdBy: 'admin1',
      enablePoints: true,
    );
    const members = [
      Member(
        uid: 'admin1',
        username: 'Mom',
        role: MemberRole.admin,
        points: 120,
      ),
      Member(
        uid: 'kid1',
        username: 'Alex',
        role: MemberRole.member,
        points: 45,
      ),
    ];

    final pendingTask = ChoreTask(
      id: 't_pending',
      title: 'Take Out Trash',
      assignedTo: 'kid1',
      createdBy: 'admin1',
      dueDateStr: '2026-12-11',
      deadlineAt: DateTime(2026, 12, 11, 23, 59),
    );
    final completedTask = ChoreTask(
      id: 't_done',
      title: 'Make Bed',
      assignedTo: 'kid1',
      createdBy: 'admin1',
      dueDateStr: '2026-12-11',
      deadlineAt: DateTime(2026, 12, 11, 23, 59),
      status: TaskStatus.completed,
      completedByUids: const ['kid1'],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          taskServiceProvider.overrideWithValue(
            TaskService(db: FakeFirebaseFirestore()),
          ),
          activeHouseholdIdProvider
              .overrideWith(() => _FixedHouseholdNotifier('hh1')),
          householdStreamProvider.overrideWith((_) => Stream.value(hh)),
          myMemberStreamProvider.overrideWith((_) => Stream.value(members[1])),
          membersStreamProvider.overrideWith((_) => Stream.value(members)),
          tasksStreamProvider
              .overrideWith((_) => Stream.value([pendingTask, completedTask])),
          calendarEventsStreamProvider
              .overrideWith((_) => Stream.value(const <CalendarEvent>[])),
          activityLogsStreamProvider
              .overrideWith((_) => Stream.value(const <ActivityLog>[])),
          unlockRulesStreamProvider
              .overrideWith((_) => Stream.value(const <UnlockRule>[])),
          updateAvailableProvider.overrideWith((_) async => null),
          minuteTickProvider.overrideWith((_) => Stream.value(now)),
        ],
        child: MaterialApp(
          theme: TokaTheme.light(),
          home: const HomeShell(key: ValueKey('sketch_ui_test'), myUid: 'kid1'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 1. Simplified Dashboard Header: ONLY progress bar + chores counter + plain n% text
    expect(find.text('1 of 2 chores done today'), findsOneWidget);
    expect(find.text('50%'), findsOneWidget);
    expect(
      find.ancestor(of: find.text('50%'), matching: find.byType(Container)),
      // Only the outer strip container, not a badge wrapper around 50%
      findsOneWidget,
    );
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    expect(find.textContaining('Hi, Alex'), findsNothing);
    expect(find.textContaining('45 pts'), findsNothing);

    // 2. Pending chore is rendered as a StickyNoteCard with non-struck title + ink stamp
    final pendingNote = tester.widget<StickyNoteCard>(
      find.ancestor(
        of: find.text('Take Out Trash'),
        matching: find.byType(StickyNoteCard),
      ),
    );
    expect(TokaColors.stickyPalette, contains(pendingNote.color));
    expect(find.byType(ChorePriorityStamp), findsOneWidget);
    expect(find.text('NORMAL'), findsOneWidget);

    // Verify all three priority levels have distinct stamp ink colors
    expect(
      {
        ChorePriorityStamp.inkColorFor(TaskPriority.high),
        ChorePriorityStamp.inkColorFor(TaskPriority.normal),
        ChorePriorityStamp.inkColorFor(TaskPriority.low),
      }.length,
      3,
    );

    final pendingTitle = tester.widget<SketchStrikethroughText>(
      find.widgetWithText(SketchStrikethroughText, 'Take Out Trash'),
    );
    expect(pendingTitle.struck, isFalse);

    // 3. Expand Done Today and verify completed chore keeps sticky-note color
    //    and uses independent strikethrough + desaturated text
    await tester.tap(find.text('Done Today (1)'));
    await tester.pumpAndSettle();

    final doneNote = tester.widget<StickyNoteCard>(
      find.ancestor(
        of: find.text('Make Bed'),
        matching: find.byType(StickyNoteCard),
      ),
    );
    expect(TokaColors.stickyPalette, contains(doneNote.color));

    final doneTitle = tester.widget<SketchStrikethroughText>(
      find.widgetWithText(SketchStrikethroughText, 'Make Bed'),
    );
    expect(doneTitle.struck, isTrue);
    expect(doneTitle.desaturatedTextColor, TokaColors.inkDesaturated);
    expect(doneTitle.strikeColor, TokaColors.crayonRed);
  });

  test('UpdateCheckService.checkAvailableUpdate reads appConfig/latest once',
      () async {
    final db = FakeFirebaseFirestore();
    final svc = UpdateCheckService(db: db);

    // No document -> null
    expect(await svc.checkAvailableUpdate(), isNull);

    // Same version -> null
    await db.collection('appConfig').doc('latest').set({
      'versionCode': UpdateCheckService.currentVersionCode,
      'versionName': '1.0.0',
      'apkUrl': 'https://example.com/toka.apk',
    });
    expect(await svc.checkAvailableUpdate(), isNull);

    // Newer version -> returns AppUpdateInfo
    await db.collection('appConfig').doc('latest').set({
      'versionCode': UpdateCheckService.currentVersionCode + 1,
      'versionName': '1.1.0',
      'apkUrl': 'https://example.com/toka-1.1.0.apk',
    });
    final info = await svc.checkAvailableUpdate();
    expect(info, isNotNull);
    expect(info!.versionName, '1.1.0');
  });

  testWidgets(
      'HomeShell lazily mounts Calendar and Family tabs only when first visited',
      (tester) async {
    const hh = Household(
      id: 'hh_lazy',
      name: 'Lazy Home',
      inviteCode: 'LAZY12',
      createdBy: 'u1',
    );
    const members = [
      Member(uid: 'u1', username: 'Mom', role: MemberRole.admin),
    ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          taskServiceProvider.overrideWithValue(
            TaskService(db: FakeFirebaseFirestore()),
          ),
          activeHouseholdIdProvider
              .overrideWith(() => _FixedHouseholdNotifier('hh_lazy')),
          householdStreamProvider.overrideWith((_) => Stream.value(hh)),
          myMemberStreamProvider.overrideWith((_) => Stream.value(members[0])),
          membersStreamProvider.overrideWith((_) => Stream.value(members)),
          tasksStreamProvider
              .overrideWith((_) => Stream.value(const <ChoreTask>[])),
          calendarEventsStreamProvider
              .overrideWith((_) => Stream.value(const <CalendarEvent>[])),
          activityLogsStreamProvider
              .overrideWith((_) => Stream.value(const <ActivityLog>[])),
          unlockRulesStreamProvider
              .overrideWith((_) => Stream.value(const <UnlockRule>[])),
          updateAvailableProvider.overrideWith((_) async => null),
          minuteTickProvider
              .overrideWith((_) => Stream.value(DateTime(2026, 12, 11, 10, 0))),
        ],
        child: MaterialApp(
          theme: TokaTheme.light(),
          home: const HomeShell(key: ValueKey('lazy_tabs'), myUid: 'u1'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Initially only Tab 0 (Chores) is mounted; Calendar & Family are not yet built.
    expect(find.byType(CalendarScreen, skipOffstage: false), findsNothing);
    expect(find.byType(FamilyBoardScreen, skipOffstage: false), findsNothing);

    // Visiting Calendar mounts CalendarScreen but still defers FamilyBoardScreen.
    await tester.tap(find.text('Calendar'));
    await tester.pumpAndSettle();
    expect(find.byType(CalendarScreen, skipOffstage: false), findsOneWidget);
    expect(find.byType(FamilyBoardScreen, skipOffstage: false), findsNothing);

    // Visiting Family mounts FamilyBoardScreen.
    await tester.tap(find.text('Family'));
    await tester.pumpAndSettle();
    expect(find.byType(FamilyBoardScreen, skipOffstage: false), findsOneWidget);
  });
}
