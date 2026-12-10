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

  DocumentReference<Map<String, dynamic>> _householdRef(String id) =>
      _db.collection('households').doc(id);

  Stream<Household?> watchHousehold(String householdId) {
    return _householdRef(householdId).snapshots().map((snap) {
      if (!snap.exists || snap.data() == null) return null;
      return Household.fromMap(snap.id, snap.data()!);
    });
  }

  Stream<List<Member>> watchMembers(String householdId) {
    return _householdRef(householdId)
        .collection('members')
        .orderBy('joinedAt')
        .snapshots()
        .map((q) => q.docs.map((d) => Member.fromMap(d.id, d.data())).toList());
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
  }) async {
    final hhRef = _db.collection('households').doc();
    final code = generateInviteCode();
    final batch = _db.batch();

    final hh = Household(
      id: hhRef.id,
      name: householdName.trim(),
      inviteCode: code,
      createdBy: uid,
      enablePoints: false,
      timezone: timezone,
      maxMembers: maxMembers.clamp(2, 20),
      memberCount: 1,
    );

    final member = Member(
      uid: uid,
      username: username.trim(),
      role: MemberRole.admin,
      points: 0,
      joinCode: code,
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

    final codeSnap = await _db.collection('inviteCodes').doc(code).get();
    if (!codeSnap.exists || codeSnap.data() == null) {
      throw StateError('No household found for code $code.');
    }

    final householdId = codeSnap.data()!['householdId'] as String;
    final hhRef = _householdRef(householdId);
    final hhSnap = await hhRef.get();
    if (!hhSnap.exists || hhSnap.data() == null) {
      throw StateError('Household no longer exists.');
    }

    final hh = Household.fromMap(hhSnap.id, hhSnap.data()!);
    if (hh.memberCount >= hh.maxMembers) {
      throw StateError(
        'This household has reached its ${hh.maxMembers}-member limit. '
        'Ask an Admin to remove an old device or raise the limit.',
      );
    }

    final batch = _db.batch();
    batch.set(
      hhRef.collection('members').doc(uid),
      Member(
        uid: uid,
        username: username.trim(),
        role: MemberRole.member,
        points: 0,
        joinCode: code,
      ).toMap(),
    );
    batch.update(hhRef, {'memberCount': hh.memberCount + 1});

    await batch.commit();
    return householdId;
  }

  Future<void> regenerateInviteCode(Household household) async {
    final newCode = generateInviteCode();
    final batch = _db.batch();
    if (household.inviteCode.isNotEmpty) {
      batch.delete(_db.collection('inviteCodes').doc(household.inviteCode));
    }
    batch.set(_db.collection('inviteCodes').doc(newCode), {
      'householdId': household.id,
    });
    batch.update(_householdRef(household.id), {'inviteCode': newCode});
    await batch.commit();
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
    final batch = _db.batch();
    batch.delete(_householdRef(household.id).collection('members').doc(myUid));
    batch.update(_householdRef(household.id), {
      'memberCount': (household.memberCount - 1).clamp(0, household.maxMembers),
    });
    await batch.commit();
  }

  Future<void> updateSettings({
    required String householdId,
    bool? enablePoints,
    int? maxMembers,
  }) async {
    final updates = <String, dynamic>{};
    if (enablePoints != null) updates['enablePoints'] = enablePoints;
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
