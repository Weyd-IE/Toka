import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/chore_task.dart';
import '../models/household.dart';
import '../models/member.dart';
import '../models/unlock_rule.dart';

class HouseholdService {
  final FirebaseFirestore _db;

  HouseholdService({FirebaseFirestore? db})
      : _db = db ?? FirebaseFirestore.instance;

  static const _codeAlphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  static const _tokenAlphabet =
      'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
  static const Duration emptyGroupAutoDeleteDelay = Duration(days: 3);

  /// Generates a cryptographically random 24-character group token used as
  /// each group's core identifier, completely independent of group or member names.
  static String generateGroupToken() {
    final rng = Random.secure();
    return List.generate(
      24,
      (_) => _tokenAlphabet[rng.nextInt(_tokenAlphabet.length)],
    ).join();
  }

  static String normalizeCode(String raw) =>
      raw.trim().toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');

  static String generateInviteCode() {
    final rng = Random.secure();
    return List.generate(
      6,
      (_) => _codeAlphabet[rng.nextInt(_codeAlphabet.length)],
    ).join();
  }

  static String formatCodeForDisplay(String code) {
    final clean = normalizeCode(code);
    if (clean.length == 6) {
      return '${clean.substring(0, 3)}-${clean.substring(3)}';
    }
    return clean;
  }

  String allocateHouseholdId() => generateGroupToken();

  Future<String> _allocateUniqueInviteCode({String? preferredCode}) async {
    if (preferredCode != null && normalizeCode(preferredCode).length == 6) {
      final candidate = normalizeCode(preferredCode);
      final snap = await _db.collection('inviteCodes').doc(candidate).get();
      if (!snap.exists) return candidate;
    }
    for (var attempt = 0; attempt < 8; attempt++) {
      final candidate = generateInviteCode();
      final snap = await _db.collection('inviteCodes').doc(candidate).get();
      if (!snap.exists) return candidate;
    }
    return generateInviteCode();
  }

  DocumentReference<Map<String, dynamic>> _householdRef(String id) =>
      _db.collection('households').doc(id);

  Stream<Household?> watchHousehold(String householdId) {
    return _householdRef(householdId).snapshots().map((snap) {
      if (!snap.exists || snap.data() == null) return null;
      return Household.fromMap(snap.id, snap.data()!);
    });
  }

  Stream<Member?> watchMember(String householdId, String uid) {
    return _householdRef(householdId)
        .collection('members')
        .doc(uid)
        .snapshots()
        .map((snap) {
      if (!snap.exists || snap.data() == null) return null;
      return Member.fromMap(snap.id, snap.data()!);
    });
  }

  /// Queries members without server-side `orderBy('joinedAt')` so newly created
  /// member documents with pending `serverTimestamp()` are never temporarily
  /// omitted from local or server snapshots.
  Stream<List<Member>> watchMembers(String householdId) {
    return _householdRef(householdId).collection('members').snapshots().map((q) {
      final list = q.docs.map((d) => Member.fromMap(d.id, d.data())).toList();
      list.sort((a, b) {
        final ta = a.joinedAt;
        final tb = b.joinedAt;
        if (ta != null && tb != null) return ta.compareTo(tb);
        if (ta != null) return -1;
        if (tb != null) return 1;
        return a.username.toLowerCase().compareTo(b.username.toLowerCase());
      });
      return list;
    });
  }

  Stream<List<UnlockRule>> watchUnlockRules(String householdId) {
    return _householdRef(householdId)
        .collection('unlockRules')
        .snapshots()
        .map((q) =>
            q.docs.map((d) => UnlockRule.fromMap(d.id, d.data())).toList());
  }

