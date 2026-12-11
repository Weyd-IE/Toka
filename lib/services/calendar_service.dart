import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/calendar_event.dart';

class CalendarService {
  final FirebaseFirestore _db;

  CalendarService({FirebaseFirestore? db})
      : _db = db ?? FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> _eventsCol(String householdId) =>
      _db.collection('households').doc(householdId).collection('calendarEvents');

  /// Watches all calendar events visible to `myUid` using Firestore-rules-safe
  /// queries (GROUP events + events created by `myUid` + SELECTED events where
  /// `myUid` is Admin or listed in `participantUids`).
  Stream<List<CalendarEvent>> watchEvents({
    required String householdId,
    required String myUid,
    required bool isAdmin,
  }) {
    final col = _eventsCol(householdId);
    final controller = StreamController<List<CalendarEvent>>();

    final groupMap = <String, CalendarEvent>{};
    final mineMap = <String, CalendarEvent>{};
    final selectedMap = <String, CalendarEvent>{};
    final ready = <int>{};
    const totalStreams = 3;

    void emitMerged() {
      if (controller.isClosed || ready.length < totalStreams) return;
      final merged = <String, CalendarEvent>{
        ...groupMap,
        ...selectedMap,
        ...mineMap,
      };
      final list = merged.values.toList()
        ..sort((a, b) => a.startAt.compareTo(b.startAt));
      controller.add(list);
    }

    final subs = <StreamSubscription<QuerySnapshot<Map<String, dynamic>>>>[];

    void listenQuery(
      int index,
      Query<Map<String, dynamic>> query,
      Map<String, CalendarEvent> target,
    ) {
      subs.add(
        query.snapshots().listen(
          (snap) {
            ready.add(index);
            target
              ..clear()
              ..addEntries(
                snap.docs.map(
                  (d) => MapEntry(d.id, CalendarEvent.fromMap(d.id, d.data())),
                ),
              );
            emitMerged();
          },
          onError: (Object err, StackTrace st) {
            if (!controller.isClosed) {
              controller.addError(err, st);
            }
          },
        ),
      );
    }

    listenQuery(
      0,
      col.where('visibility', isEqualTo: EventVisibility.group.value),
      groupMap,
    );
    listenQuery(
      1,
      col.where('createdBy', isEqualTo: myUid),
      mineMap,
    );
    if (isAdmin) {
      listenQuery(
        2,
        col.where('visibility', isEqualTo: EventVisibility.selected.value),
        selectedMap,
      );
    } else {
      listenQuery(
        2,
        col
            .where('visibility', isEqualTo: EventVisibility.selected.value)
            .where('participantUids', arrayContains: myUid),
        selectedMap,
      );
    }

    controller.onCancel = () async {
      for (final s in subs) {
        await s.cancel();
      }
    };

    return controller.stream;
  }

  Future<String> saveEvent(String householdId, CalendarEvent event) async {
    final col = _eventsCol(householdId);
    if (event.id.isEmpty) {
      final docRef = col.doc();
      await docRef.set(event.toMap());
      return docRef.id;
    }
    await col.doc(event.id).set(event.toMap(), SetOptions(merge: true));
    return event.id;
  }

  Future<void> deleteEvent(String householdId, String eventId) async {
    await _eventsCol(householdId).doc(eventId).delete();
  }

  /// Updates ONLY the calling member's attendance key, matching the
  /// backend Firestore Security Rule for member RSVP updates.
  Future<void> setAttendance({
    required String householdId,
    required String eventId,
    required String memberUid,
    required AttendanceStatus status,
  }) async {
    await _eventsCol(householdId).doc(eventId).update({
      'attendance.$memberUid': status.value,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }
}
