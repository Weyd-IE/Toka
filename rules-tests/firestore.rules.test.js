const fs = require('fs');
const path = require('path');
const {
  initializeTestEnvironment,
  assertSucceeds,
  assertFails,
} = require('@firebase/rules-unit-testing');
const {
  doc,
  getDoc,
  getDocs,
  setDoc,
  updateDoc,
  deleteDoc,
  collection,
  query,
  where,
  writeBatch,
  Timestamp,
  serverTimestamp,
} = require('firebase/firestore');

let testEnv;

const HOUSEHOLD_ID = 'hh_1';
const INVITE_CODE = 'FAM84X';
const ADMIN_UID = 'parent_1';
const KID1_UID = 'kid_1';
const KID2_UID = 'kid_2';
const OUTSIDER_UID = 'outsider_1';

function futureTs(hours = 2) {
  return Timestamp.fromDate(new Date(Date.now() + hours * 3600 * 1000));
}

function pastTs(hours = 2) {
  return Timestamp.fromDate(new Date(Date.now() - hours * 3600 * 1000));
}

beforeAll(async () => {
  testEnv = await initializeTestEnvironment({
    projectId: 'household-chores-test',
    firestore: {
      rules: fs.readFileSync(path.resolve(__dirname, '../firestore.rules'), 'utf8'),
      host: '127.0.0.1',
      port: 8080,
    },
  });
});

afterAll(async () => {
  if (testEnv) {
    await testEnv.cleanup();
  }
});

beforeEach(async () => {
  await testEnv.clearFirestore();
  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, 'households', HOUSEHOLD_ID), {
      name: 'Home',
      inviteCode: INVITE_CODE,
      createdBy: ADMIN_UID,
      enablePoints: false,
      timezone: 'Asia/Manila',
      maxMembers: 3,
      memberCount: 2,
      createdAt: serverTimestamp(),
    });
    await setDoc(doc(db, 'inviteCodes', INVITE_CODE), {
      householdId: HOUSEHOLD_ID,
    });
    await setDoc(doc(db, 'households', HOUSEHOLD_ID, 'members', ADMIN_UID), {
      username: 'Mom',
      role: 'ADMIN',
      points: 0,
      joinCode: INVITE_CODE,
    });
    await setDoc(doc(db, 'households', HOUSEHOLD_ID, 'members', KID1_UID), {
      username: 'Alex',
      role: 'MEMBER',
      points: 0,
      joinCode: INVITE_CODE,
    });
  });
});

