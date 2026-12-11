import 'package:cloud_firestore/cloud_firestore.dart';

class Household {
  final String id;
  final String name;
  final String inviteCode;
  final String createdBy;
  final bool enablePoints;
  final bool allowMembersCreateEvents;
  final bool deleting;
  final String timezone;
  final int maxMembers;
  final int memberCount;
  final DateTime? createdAt;
  final DateTime? emptySince;
  final DateTime? autoDeleteAt;

  const Household({
    required this.id,
    required this.name,
    required this.inviteCode,
    required this.createdBy,
    this.enablePoints = false,
    this.allowMembersCreateEvents = true,
    this.deleting = false,
    this.timezone = 'UTC',
    this.maxMembers = 10,
    this.memberCount = 1,
    this.createdAt,
    this.emptySince,
    this.autoDeleteAt,
  });

  factory Household.fromMap(String id, Map<String, dynamic> data) {
    final ts = data['createdAt'];
    final emptyTs = data['emptySince'];
    final autoDelTs = data['autoDeleteAt'];
    return Household(
      id: id,
      name: (data['name'] as String?) ?? 'Household',
      inviteCode: (data['inviteCode'] as String?) ?? '',
      createdBy: (data['createdBy'] as String?) ?? '',
      enablePoints: (data['enablePoints'] as bool?) ?? false,
      allowMembersCreateEvents:
          (data['allowMembersCreateEvents'] as bool?) ?? true,
      deleting: (data['deleting'] as bool?) ?? false,
      timezone: (data['timezone'] as String?) ?? 'UTC',
      maxMembers: (data['maxMembers'] as num?)?.toInt() ?? 10,
      memberCount: (data['memberCount'] as num?)?.toInt() ?? 1,
      createdAt: ts is Timestamp ? ts.toDate() : null,
      emptySince: emptyTs is Timestamp ? emptyTs.toDate() : null,
      autoDeleteAt: autoDelTs is Timestamp ? autoDelTs.toDate() : null,
    );
  }

  Map<String, dynamic> toMap() => {
        'name': name,
        'inviteCode': inviteCode,
        'createdBy': createdBy,
        'enablePoints': enablePoints,
        'allowMembersCreateEvents': allowMembersCreateEvents,
        'deleting': deleting,
        'timezone': timezone,
        'maxMembers': maxMembers,
        'memberCount': memberCount,
        'createdAt': createdAt != null
            ? Timestamp.fromDate(createdAt!)
            : FieldValue.serverTimestamp(),
        'emptySince':
            emptySince != null ? Timestamp.fromDate(emptySince!) : null,
        'autoDeleteAt':
            autoDeleteAt != null ? Timestamp.fromDate(autoDeleteAt!) : null,
      };

  Household copyWith({
    String? name,
    String? inviteCode,
    bool? enablePoints,
    bool? allowMembersCreateEvents,
    bool? deleting,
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
      allowMembersCreateEvents:
          allowMembersCreateEvents ?? this.allowMembersCreateEvents,
      deleting: deleting ?? this.deleting,
      timezone: timezone ?? this.timezone,
      maxMembers: maxMembers ?? this.maxMembers,
      memberCount: memberCount ?? this.memberCount,
      createdAt: createdAt,
    );
  }
}