  Future<String> createHousehold({
    required String uid,
    required String householdName,
    required String username,
    String timezone = 'UTC',
    int maxMembers = 10,
    bool enablePoints = false,
    bool allowMembersCreateEvents = true,
    String? idempotentHouseholdId,
    String? idempotentInviteCode,
  }) async {
    final trimmedName = householdName.trim();
    final trimmedUser = username.trim();
    if (trimmedName.isEmpty) {
      throw StateError('Household name cannot be empty.');
    }
    if (trimmedUser.isEmpty) {
      throw StateError('Display name cannot be empty.');
    }

    final hhRef = idempotentHouseholdId != null &&
            idempotentHouseholdId.isNotEmpty
        ? _db.collection('households').doc(idempotentHouseholdId)
        : _db.collection('households').doc(generateGroupToken());

    // Idempotency check: if a retry arrives after the batch already committed
    // on the server, reuse the existing household instead of creating a duplicate.
    if (idempotentHouseholdId != null && idempotentHouseholdId.isNotEmpty) {
      try {
        final existingMember =
            await hhRef.collection('members').doc(uid).get();
        if (existingMember.exists) {
          return hhRef.id;
        }
      } catch (_) {
        // Not created yet (or permission-denied before doc exists) — proceed.
      }
    }

    final code = await _allocateUniqueInviteCode(
      preferredCode: idempotentInviteCode,
    );

    final batch = _db.batch();
    final now = DateTime.now();

    final hh = Household(
      id: hhRef.id,
      name: trimmedName,
      inviteCode: code,
      createdBy: uid,
      enablePoints: enablePoints,
      allowMembersCreateEvents: allowMembersCreateEvents,
      deleting: false,
      timezone: timezone,
      maxMembers: maxMembers.clamp(2, 20),
      memberCount: 1,
      createdAt: now,
    );

    final member = Member(
      uid: uid,
      username: trimmedUser,
      role: MemberRole.admin,
      points: 0,
      joinCode: code,
      joinedAt: now,
    );

    batch.set(hhRef, hh.toMap());
    batch.set(hhRef.collection('members').doc(uid), member.toMap());
    batch.set(_db.collection('inviteCodes').doc(code), {
      'householdId': hhRef.id,
    });

    await batch.commit();
    return hhRef.id;
  }

  Future<String> joinHousehold({
    required String uid,
    required String rawCode,
    required String username,
  }) async {
    final code = normalizeCode(rawCode);
    if (code.length != 6) {
      throw StateError('Invite code must be 6 characters.');
    }
    final trimmedUser = username.trim();
    if (trimmedUser.isEmpty) {
      throw StateError('Display name cannot be empty.');
    }

    final codeSnap = await _db.collection('inviteCodes').doc(code).get();
    if (!codeSnap.exists || codeSnap.data() == null) {
      throw StateError('No household found for code $code.');
    }

    final householdId = codeSnap.data()!['householdId'] as String;
    final hhRef = _householdRef(householdId);
    final memberRef = hhRef.collection('members').doc(uid);

    // Idempotent check if the user is already a member of this household.
    try {
      final existingMember = await memberRef.get();
      if (existingMember.exists) {
        return householdId;
      }
    } catch (_) {
      // Non-members cannot read members/{uid} before joining — proceed.
    }

    // Use an atomic WriteBatch with FieldValue.increment(1) so joining works
    // without requiring non-member read access to `households/{householdId}`,
    // while Firestore Security Rules enforce `inviteCode`, `maxMembers`, and
    // `deleting == false` atomically on the server.
    final batch = _db.batch();
    batch.set(
      memberRef,
      Member(
        uid: uid,
        username: trimmedUser,
        role: MemberRole.member,
        points: 0,
        joinCode: code,
        joinedAt: DateTime.now(),
      ).toMap(),
    );
    batch.update(hhRef, {
      'memberCount': FieldValue.increment(1),
      'emptySince': null,
      'autoDeleteAt': null,
    });
    batch.update(_db.collection('inviteCodes').doc(code), {
      'autoDeleteAt': null,
    });
    await batch.commit();

    return householdId;
  }

