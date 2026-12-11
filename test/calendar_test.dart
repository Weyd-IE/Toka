import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toka/logic/calendar_logic.dart';
import 'package:toka/models/calendar_event.dart';
import 'package:toka/services/calendar_service.dart';

void main() {
  group('CalendarLogic recurrence & multi-day expansion', () {
    test('multi-day all-day event spans every day in range', () {
      final vacation = CalendarEvent(
        id: 'e1',
        title: 'Beach Trip',
        startAt: DateTime(2026, 12, 20, 0, 0),
        endAt: DateTime(2026, 12, 22, 23, 59),
        isAllDay: true,
        category: EventCategory.vacation,
        createdBy: 'admin1',
      );

      final occs = CalendarLogic.expandEventsForRange(
        [vacation],
        DateTime(2026, 12, 1),
        DateTime(2026, 12, 31),
      );
      expect(occs.length, 1);
      expect(
        CalendarLogic.occurrencesOnDay(occs, DateTime(2026, 12, 20)).length,
        1,
      );
      expect(
        CalendarLogic.occurrencesOnDay(occs, DateTime(2026, 12, 21)).length,
        1,
      );
      expect(
        CalendarLogic.occurrencesOnDay(occs, DateTime(2026, 12, 22)).length,
        1,
      );
      expect(
        CalendarLogic.occurrencesOnDay(occs, DateTime(2026, 12, 23)),
        isEmpty,
      );
    });

    test('weekly recurring event expands within range and stops at recurrenceUntil',
        () {
      final soccer = CalendarEvent(
        id: 'e2',
        title: 'Soccer Practice',
        startAt: DateTime(2026, 12, 1, 16, 0),
        endAt: DateTime(2026, 12, 1, 17, 30),
        recurrence: EventRecurrence.weekly,
        recurrenceUntil: DateTime(2026, 12, 16),
        createdBy: 'admin1',
      );

      final occs = CalendarLogic.expandEventsForRange(
        [soccer],
        DateTime(2026, 12, 1),
        DateTime(2026, 12, 31),
      );
      // Dec 1, Dec 8, Dec 15 (Dec 22 is after Dec 16)
      expect(occs.length, 3);
      expect(occs.map((o) => o.startAt.day).toList(), [1, 8, 15]);
    });

    test('monthly recurring event clamps Jan 31 to Feb 28 in non-leap year', () {
      final bill = CalendarEvent(
        id: 'e3',
        title: 'Rent Due',
        startAt: DateTime(2026, 1, 31, 9, 0),
        endAt: DateTime(2026, 1, 31, 10, 0),
        recurrence: EventRecurrence.monthly,
        createdBy: 'admin1',
      );

      final occs = CalendarLogic.expandEventsForRange(
        [bill],
        DateTime(2026, 2, 1),
        DateTime(2026, 2, 28),
      );
      expect(occs.length, 1);
      expect(occs.single.startAt, DateTime(2026, 2, 28, 9, 0));
    });
  });

  group('CalendarEvent permissions', () {
    test('visibility & edit rules enforce PRIVATE, SELECTED, and ADMINS_ONLY',
        () {
      final priv = CalendarEvent(
        id: 'p1',
        title: 'Personal Dentist',
        startAt: DateTime(2026, 12, 12, 10, 0),
        endAt: DateTime(2026, 12, 12, 11, 0),
        visibility: EventVisibility.private,
        createdBy: 'kid1',
      );
      expect(priv.canView('kid1', isAdmin: false), isTrue);
      expect(priv.canView('admin1', isAdmin: true), isFalse);
      expect(priv.canEdit('admin1', isAdmin: true), isFalse);
      expect(priv.canDelete('admin1', isAdmin: true), isFalse);

      final adminOnly = CalendarEvent(
        id: 'g1',
        title: 'Family Meeting',
        startAt: DateTime(2026, 12, 12, 18, 0),
        endAt: DateTime(2026, 12, 12, 19, 0),
        visibility: EventVisibility.group,
        editPermission: EventEditPermission.adminsOnly,
        createdBy: 'admin1',
      );
      expect(adminOnly.canView('kid1', isAdmin: false), isTrue);
      expect(adminOnly.canEdit('kid1', isAdmin: false), isFalse);
      expect(adminOnly.canDelete('kid1', isAdmin: false), isFalse);
      expect(adminOnly.canEdit('admin1', isAdmin: true), isTrue);
    });
  });

  group('CalendarService Firestore operations', () {
    test('create, RSVP attendance, visibility stream filtering, and delete',
        () async {
      final db = FakeFirebaseFirestore();
      final service = CalendarService(db: db);

      final groupId = await service.saveEvent(
        'hh1',
        CalendarEvent(
          id: '',
          title: 'Sunday Picnic',
          startAt: DateTime(2026, 12, 13, 11, 0),
          endAt: DateTime(2026, 12, 13, 15, 0),
          visibility: EventVisibility.group,
          createdBy: 'admin1',
        ),
      );
      await service.saveEvent(
        'hh1',
        CalendarEvent(
          id: '',
          title: 'Secret Gift Shopping',
          startAt: DateTime(2026, 12, 14, 10, 0),
          endAt: DateTime(2026, 12, 14, 12, 0),
          visibility: EventVisibility.private,
          createdBy: 'admin1',
        ),
      );

      // Kid sees only the GROUP event, never admin's PRIVATE event
      final kidEvents = await service
          .watchEvents(householdId: 'hh1', myUid: 'kid1', isAdmin: false)
          .first;
      expect(kidEvents.map((e) => e.title), ['Sunday Picnic']);

      // Admin sees both GROUP and their own PRIVATE event
      final adminEvents = await service
          .watchEvents(householdId: 'hh1', myUid: 'admin1', isAdmin: true)
          .first;
      expect(adminEvents.length, 2);

      // Kid RSVPs Going
      await service.setAttendance(
        householdId: 'hh1',
        eventId: groupId,
        memberUid: 'kid1',
        status: AttendanceStatus.going,
      );
      final updated = await service
          .watchEvents(householdId: 'hh1', myUid: 'kid1', isAdmin: false)
          .first;
      expect(updated.single.attendance['kid1'], AttendanceStatus.going);

      // Admin deletes event
      await service.deleteEvent('hh1', groupId);
      final afterDelete = await service
          .watchEvents(householdId: 'hh1', myUid: 'kid1', isAdmin: false)
          .first;
      expect(afterDelete, isEmpty);
    });
  });
}
