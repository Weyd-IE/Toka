import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:household_chores/models/activity_log.dart';
import 'package:household_chores/models/chore_task.dart';
import 'package:household_chores/models/household.dart';
import 'package:household_chores/models/member.dart';
import 'package:household_chores/models/unlock_rule.dart';
import 'package:household_chores/providers/app_providers.dart';
import 'package:household_chores/screens/home_shell.dart';
import 'package:household_chores/screens/onboarding_screen.dart';
import 'package:household_chores/services/task_service.dart';

class _FixedHouseholdNotifier extends ActiveHouseholdNotifier {
  final String _value;
  _FixedHouseholdNotifier(this._value);

  @override
  String? build() => _value;

  @override
  Future<void> loadSaved() async {}
}

void main() {
  testWidgets('OnboardingScreen validates empty display name', (tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: OnboardingScreen()),
      ),
    );

    await tester.tap(find.text('Create Household'));
    await tester.pump();
    expect(find.text('Enter your display name'), findsOneWidget);
  });

  testWidgets('HomeShell hides New Chore FAB for Member and shows for Admin',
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

    buildOverrides() => [
          taskServiceProvider.overrideWithValue(
            TaskService(db: FakeFirebaseFirestore()),
          ),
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
          updateAvailableProvider.overrideWith((_) => Stream.value(null)),
        ];

    // Member view: no New Chore FAB, no points banner
    await tester.pumpWidget(
      ProviderScope(
        overrides: buildOverrides(),
        child: const MaterialApp(home: HomeShell(myUid: 'kid1')),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('New Chore'), findsNothing);
    expect(find.textContaining('pts'), findsNothing);

    // Admin view: New Chore FAB is visible
    await tester.pumpWidget(
      ProviderScope(
        overrides: buildOverrides(),
        child: const MaterialApp(home: HomeShell(myUid: 'parent1')),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('New Chore'), findsOneWidget);
  });
}
