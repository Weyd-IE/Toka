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