  /// Atomically replaces the household's invite code and deletes ALL previous
  /// invite code documents pointing to this household (never relying on a
  /// potentially stale UI snapshot of `household.inviteCode`).
  Future<String> regenerateInviteCode(Household household) async {
    final hhRef = _householdRef(household.id);
    final hhSnap = await hhRef.get();
    final freshCode = hhSnap.exists && hhSnap.data() != null
        ? normalizeCode((hhSnap.data()!['inviteCode'] as String?) ?? '')
        : normalizeCode(household.inviteCode);

    final oldCodeRefs = <String, DocumentReference<Map<String, dynamic>>>{};
    if (freshCode.isNotEmpty) {
      oldCodeRefs[freshCode] = _db.collection('inviteCodes').doc(freshCode);
    }
    final fallbackCode = normalizeCode(household.inviteCode);
    if (fallbackCode.isNotEmpty) {
      oldCodeRefs[fallbackCode] =
          _db.collection('inviteCodes').doc(fallbackCode);
    }

    try {
      final existingSnap = await _db
          .collection('inviteCodes')
          .where('householdId', isEqualTo: household.id)
          .get();
      for (final doc in existingSnap.docs) {
        oldCodeRefs[doc.id] = doc.reference;
      }
    } on FirebaseException catch (e) {
      if (e.code != 'permission-denied') rethrow;
    }

    final newCode = await _allocateUniqueInviteCode();
    final batch = _db.batch();
    for (final entry in oldCodeRefs.entries) {
      if (entry.key != newCode) {
        batch.delete(entry.value);
      }
    }
    batch.set(_db.collection('inviteCodes').doc(newCode), {
      'householdId': household.id,
      'autoDeleteAt': null,
    });
    batch.update(hhRef, {'inviteCode': newCode});
    await batch.commit();
    return newCode;
  }

  Future<void> setMemberRole({
    required String householdId,
    required String targetUid,
    required MemberRole role,
    required List<Member> currentMembers,
  }) async {
    if (role == MemberRole.member) {
      final adminCount = currentMembers.where((m) => m.isAdmin).length;
      final isTargetAdmin =
          currentMembers.any((m) => m.uid == targetUid && m.isAdmin);
      if (isTargetAdmin && adminCount <= 1) {
        throw StateError('Cannot demote the only Admin.');
      }
    }
    await _householdRef(householdId)
        .collection('members')
        .doc(targetUid)
        .update({'role': role.value});
  }

  Future<void> removeMember({
    required Household household,
    required String targetUid,
    required List<Member> currentMembers,
  }) async {
    final adminCount = currentMembers.where((m) => m.isAdmin).length;
    final isTargetAdmin =
        currentMembers.any((m) => m.uid == targetUid && m.isAdmin);
    if (isTargetAdmin && adminCount <= 1) {
      throw StateError('Cannot remove the only Admin.');
    }

    // Reassign individual tasks to UNASSIGNED so schedules aren't lost.
    final tasksSnap = await _householdRef(household.id)
        .collection('tasks')
        .where('assignedTo', isEqualTo: targetUid)
        .get();

    final batch = _db.batch();
    for (final doc in tasksSnap.docs) {
      batch.update(doc.reference, {'assignedTo': ChoreTask.assignUnassigned});
    }
    batch.delete(_householdRef(household.id).collection('members').doc(targetUid));
    batch.update(_householdRef(household.id), {
      'memberCount': (household.memberCount - 1).clamp(0, household.maxMembers),
    });
    await batch.commit();
  }

  Future<void> leaveHousehold({
    required Household household,
    required String myUid,
    required List<Member> currentMembers,
  }) async {
    final adminCount = currentMembers.where((m) => m.isAdmin).length;
    final amIAdmin = currentMembers.any((m) => m.uid == myUid && m.isAdmin);
    if (amIAdmin && adminCount <= 1 && currentMembers.length > 1) {
      throw StateError('Promote another Admin before leaving.');
    }

    final hhRef = _householdRef(household.id);
    final tasksSnap = await hhRef
        .collection('tasks')
        .where('assignedTo', isEqualTo: myUid)
        .get();

    final hhSnap = await hhRef.get();
    final freshCount = hhSnap.exists && hhSnap.data() != null
        ? ((hhSnap.data()!['memberCount'] as num?)?.toInt() ??
            household.memberCount)
        : household.memberCount;

    final nextCount = (freshCount - 1).clamp(0, household.maxMembers);
    final batch = _db.batch();
    for (final doc in tasksSnap.docs) {
      batch.update(doc.reference, {'assignedTo': ChoreTask.assignUnassigned});
    }
    batch.delete(hhRef.collection('members').doc(myUid));

    final hhUpdate = <String, dynamic>{'memberCount': nextCount};
    if (nextCount == 0) {
      final now = DateTime.now();
      final autoDelTs = Timestamp.fromDate(now.add(emptyGroupAutoDeleteDelay));
      hhUpdate['emptySince'] = Timestamp.fromDate(now);
      hhUpdate['autoDeleteAt'] = autoDelTs;
      final freshCode = hhSnap.exists && hhSnap.data() != null
          ? normalizeCode((hhSnap.data()!['inviteCode'] as String?) ?? '')
          : normalizeCode(household.inviteCode);
      if (freshCode.isNotEmpty) {
        batch.update(_db.collection('inviteCodes').doc(freshCode), {
          'autoDeleteAt': autoDelTs,
        });
      }
    }
    batch.update(hhRef, hhUpdate);
    await batch.commit();
  }

