import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

enum EventCategory {
  outing('OUTING', 'Family Outing', Icons.park_rounded, 0xFF2E7D5B),
  appointment('APPOINTMENT', 'Appointment', Icons.medical_services_rounded, 0xFF336699),
  school('SCHOOL', 'School', Icons.school_rounded, 0xFF7B4EA3),
  gathering('GATHERING', 'Gathering', Icons.celebration_rounded, 0xFFD96500),
  shopping('SHOPPING', 'Shopping', Icons.shopping_bag_rounded, 0xFFB86B11),
  chore('CHORE', 'Household', Icons.home_repair_service_rounded, 0xFF5D6D7E),
  vacation('VACATION', 'Vacation', Icons.flight_takeoff_rounded, 0xFF00838F),
  deadline('DEADLINE', 'Deadline', Icons.flag_rounded, 0xFFC62828),
  other('OTHER', 'Other', Icons.event_rounded, 0xFF6B5D52);

  final String value;
  final String label;
  final IconData icon;
  final int defaultColorHex;

  const EventCategory(
    this.value,
    this.label,
    this.icon,
    this.defaultColorHex,
  );

  Color get color => Color(defaultColorHex);

  static EventCategory fromString(String? raw) =>
      EventCategory.values.firstWhere(
        (e) => e.value == raw,
        orElse: () => EventCategory.other,
      );
}

enum EventRecurrence {
  none('NONE', 'Does not repeat'),
  daily('DAILY', 'Daily'),
  weekly('WEEKLY', 'Weekly'),
  monthly('MONTHLY', 'Monthly'),
  yearly('YEARLY', 'Yearly');

  final String value;
  final String label;
  const EventRecurrence(this.value, this.label);

  static EventRecurrence fromString(String? raw) =>
      EventRecurrence.values.firstWhere(
        (e) => e.value == raw,
        orElse: () => EventRecurrence.none,
      );
}

enum EventVisibility {
  group('GROUP', 'Whole Family', 'Everyone in this group can see this event'),
  selected(
    'SELECTED',
    'Selected Members',
    'Only selected participants and Admins can see this event',
  ),
  private(
    'PRIVATE',
    'Only Me (Personal)',
    'Hidden from other family members',
  );

  final String value;
  final String label;
  final String description;
  const EventVisibility(this.value, this.label, this.description);

  static EventVisibility fromString(String? raw) =>
      EventVisibility.values.firstWhere(
        (e) => e.value == raw,
        orElse: () => EventVisibility.group,
      );
}

enum EventEditPermission {
  creatorAndAdmins('CREATOR_AND_ADMINS', 'Creator & Admins'),
  adminsOnly('ADMINS_ONLY', 'Admins Only'),
  allMembers('ALL_MEMBERS', 'All Family Members');

  final String value;
  final String label;
  const EventEditPermission(this.value, this.label);

  static EventEditPermission fromString(String? raw) =>
      EventEditPermission.values.firstWhere(
        (e) => e.value == raw,
        orElse: () => EventEditPermission.creatorAndAdmins,
      );
}

enum AttendanceStatus {
  going('GOING', 'Going', Icons.check_circle_rounded),
  maybe('MAYBE', 'Maybe', Icons.help_outline_rounded),
  declined('DECLINED', "Can't go", Icons.cancel_outlined);

  final String value;
  final String label;
  final IconData icon;
  const AttendanceStatus(this.value, this.label, this.icon);

  static AttendanceStatus? fromString(String? raw) {
    if (raw == null) return null;
    for (final s in AttendanceStatus.values) {
      if (s.value == raw) return s;
    }
    return null;
  }
}

class CalendarEvent {
  final String id;
  final String title;
  final String description;
  final DateTime startAt;
  final DateTime endAt;
  final bool isAllDay;
  final EventCategory category;
  final int? colorHex;
  final String location;
  final String notes;
  final List<String> participantUids;
  final Map<String, AttendanceStatus> attendance;
  final EventRecurrence recurrence;
  final DateTime? recurrenceUntil;
  final int? reminderMinutesBefore;
  final EventVisibility visibility;
  final EventEditPermission editPermission;
  final String createdBy;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  const CalendarEvent({
    required this.id,
    required this.title,
    this.description = '',
    required this.startAt,
    required this.endAt,
    this.isAllDay = false,
    this.category = EventCategory.other,
    this.colorHex,
    this.location = '',
    this.notes = '',
    this.participantUids = const [],
    this.attendance = const {},
    this.recurrence = EventRecurrence.none,
    this.recurrenceUntil,
    this.reminderMinutesBefore,
    this.visibility = EventVisibility.group,
    this.editPermission = EventEditPermission.creatorAndAdmins,
    required this.createdBy,
    this.createdAt,
    this.updatedAt,
  });

  Color get displayColor => Color(colorHex ?? category.defaultColorHex);

  bool get isForWholeFamily =>
      visibility == EventVisibility.group && participantUids.isEmpty;

  bool get isMultiDay {
    final s = DateTime(startAt.year, startAt.month, startAt.day);
    final e = DateTime(endAt.year, endAt.month, endAt.day);
    return e.isAfter(s);
  }

  bool canView(String uid, {required bool isAdmin}) {
    if (createdBy == uid) return true;
    switch (visibility) {
      case EventVisibility.group:
        return true;
      case EventVisibility.selected:
        return isAdmin || participantUids.contains(uid);
      case EventVisibility.private:
        return false;
    }
  }

