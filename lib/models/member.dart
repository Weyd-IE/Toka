import 'package:cloud_firestore/cloud_firestore.dart';

enum MemberRole {
  admin('ADMIN'),
  member('MEMBER');

  final String value;
  const MemberRole(this.value);

  static MemberRole fromString(String? raw) =>
      raw == 'ADMIN' ? MemberRole.admin : MemberRole.member;
}

class Member {
  final String uid;
  final String username;
  final MemberRole role;
  final int points;
  final String joinCode;
  final DateTime? joinedAt;

  const Member({
    required this.uid,
    required this.username,
    required this.role,
    this.points = 0,
    this.joinCode = '',
    this.joinedAt,
  });

  bool get isAdmin => role == MemberRole.admin;

  factory Member.fromMap(String uid, Map<String, dynamic> data) {
    final ts = data['joinedAt'];
    return Member(
      uid: uid,
      username: (data['username'] as String?) ?? 'Member',
      role: MemberRole.fromString(data['role'] as String?),
      points: (data['points'] as num?)?.toInt() ?? 0,
      joinCode: (data['joinCode'] as String?) ?? '',
      joinedAt: ts is Timestamp ? ts.toDate() : null,
    );
  }

  Map<String, dynamic> toMap() => {
        'username': username,
        'role': role.value,
        'points': points,
        'joinCode': joinCode,
        'joinedAt': joinedAt != null
            ? Timestamp.fromDate(joinedAt!)
            : FieldValue.serverTimestamp(),
      };
}