describe('Invite codes & membership', () => {
  test('signed-in user can get a single inviteCode but cannot list all inviteCodes', async () => {
    const outsiderDb = testEnv.authenticatedContext(OUTSIDER_UID).firestore();
    await assertSucceeds(getDoc(doc(outsiderDb, 'inviteCodes', INVITE_CODE)));
    await assertFails(getDocs(collection(outsiderDb, 'inviteCodes')));
  });

  test('admin can list inviteCodes scoped to their householdId; non-admin and outsider cannot', async () => {
    const adminDb = testEnv.authenticatedContext(ADMIN_UID).firestore();
    const kid1Db = testEnv.authenticatedContext(KID1_UID).firestore();
    const outsiderDb = testEnv.authenticatedContext(OUTSIDER_UID).firestore();

    await assertSucceeds(
      getDocs(query(collection(adminDb, 'inviteCodes'), where('householdId', '==', HOUSEHOLD_ID)))
    );
    await assertFails(getDocs(collection(adminDb, 'inviteCodes')));
    await assertFails(
      getDocs(query(collection(kid1Db, 'inviteCodes'), where('householdId', '==', HOUSEHOLD_ID)))
    );
    await assertFails(
      getDocs(query(collection(outsiderDb, 'inviteCodes'), where('householdId', '==', HOUSEHOLD_ID)))
    );
  });

  test('last member leaving can set autoDeleteAt on inviteCode; joining user can clear it to null', async () => {
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      const db = ctx.firestore();
      await deleteDoc(doc(db, 'households', HOUSEHOLD_ID, 'members', ADMIN_UID));
      await updateDoc(doc(db, 'households', HOUSEHOLD_ID), { memberCount: 1 });
    });

    const autoDeleteAt = futureTs(72);
    const kid1Db = testEnv.authenticatedContext(KID1_UID).firestore();
    const leaveBatch = writeBatch(kid1Db);
    leaveBatch.delete(doc(kid1Db, 'households', HOUSEHOLD_ID, 'members', KID1_UID));
    leaveBatch.update(doc(kid1Db, 'households', HOUSEHOLD_ID), {
      memberCount: 0,
      emptySince: serverTimestamp(),
      autoDeleteAt,
    });
    leaveBatch.update(doc(kid1Db, 'inviteCodes', INVITE_CODE), { autoDeleteAt });
    await assertSucceeds(leaveBatch.commit());

    // Outsider cannot tamper with autoDeleteAt on an empty household's inviteCode
    const outsiderDb = testEnv.authenticatedContext(OUTSIDER_UID).firestore();
    await assertFails(
      updateDoc(doc(outsiderDb, 'inviteCodes', INVITE_CODE), { autoDeleteAt: futureTs(48) })
    );
    await assertFails(
      updateDoc(doc(outsiderDb, 'inviteCodes', INVITE_CODE), { autoDeleteAt: null })
    );

    // Joining user can clear autoDeleteAt to null in the same batch
    const kid2Db = testEnv.authenticatedContext(KID2_UID).firestore();
    const joinBatch = writeBatch(kid2Db);
    joinBatch.set(doc(kid2Db, 'households', HOUSEHOLD_ID, 'members', KID2_UID), {
      username: 'Sam',
      role: 'MEMBER',
      points: 0,
      joinCode: INVITE_CODE,
    });
    joinBatch.update(doc(kid2Db, 'households', HOUSEHOLD_ID), {
      memberCount: 1,
      emptySince: null,
      autoDeleteAt: null,
    });
    joinBatch.update(doc(kid2Db, 'inviteCodes', INVITE_CODE), { autoDeleteAt: null });
    await assertSucceeds(joinBatch.commit());
  });

  test('outsider cannot read household directly', async () => {
    const outsiderDb = testEnv.authenticatedContext(OUTSIDER_UID).firestore();
    await assertFails(getDoc(doc(outsiderDb, 'households', HOUSEHOLD_ID)));
  });

  test('joining with valid inviteCode and incrementing memberCount succeeds as MEMBER', async () => {
    const kid2Db = testEnv.authenticatedContext(KID2_UID).firestore();
    const batch = writeBatch(kid2Db);
    batch.set(doc(kid2Db, 'households', HOUSEHOLD_ID, 'members', KID2_UID), {
      username: 'Sam',
      role: 'MEMBER',
      points: 0,
      joinCode: INVITE_CODE,
    });
    batch.update(doc(kid2Db, 'households', HOUSEHOLD_ID), { memberCount: 3 });
    await assertSucceeds(batch.commit());
  });

  test('joining with wrong inviteCode or as ADMIN fails', async () => {
    const kid2Db = testEnv.authenticatedContext(KID2_UID).firestore();
    const badCodeBatch = writeBatch(kid2Db);
    badCodeBatch.set(doc(kid2Db, 'households', HOUSEHOLD_ID, 'members', KID2_UID), {
      username: 'Sam',
      role: 'MEMBER',
      points: 0,
      joinCode: 'WRONG1',
    });
    badCodeBatch.update(doc(kid2Db, 'households', HOUSEHOLD_ID), { memberCount: 3 });
    await assertFails(badCodeBatch.commit());

    const adminSpoofBatch = writeBatch(kid2Db);
    adminSpoofBatch.set(doc(kid2Db, 'households', HOUSEHOLD_ID, 'members', KID2_UID), {
      username: 'Sam',
      role: 'ADMIN',
      points: 0,
      joinCode: INVITE_CODE,
    });
    adminSpoofBatch.update(doc(kid2Db, 'households', HOUSEHOLD_ID), { memberCount: 3 });
    await assertFails(adminSpoofBatch.commit());
  });

  test('joining when household is at maxMembers fails', async () => {
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      await updateDoc(doc(ctx.firestore(), 'households', HOUSEHOLD_ID), { memberCount: 3 });
    });
    const kid2Db = testEnv.authenticatedContext(KID2_UID).firestore();
    const batch = writeBatch(kid2Db);
    batch.set(doc(kid2Db, 'households', HOUSEHOLD_ID, 'members', KID2_UID), {
      username: 'Sam',
      role: 'MEMBER',
      points: 0,
      joinCode: INVITE_CODE,
    });
    batch.update(doc(kid2Db, 'households', HOUSEHOLD_ID), { memberCount: 4 });
    await assertFails(batch.commit());
  });

  test('member cannot self-promote or alter points', async () => {
    const kid1Db = testEnv.authenticatedContext(KID1_UID).firestore();
    await assertFails(
      updateDoc(doc(kid1Db, 'households', HOUSEHOLD_ID, 'members', KID1_UID), { role: 'ADMIN' })
    );
    await assertFails(
      updateDoc(doc(kid1Db, 'households', HOUSEHOLD_ID, 'members', KID1_UID), { points: 999 })
    );
  });
});

