import 'package:cloud_firestore/cloud_firestore.dart';

class Household {
  final String id;
  final String name;
  final String inviteCode;
  final String createdBy;
  final bool enablePoints;
  final String timezone;
  final int maxMembers;
  final int memberCount;
  final DateTime? createdAt;

  const Household({
    required this.id,
    required this.name,
    required this.inviteCode,
    required this.createdBy,
    this.enablePoints = false,
    this.timezone = 'UTC',
    this.maxMembers = 10,
    this.memberCount = 1,
    this.createdAt,
  });

  factory Household.fromMap(String id, Map<String, dynamic> data) {
    final ts = data['createdAt'];
    return Household(
      id: id,
      name: (data['name'] as String?) ?? 'Household',
      inviteCode: (data['inviteCode'] as String?) ?? '',
      createdBy: (data['createdBy'] as String?) ?? '',
      enablePoints: (data['enablePoints'] as bool?) ?? false,
      timezone: (data['timezone'] as String?) ?? 'UTC',
      maxMembers: (data['maxMembers'] as num?)?.toInt() ?? 10,
      memberCount: (data['memberCount'] as num?)?.toInt() ?? 1,
      createdAt: ts is Timestamp ? ts.toDate() : null,
    );
  }

  Map<String, dynamic> toMap() => {
        'name': name,
        'inviteCode': inviteCode,
        'createdBy': createdBy,
        'enablePoints': enablePoints,
        'timezone': timezone,
        'maxMembers': maxMembers,
        'memberCount': memberCount,
        'createdAt': createdAt != null
            ? Timestamp.fromDate(createdAt!)
            : FieldValue.serverTimestamp(),
      };

  Household copyWith({
    String? name,
    String? inviteCode,
    bool? enablePoints,
    String? timezone,
    int? maxMembers,
    int? memberCount,
  }) {
    return Household(
      id: id,
      name: name ?? this.name,
      inviteCode: inviteCode ?? this.inviteCode,
      createdBy: createdBy,
      enablePoints: enablePoints ?? this.enablePoints,
      timezone: timezone ?? this.timezone,
      maxMembers: maxMembers ?? this.maxMembers,
      memberCount: memberCount ?? this.memberCount,
      createdAt: createdAt,
    );
  }
}