  bool canEdit(String uid, {required bool isAdmin}) {
    if (visibility == EventVisibility.private) {
      return createdBy == uid;
    }
    if (isAdmin) return true;
    if (createdBy == uid && editPermission != EventEditPermission.adminsOnly) {
      return true;
    }
    if (editPermission == EventEditPermission.allMembers) {
      return canView(uid, isAdmin: isAdmin);
    }
    return false;
  }

  bool canDelete(String uid, {required bool isAdmin}) {
    if (visibility == EventVisibility.private) {
      return createdBy == uid;
    }
    return isAdmin || createdBy == uid;
  }

  bool isParticipant(String uid) {
    if (visibility == EventVisibility.private) return createdBy == uid;
    if (participantUids.isEmpty) return true;
    return participantUids.contains(uid) || createdBy == uid;
  }

  factory CalendarEvent.fromMap(String id, Map<String, dynamic> data) {
    DateTime parseTs(dynamic raw, DateTime fallback) {
      if (raw is Timestamp) return raw.toDate();
      if (raw is String) return DateTime.tryParse(raw) ?? fallback;
      return fallback;
    }

    final now = DateTime.now();
    final start = parseTs(data['startAt'], now);
    final end = parseTs(data['endAt'], start.add(const Duration(hours: 1)));

    final rawAttendance =
        data['attendance'] as Map<String, dynamic>? ?? const {};
    final parsedAttendance = <String, AttendanceStatus>{};
    for (final entry in rawAttendance.entries) {
      final status = AttendanceStatus.fromString(entry.value as String?);
      if (status != null) {
        parsedAttendance[entry.key] = status;
      }
    }

    final untilRaw = data['recurrenceUntil'];
    final createdRaw = data['createdAt'];
    final updatedRaw = data['updatedAt'];

    return CalendarEvent(
      id: id,
      title: (data['title'] as String?) ?? '',
      description: (data['description'] as String?) ?? '',
      startAt: start,
      endAt: end.isBefore(start) ? start : end,
      isAllDay: (data['isAllDay'] as bool?) ?? false,
      category: EventCategory.fromString(data['category'] as String?),
      colorHex: (data['colorHex'] as num?)?.toInt(),
      location: (data['location'] as String?) ?? '',
      notes: (data['notes'] as String?) ?? '',
      participantUids: (data['participantUids'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
      attendance: parsedAttendance,
      recurrence: EventRecurrence.fromString(data['recurrence'] as String?),
      recurrenceUntil:
          untilRaw is Timestamp ? untilRaw.toDate() : null,
      reminderMinutesBefore:
          (data['reminderMinutesBefore'] as num?)?.toInt(),
      visibility: EventVisibility.fromString(data['visibility'] as String?),
      editPermission:
          EventEditPermission.fromString(data['editPermission'] as String?),
      createdBy: (data['createdBy'] as String?) ?? '',
      createdAt: createdRaw is Timestamp ? createdRaw.toDate() : null,
      updatedAt: updatedRaw is Timestamp ? updatedRaw.toDate() : null,
    );
  }

  Map<String, dynamic> toMap() => {
        'title': title,
        'description': description,
        'startAt': Timestamp.fromDate(startAt),
        'endAt': Timestamp.fromDate(endAt.isBefore(startAt) ? startAt : endAt),
        'isAllDay': isAllDay,
        'category': category.value,
        'colorHex': colorHex,
        'location': location,
        'notes': notes,
        'participantUids': participantUids,
        'attendance': attendance.map((k, v) => MapEntry(k, v.value)),
        'recurrence': recurrence.value,
        'recurrenceUntil': recurrenceUntil != null
            ? Timestamp.fromDate(recurrenceUntil!)
            : null,
        'reminderMinutesBefore': reminderMinutesBefore,
        'visibility': visibility.value,
        'editPermission': editPermission.value,
        'createdBy': createdBy,
        'createdAt': createdAt != null
            ? Timestamp.fromDate(createdAt!)
            : FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      };

  CalendarEvent copyWith({
    String? id,
    String? title,
    String? description,
    DateTime? startAt,
    DateTime? endAt,
    bool? isAllDay,
    EventCategory? category,
    int? colorHex,
    String? location,
    String? notes,
    List<String>? participantUids,
    Map<String, AttendanceStatus>? attendance,
    EventRecurrence? recurrence,
    DateTime? recurrenceUntil,
    int? reminderMinutesBefore,
    EventVisibility? visibility,
    EventEditPermission? editPermission,
    String? createdBy,
  }) {
    return CalendarEvent(
      id: id ?? this.id,
      title: title ?? this.title,
      description: description ?? this.description,
      startAt: startAt ?? this.startAt,
      endAt: endAt ?? this.endAt,
      isAllDay: isAllDay ?? this.isAllDay,
      category: category ?? this.category,
      colorHex: colorHex ?? this.colorHex,
      location: location ?? this.location,
      notes: notes ?? this.notes,
      participantUids: participantUids ?? this.participantUids,
      attendance: attendance ?? this.attendance,
      recurrence: recurrence ?? this.recurrence,
      recurrenceUntil: recurrenceUntil ?? this.recurrenceUntil,
      reminderMinutesBefore:
          reminderMinutesBefore ?? this.reminderMinutesBefore,
      visibility: visibility ?? this.visibility,
      editPermission: editPermission ?? this.editPermission,
      createdBy: createdBy ?? this.createdBy,
      createdAt: createdAt,
      updatedAt: updatedAt,
    );
  }
}