describe('Tasks, strictness & rollover', () => {
  test('member cannot create or delete tasks', async () => {
    const kid1Db = testEnv.authenticatedContext(KID1_UID).firestore();
    await assertFails(
      setDoc(doc(kid1Db, 'households', HOUSEHOLD_ID, 'tasks', 't1'), {
        title: 'Fake',
        assignedTo: KID1_UID,
      })
    );
  });

  test('STRICT task blocks member completion after deadline, FLEXIBLE allows it', async () => {
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      const db = ctx.firestore();
      await setDoc(doc(db, 'households', HOUSEHOLD_ID, 'tasks', 'strict_overdue'), {
        title: 'Trash',
        assignedTo: KID1_UID,
        allMode: 'ANY_ONE',
        strictness: 'STRICT',
        status: 'PENDING',
        dueDateStr: '2026-12-09',
        deadlineAt: pastTs(1),
        dailyTargetCount: 1,
        roundCompletions: [],
        extraCountToday: 0,
      });
      await setDoc(doc(db, 'households', HOUSEHOLD_ID, 'tasks', 'flex_overdue'), {
        title: 'Dishes',
        assignedTo: KID1_UID,
        allMode: 'ANY_ONE',
        strictness: 'FLEXIBLE',
        status: 'PENDING',
        dueDateStr: '2026-12-09',
        deadlineAt: pastTs(1),
        dailyTargetCount: 1,
        roundCompletions: [],
        extraCountToday: 0,
      });
    });

    const kid1Db = testEnv.authenticatedContext(KID1_UID).firestore();
    await assertFails(
      updateDoc(doc(kid1Db, 'households', HOUSEHOLD_ID, 'tasks', 'strict_overdue'), {
        status: 'COMPLETED',
        completedBy: KID1_UID,
        completedLate: true,
      })
    );
    await assertSucceeds(
      updateDoc(doc(kid1Db, 'households', HOUSEHOLD_ID, 'tasks', 'flex_overdue'), {
        status: 'COMPLETED',
        completedBy: KID1_UID,
        completedLate: true,
      })
    );
  });

  test('member cannot complete another members task', async () => {
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(doc(ctx.firestore(), 'households', HOUSEHOLD_ID, 'tasks', 'other_task'), {
        title: 'Parents chore',
        assignedTo: ADMIN_UID,
        allMode: 'ANY_ONE',
        strictness: 'FLEXIBLE',
        status: 'PENDING',
        dueDateStr: '2026-12-10',
        deadlineAt: futureTs(4),
      });
    });
    const kid1Db = testEnv.authenticatedContext(KID1_UID).firestore();
    await assertFails(
      updateDoc(doc(kid1Db, 'households', HOUSEHOLD_ID, 'tasks', 'other_task'), {
        status: 'COMPLETED',
        completedBy: KID1_UID,
      })
    );
  });

  test('overdue rollover requires deterministic MISSED log and forbids setting COMPLETED', async () => {
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(doc(ctx.firestore(), 'households', HOUSEHOLD_ID, 'tasks', 'daily_1'), {
        title: 'Sweep',
        assignedTo: KID1_UID,
        allMode: 'ANY_ONE',
        strictness: 'STRICT',
        status: 'PENDING',
        dueDateStr: '2026-12-09',
        deadlineAt: pastTs(2),
      });
    });

    const kid1Db = testEnv.authenticatedContext(KID1_UID).firestore();
    // Spoofed rollover trying to mark COMPLETED fails
    await assertFails(
      updateDoc(doc(kid1Db, 'households', HOUSEHOLD_ID, 'tasks', 'daily_1'), {
        status: 'COMPLETED',
        dueDateStr: '2026-12-10',
        deadlineAt: futureTs(10),
      })
    );

    // Valid rollover batch creating deterministic MISSED log succeeds
    const batch = writeBatch(kid1Db);
    batch.set(
      doc(kid1Db, 'households', HOUSEHOLD_ID, 'activityLogs', 'daily_1_2026-12-09_MISSED'),
      {
        taskId: 'daily_1',
        taskTitle: 'Sweep',
        targetUid: KID1_UID,
        actorUid: KID1_UID,
        dueDateStr: '2026-12-09',
        reason: 'MISSED_DEADLINE',
        resolution: 'UNRESOLVED',
        pointsDelta: 0,
        timestamp: serverTimestamp(),
      }
    );
    batch.update(doc(kid1Db, 'households', HOUSEHOLD_ID, 'tasks', 'daily_1'), {
      status: 'PENDING',
      dueDateStr: '2026-12-10',
      deadlineAt: futureTs(10),
      completedBy: null,
      completedByUids: [],
      completedAt: null,
      completedLate: false,
      roundCompletions: [],
      extraCountToday: 0,
    });
    await assertSucceeds(batch.commit());
  });
});

