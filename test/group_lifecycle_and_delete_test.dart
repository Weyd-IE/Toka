import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toka/models/calendar_event.dart';
import 'package:toka/models/chore_task.dart';
import 'package:toka/models/unlock_rule.dart';
import 'package:toka/services/calendar_service.dart';
import 'package:toka/services/household_service.dart';
import 'package:toka/services/task_service.dart';

void main() {
  group('Group creation, leave, join, and idempotency', () {
    test('leave existing group then create a new group produces clean records',
        () async {
      final db = FakeFirebaseFirestore();
      final hhService = HouseholdService(db: db);
      final taskService = TaskService(db: db);

      // 1. User creates Group A
      final hhA = await hhService.createHousehold(
        uid: 'u1',
        householdName: 'Old Home',
        username: 'Mom',
      );
      // Add a chore assigned to u1 to verify unassignment on leave
      await taskService.saveTask(
        hhA,
        ChoreTask(
          id: '',
          title: 'Dishes',
          assignedTo: 'u1',
          createdBy: 'u1',
          dueDateStr: '2026-12-11',
          deadlineAt: DateTime(2026, 12, 11, 23, 59),
        ),
      );

      final hhASnap = await hhService.watchHousehold(hhA).first;
      final membersA = await hhService.watchMembers(hhA).first;
      expect(hhASnap, isNotNull);
      expect(membersA.map((m) => m.uid), ['u1']);

      // 2. User leaves Group A
      await hhService.leaveHousehold(
        household: hhASnap!,
        myUid: 'u1',
        currentMembers: membersA,
      );

      final remainingMembersA = await hhService.watchMembers(hhA).first;
      expect(remainingMembersA, isEmpty);
      final tasksA = await taskService.fetchTasksOnce(hhA);
      expect(tasksA.single.assignedTo, ChoreTask.assignUnassigned);

      // 3. User creates Group B
      final hhB = await hhService.createHousehold(
        uid: 'u1',
        householdName: 'New Home',
        username: 'Mom',
      );
      expect(hhB, isNot(hhA));

      final hhBSnap = await hhService.watchHousehold(hhB).first;
      final myMemberB = await hhService.watchMember(hhB, 'u1').first;
      final membersB = await hhService.watchMembers(hhB).first;

      expect(hhBSnap?.name, 'New Home');
      expect(hhBSnap?.memberCount, 1);
      expect(myMemberB?.isAdmin, isTrue);
      expect(membersB.length, 1);
      expect(membersB.single.uid, 'u1');
    });

    test('leave group then join another existing group succeeds cleanly',
        () async {
      final db = FakeFirebaseFirestore();
      final hhService = HouseholdService(db: db);

      final hh1 = await hhService.createHousehold(
        uid: 'u1',
        householdName: 'First Group',
        username: 'Alex',
      );
      final hh2 = await hhService.createHousehold(
        uid: 'u2',
        householdName: 'Second Group',
        username: 'Sam',
      );
      final hh2Doc = await hhService.watchHousehold(hh2).first;

      final hh1Doc = await hhService.watchHousehold(hh1).first;
      final hh1Members = await hhService.watchMembers(hh1).first;
      await hhService.leaveHousehold(
        household: hh1Doc!,
        myUid: 'u1',
        currentMembers: hh1Members,
      );

      final joinedId = await hhService.joinHousehold(
        uid: 'u1',
        rawCode: hh2Doc!.inviteCode,
        username: 'Alex',
      );
      expect(joinedId, hh2);

      final updatedHh2 = await hhService.watchHousehold(hh2).first;
      final updatedMembers2 = await hhService.watchMembers(hh2).first;
      expect(updatedHh2?.memberCount, 2);
      expect(updatedMembers2.map((m) => m.uid), containsAll(['u1', 'u2']));
    });

    test('idempotent createHousehold retry does not create duplicate groups',
        () async {
      final db = FakeFirebaseFirestore();
      final hhService = HouseholdService(db: db);
      final fixedId = hhService.allocateHouseholdId();
      const fixedCode = 'ABC234';

      final id1 = await hhService.createHousehold(
        uid: 'u1',
        householdName: 'Rivera Home',
        username: 'Mom',
        idempotentHouseholdId: fixedId,
        idempotentInviteCode: fixedCode,
      );
      final id2 = await hhService.createHousehold(
        uid: 'u1',
        householdName: 'Rivera Home',
        username: 'Mom',
        idempotentHouseholdId: fixedId,
        idempotentInviteCode: fixedCode,
      );

      expect(id1, fixedId);
      expect(id2, fixedId);
      final allHouseholds = await db.collection('households').get();
      expect(allHouseholds.docs.length, 1);
    });
  });

  group('Admin Delete Group', () {
    Future<({FakeFirebaseFirestore db, HouseholdService hhService, String hhId, String code})>
        seedHousehold() async {
      final db = FakeFirebaseFirestore();
      final hhService = HouseholdService(db: db);
      final taskService = TaskService(db: db);
      final calService = CalendarService(db: db);

      final hhId = await hhService.createHousehold(
        uid: 'admin1',
        householdName: 'Rivera Family',
        username: 'Mom',
      );
      final hh = (await hhService.watchHousehold(hhId).first)!;
      await hhService.joinHousehold(
        uid: 'kid1',
        rawCode: hh.inviteCode,
        username: 'Alex',
      );
      await taskService.saveTask(
        hhId,
        ChoreTask(
          id: '',
          title: 'Trash',
          assignedTo: 'kid1',
          createdBy: 'admin1',
          dueDateStr: '2026-12-11',
          deadlineAt: DateTime(2026, 12, 11, 20, 0),
        ),
      );
      await calService.saveEvent(
        hhId,
        CalendarEvent(
          id: '',
          title: 'Zoo Trip',
          startAt: DateTime(2026, 12, 15, 10, 0),
          endAt: DateTime(2026, 12, 15, 14, 0),
          createdBy: 'admin1',
        ),
      );
      await hhService.saveUnlockRule(
        hhId,
        const UnlockRule(
          id: '',
          title: 'Gaming',
          lockedMessage: 'Finish chores',
          unlockedMessage: 'Unlocked!',
          targetUid: 'ALL',
          requiredTaskIds: ['t1'],
        ),
      );
      await db
          .collection('households')
          .doc(hhId)
          .collection('activityLogs')
          .add({'taskTitle': 'Trash', 'reason': 'COMPLETED'});

      return (db: db, hhService: hhService, hhId: hhId, code: hh.inviteCode);
    }

    test('incorrect group name rejects deletion and preserves all data',
        () async {
      final s = await seedHousehold();

      await expectLater(
        s.hhService.deleteHousehold(
          householdId: s.hhId,
          adminUid: 'admin1',
          confirmedGroupName: 'rivera family', // wrong casing
        ),
        throwsStateError,
      );

      final hhSnap = await s.db.collection('households').doc(s.hhId).get();
      expect(hhSnap.exists, isTrue);
      expect(hhSnap.data()?['deleting'], isFalse);
    });

    test('ordinary member cannot delete group', () async {
      final s = await seedHousehold();

      await expectLater(
        s.hhService.deleteHousehold(
          householdId: s.hhId,
          adminUid: 'kid1',
          confirmedGroupName: 'Rivera Family',
        ),
        throwsStateError,
      );

      final hhSnap = await s.db.collection('households').doc(s.hhId).get();
      expect(hhSnap.exists, isTrue);
    });

    test('admin with exact group name deletes group and all subcollections',
        () async {
      final s = await seedHousehold();

      await s.hhService.deleteHousehold(
        householdId: s.hhId,
        adminUid: 'admin1',
        confirmedGroupName: 'Rivera Family',
      );

      expect(
        (await s.db.collection('households').doc(s.hhId).get()).exists,
        isFalse,
      );
      expect(
        (await s.db.collection('inviteCodes').doc(s.code).get()).exists,
        isFalse,
      );
      for (final sub in const [
        'members',
        'tasks',
        'calendarEvents',
        'unlockRules',
        'activityLogs',
      ]) {
        final snap = await s.db
            .collection('households')
            .doc(s.hhId)
            .collection(sub)
            .get();
        expect(snap.docs, isEmpty, reason: 'Subcollection $sub should be empty');
      }

      // Repeated deletion request fails cleanly instead of corrupting state.
      await expectLater(
        s.hhService.deleteHousehold(
          householdId: s.hhId,
          adminUid: 'admin1',
          confirmedGroupName: 'Rivera Family',
        ),
        throwsStateError,
      );
    });

    test('same admin can resume an interrupted deletion; another admin is blocked',
        () async {
      final s = await seedHousehold();

      // Simulate an interrupted deletion started by admin1
      await s.db.collection('households').doc(s.hhId).update({
        'deleting': true,
        'deletingBy': 'admin1',
      });

      // Another admin would be blocked
      await s.db
          .collection('households')
          .doc(s.hhId)
          .collection('members')
          .doc('admin2')
          .set({'username': 'Dad', 'role': 'ADMIN', 'points': 0});
      await expectLater(
        s.hhService.deleteHousehold(
          householdId: s.hhId,
          adminUid: 'admin2',
          confirmedGroupName: 'Rivera Family',
        ),
        throwsStateError,
      );

      // Same admin1 resumes and completes deletion
      await s.hhService.deleteHousehold(
        householdId: s.hhId,
        adminUid: 'admin1',
        confirmedGroupName: 'Rivera Family',
      );
      expect(
        (await s.db.collection('households').doc(s.hhId).get()).exists,
        isFalse,
      );
    });

    test('0-member group schedules 3-day autoDeleteAt and rejoining cancels it',
        () async {
      final db = FakeFirebaseFirestore();
      final hhService = HouseholdService(db: db);

      final hhId = await hhService.createHousehold(
        uid: 'u1',
        householdName: 'Empty Test',
        username: 'Mom',
      );
      final hh = (await hhService.watchHousehold(hhId).first)!;
      final members = await hhService.watchMembers(hhId).first;
      expect(hh.autoDeleteAt, isNull);

      // Last member leaves -> memberCount == 0 and autoDeleteAt ~3 days ahead
      await hhService.leaveHousehold(
        household: hh,
        myUid: 'u1',
        currentMembers: members,
      );
      final emptyHh = (await hhService.watchHousehold(hhId).first)!;
      expect(emptyHh.memberCount, 0);
      expect(emptyHh.emptySince, isNotNull);
      expect(emptyHh.autoDeleteAt, isNotNull);
      final diffHours =
          emptyHh.autoDeleteAt!.difference(emptyHh.emptySince!).inHours;
      expect(diffHours, 72);

      // Someone rejoins before 3 days -> timer cleared
      await hhService.joinHousehold(
        uid: 'u2',
        rawCode: hh.inviteCode,
        username: 'Dad',
      );
      final revivedHh = (await hhService.watchHousehold(hhId).first)!;
      expect(revivedHh.memberCount, 1);
      expect(revivedHh.emptySince, isNull);
      expect(revivedHh.autoDeleteAt, isNull);
    });

    test(
        'recreating a group with the exact same group name and member name after deletion gets a fresh randomized token',
        () async {
      final db = FakeFirebaseFirestore();
      final hhService = HouseholdService(db: db);

      final firstId = await hhService.createHousehold(
        uid: 'u1',
        householdName: 'Home',
        username: 'Mom',
      );
      expect(firstId.length, 24);

      await hhService.deleteHousehold(
        householdId: firstId,
        adminUid: 'u1',
        confirmedGroupName: 'Home',
      );

      // Recreate with exact same group name & member name
      final secondId = await hhService.createHousehold(
        uid: 'u1',
        householdName: 'Home',
        username: 'Mom',
      );
      expect(secondId.length, 24);
      expect(secondId, isNot(firstId));

      // Also allow a second independent household with the exact same name & member name
      final thirdId = await hhService.createHousehold(
        uid: 'u2',
        householdName: 'Home',
        username: 'Mom',
      );
      expect(thirdId, isNot(secondId));
      final hh2 = await hhService.watchHousehold(secondId).first;
      final hh3 = await hhService.watchHousehold(thirdId).first;
      expect(hh2?.name, 'Home');
      expect(hh3?.name, 'Home');
      expect(hh2?.inviteCode, isNot(hh3?.inviteCode));
    });

    test(
        'regenerating invite code repeatedly and deleting household leaves zero stale inviteCodes',
        () async {
      final db = FakeFirebaseFirestore();
      final hhService = HouseholdService(db: db);

      final hhId = await hhService.createHousehold(
        uid: 'u1',
        householdName: 'Clean Codes Home',
        username: 'Mom',
      );
      final staleSnapshot = (await hhService.watchHousehold(hhId).first)!;

      // Simulate tapping Regenerate 3 times while holding the stale snapshot
      final code1 = await hhService.regenerateInviteCode(staleSnapshot);
      final code2 = await hhService.regenerateInviteCode(staleSnapshot);
      final code3 = await hhService.regenerateInviteCode(staleSnapshot);

      expect(code1, isNot(staleSnapshot.inviteCode));
      expect(code2, isNot(code1));
      expect(code3, isNot(code2));

      final afterRegen = await db.collection('inviteCodes').get();
      expect(afterRegen.docs.map((d) => d.id).toList(), [code3]);

      // Even if an orphaned code somehow existed for this household, deleting
      // the household purges ALL inviteCodes pointing to it.
      await db.collection('inviteCodes').doc('ORPHAN').set({
        'householdId': hhId,
      });
      await hhService.deleteHousehold(
        householdId: hhId,
        adminUid: 'u1',
        confirmedGroupName: 'Clean Codes Home',
      );
      final afterDelete = await db.collection('inviteCodes').get();
      expect(afterDelete.docs, isEmpty);
    });
  });
}