  /// Permanently deletes a household and all group-scoped subcollections
  /// (`inviteCodes`, `tasks`, `calendarEvents`, `unlockRules`, `activityLogs`,
  /// `members`), without affecting individual Firebase Auth user accounts.
  ///
  /// Enforces Admin role, exact group-name match, and concurrency lock both
  /// transactionally and via Firestore Security Rules.
  Future<void> deleteHousehold({
    required String householdId,
    required String adminUid,
    required String confirmedGroupName,
  }) async {
    final hhRef = _householdRef(householdId);
    final adminMemberRef = hhRef.collection('members').doc(adminUid);

    late final String inviteCode;

    // Step 1: Atomic lock + server-side state validation.
    await _db.runTransaction((tx) async {
      final hhSnap = await tx.get(hhRef);
      if (!hhSnap.exists || hhSnap.data() == null) {
        throw StateError('This group has already been deleted.');
      }
      final hh = Household.fromMap(hhSnap.id, hhSnap.data()!);

      final memberSnap = await tx.get(adminMemberRef);
      if (!memberSnap.exists || memberSnap.data() == null) {
        throw StateError('You are no longer a member of this group.');
      }
      final member = Member.fromMap(memberSnap.id, memberSnap.data()!);
      if (!member.isAdmin) {
        throw StateError('Only group Admins can delete a group.');
      }

      if (confirmedGroupName.trim() != hh.name.trim()) {
        throw StateError(
          'Group name does not match. Enter "${hh.name}" exactly.',
        );
      }

      if (hh.deleting) {
        final deletingBy = hhSnap.data()!['deletingBy'] as String?;
        // Allow the same admin to resume an interrupted deletion; only block
        // concurrent deletions initiated by a different admin.
        if (deletingBy != null &&
            deletingBy.isNotEmpty &&
            deletingBy != adminUid) {
          throw StateError('Group deletion is already in progress.');
        }
      }

      inviteCode = hh.inviteCode;
      tx.update(hhRef, {
        'deleting': true,
        'deletingBy': adminUid,
        'deletingAt': FieldValue.serverTimestamp(),
      });
    });

    // Step 2: Delete all group-scoped documents (except the admin's own member
    // doc and the household doc, which MUST be deleted last so
    // `isAdmin(householdId)` stays true throughout cleanup).
    Future<void> deleteRefsInChunks(
      List<DocumentReference<Map<String, dynamic>>> refs,
    ) async {
      const chunkSize = 400;
      for (var i = 0; i < refs.length; i += chunkSize) {
        final end = (i + chunkSize).clamp(0, refs.length);
        final batch = _db.batch();
        for (var j = i; j < end; j++) {
          batch.delete(refs[j]);
        }
        await batch.commit();
      }
    }

    try {
      // Delete ALL inviteCodes belonging to this household (current + any
      // previously orphaned codes) so none pile up after deletion.
      final codeRefs = <String, DocumentReference<Map<String, dynamic>>>{};
      final cleanInvite = normalizeCode(inviteCode);
      if (cleanInvite.isNotEmpty) {
        codeRefs[cleanInvite] = _db.collection('inviteCodes').doc(cleanInvite);
      }
      try {
        final codesSnap = await _db
            .collection('inviteCodes')
            .where('householdId', isEqualTo: householdId)
            .get();
        for (final d in codesSnap.docs) {
          codeRefs[d.id] = d.reference;
        }
      } on FirebaseException catch (e) {
        if (e.code != 'permission-denied') rethrow;
      }
      if (codeRefs.isNotEmpty) {
        try {
          await deleteRefsInChunks(codeRefs.values.toList());
        } on FirebaseException catch (e) {
          if (e.code != 'not-found' && e.code != 'permission-denied') rethrow;
        }
      }

      for (final subCol in const [
        'tasks',
        'calendarEvents',
        'unlockRules',
        'activityLogs',
      ]) {
        try {
          final snap = await hhRef.collection(subCol).get();
          if (snap.docs.isNotEmpty) {
            await deleteRefsInChunks(
              snap.docs.map((d) => d.reference).toList(),
            );
          }
        } on FirebaseException catch (e) {
          // If an older ruleset blocks listing/deleting a specific subcollection
          // (e.g. calendarEvents or activityLogs before rules are deployed),
          // continue cleaning up the remaining collections instead of trapping
          // the household in `deleting: true`.
          if (e.code != 'permission-denied') rethrow;
        }
      }

      final membersSnap = await hhRef.collection('members').get();
      final otherMemberRefs = membersSnap.docs
          .where((d) => d.id != adminUid)
          .map((d) => d.reference)
          .toList();
      if (otherMemberRefs.isNotEmpty) {
        await deleteRefsInChunks(otherMemberRefs);
      }

      // Step 3: Final atomic batch deleting the admin's membership + household.
      final finalBatch = _db.batch();
      finalBatch.delete(adminMemberRef);
      finalBatch.delete(hhRef);
      await finalBatch.commit();
    } catch (_) {
      // Best-effort rollback of the deleting lock so the admin isn't stuck.
      try {
        await hhRef.update({'deleting': false, 'deletingBy': null});
      } catch (_) {}
      rethrow;
    }
  }