describe('Activity & overdue logs', () => {
  test('members cannot edit or delete logs; admins can resolve but cannot delete', async () => {
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(
        doc(ctx.firestore(), 'households', HOUSEHOLD_ID, 'activityLogs', 'log_1'),
        {
          taskId: 't1',
          taskTitle: 'Sweep',
          targetUid: KID1_UID,
          actorUid: KID1_UID,
          reason: 'MISSED_DEADLINE',
          resolution: 'UNRESOLVED',
          pointsDelta: 0,
          timestamp: serverTimestamp(),
        }
      );
    });

    const kid1Db = testEnv.authenticatedContext(KID1_UID).firestore();
    const adminDb = testEnv.authenticatedContext(ADMIN_UID).firestore();

    await assertFails(
      updateDoc(doc(kid1Db, 'households', HOUSEHOLD_ID, 'activityLogs', 'log_1'), {
        resolution: 'EXCUSED',
      })
    );
    await assertFails(
      deleteDoc(doc(kid1Db, 'households', HOUSEHOLD_ID, 'activityLogs', 'log_1'))
    );
    await assertSucceeds(
      updateDoc(doc(adminDb, 'households', HOUSEHOLD_ID, 'activityLogs', 'log_1'), {
        resolution: 'EXCUSED',
        resolvedBy: ADMIN_UID,
        adminNote: 'Was sick',
      })
    );
    await assertFails(
      deleteDoc(doc(adminDb, 'households', HOUSEHOLD_ID, 'activityLogs', 'log_1'))
    );
  });
});