  Future<void> updateSettings({
    required String householdId,
    String? name,
    bool? enablePoints,
    bool? allowMembersCreateEvents,
    int? maxMembers,
  }) async {
    final updates = <String, dynamic>{};
    if (name != null && name.trim().isNotEmpty) {
      updates['name'] = name.trim();
    }
    if (enablePoints != null) updates['enablePoints'] = enablePoints;
    if (allowMembersCreateEvents != null) {
      updates['allowMembersCreateEvents'] = allowMembersCreateEvents;
    }
    if (maxMembers != null) updates['maxMembers'] = maxMembers.clamp(2, 20);
    if (updates.isNotEmpty) {
      await _householdRef(householdId).update(updates);
    }
  }

  Future<void> adjustMemberPoints({
    required String householdId,
    required String targetUid,
    required String adminUid,
    required int delta,
    required String note,
  }) async {
    final batch = _db.batch();
    batch.update(_householdRef(householdId).collection('members').doc(targetUid), {
      'points': FieldValue.increment(delta),
    });
    final logRef = _householdRef(householdId).collection('activityLogs').doc();
    batch.set(logRef, {
      'taskId': '',
      'taskTitle': note.trim().isEmpty ? 'Manual adjustment' : note.trim(),
      'targetUid': targetUid,
      'actorUid': adminUid,
      'dueDateStr': '',
      'reason': 'MANUAL_POINTS_ADJUSTED',
      'resolution': 'UNRESOLVED',
      'pointsDelta': delta,
      'timestamp': FieldValue.serverTimestamp(),
    });
    await batch.commit();
  }

  Future<void> saveUnlockRule(String householdId, UnlockRule rule) async {
    final col = _householdRef(householdId).collection('unlockRules');
    if (rule.id.isEmpty) {
      await col.add(rule.toMap());
    } else {
      await col.doc(rule.id).set(rule.toMap());
    }
  }

  Future<void> deleteUnlockRule(String householdId, String ruleId) async {
    await _householdRef(householdId)
        .collection('unlockRules')
        .doc(ruleId)
        .delete();
  }
}