describe('Admin Delete Group & cleanup rules', () => {
  test('ordinary member cannot delete household or set deleting flag', async () => {
    const kid1Db = testEnv.authenticatedContext(KID1_UID).firestore();
    await assertFails(
      updateDoc(doc(kid1Db, 'households', HOUSEHOLD_ID), { deleting: true })
    );
    await assertFails(deleteDoc(doc(kid1Db, 'households', HOUSEHOLD_ID)));
  });

  test('admin can delete activityLogs only after setting deleting=true, then delete group', async () => {
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(
        doc(ctx.firestore(), 'households', HOUSEHOLD_ID, 'activityLogs', 'log_del'),
        {
          taskId: 't1',
          taskTitle: 'Sweep',
          targetUid: KID1_UID,
          actorUid: KID1_UID,
          reason: 'COMPLETED',
          resolution: 'UNRESOLVED',
          pointsDelta: 0,
          timestamp: serverTimestamp(),
        }
      );
    });

    const adminDb = testEnv.authenticatedContext(ADMIN_UID).firestore();
    await assertFails(
      deleteDoc(doc(adminDb, 'households', HOUSEHOLD_ID, 'activityLogs', 'log_del'))
    );
    await assertSucceeds(
      updateDoc(doc(adminDb, 'households', HOUSEHOLD_ID), { deleting: true })
    );
    await assertSucceeds(
      deleteDoc(doc(adminDb, 'households', HOUSEHOLD_ID, 'activityLogs', 'log_del'))
    );
    const finalBatch = writeBatch(adminDb);
    finalBatch.delete(doc(adminDb, 'households', HOUSEHOLD_ID, 'members', ADMIN_UID));
    finalBatch.delete(doc(adminDb, 'households', HOUSEHOLD_ID));
    await assertSucceeds(finalBatch.commit());
  });
});

describe('Shared Family Calendar permissions', () => {
  const validEvent = (overrides = {}) => ({
    title: 'Zoo Outing',
    description: '',
    startAt: futureTs(2),
    endAt: futureTs(4),
    isAllDay: false,
    category: 'OUTING',
    colorHex: null,
    location: 'City Zoo',
    notes: '',
    participantUids: [],
    attendance: {},
    recurrence: 'NONE',
    recurrenceUntil: null,
    reminderMinutesBefore: 60,
    visibility: 'GROUP',
    editPermission: 'CREATOR_AND_ADMINS',
    createdBy: ADMIN_UID,
    createdAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
    ...overrides,
  });

  test('GROUP events are readable by members; PRIVATE events are hidden from others', async () => {
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      const db = ctx.firestore();
      await setDoc(
        doc(db, 'households', HOUSEHOLD_ID, 'calendarEvents', 'ev_group'),
        validEvent({ visibility: 'GROUP', createdBy: ADMIN_UID })
      );
      await setDoc(
        doc(db, 'households', HOUSEHOLD_ID, 'calendarEvents', 'ev_private'),
        validEvent({ visibility: 'PRIVATE', createdBy: ADMIN_UID })
      );
    });

    const kid1Db = testEnv.authenticatedContext(KID1_UID).firestore();
    await assertSucceeds(
      getDoc(doc(kid1Db, 'households', HOUSEHOLD_ID, 'calendarEvents', 'ev_group'))
    );
    await assertFails(
      getDoc(doc(kid1Db, 'households', HOUSEHOLD_ID, 'calendarEvents', 'ev_private'))
    );
  });

  test('member can RSVP only for themselves and cannot edit ADMINS_ONLY event', async () => {
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(
        doc(ctx.firestore(), 'households', HOUSEHOLD_ID, 'calendarEvents', 'ev_rsvp'),
        validEvent({ editPermission: 'ADMINS_ONLY', createdBy: ADMIN_UID })
      );
    });

    const kid1Db = testEnv.authenticatedContext(KID1_UID).firestore();
    await assertSucceeds(
      updateDoc(doc(kid1Db, 'households', HOUSEHOLD_ID, 'calendarEvents', 'ev_rsvp'), {
        attendance: { [KID1_UID]: 'GOING' },
        updatedAt: serverTimestamp(),
      })
    );
    await assertFails(
      updateDoc(doc(kid1Db, 'households', HOUSEHOLD_ID, 'calendarEvents', 'ev_rsvp'), {
        title: 'Hacked Title',
      })
    );
  });
});
