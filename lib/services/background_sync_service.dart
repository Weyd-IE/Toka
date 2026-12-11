import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';

import '../models/calendar_event.dart';
import '../models/household.dart';
import 'notification_service.dart';
import 'task_service.dart';

const String kChoreSyncUniqueName = 'household_chore_sync';
const String kChoreSyncTaskName = 'choreSyncTask';

@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    try {
      await Firebase.initializeApp();
      final auth = FirebaseAuth.instance;
      if (auth.currentUser == null) return true;
      final uid = auth.currentUser!.uid;

      final prefs = await SharedPreferences.getInstance();
      final householdId = prefs.getString('active_household_id');
      if (householdId == null || householdId.isEmpty) return true;

      final db = FirebaseFirestore.instance;
      final hhSnap = await db.collection('households').doc(householdId).get();
      if (!hhSnap.exists || hhSnap.data() == null) return true;
      final household = Household.fromMap(hhSnap.id, hhSnap.data()!);

      final membersSnap = await db
          .collection('households')
          .doc(householdId)
          .collection('members')
          .get();
      final memberUids = membersSnap.docs.map((d) => d.id).toList();

      final taskService = TaskService(db: db);
      final tasks = await taskService.fetchTasksOnce(householdId);

      await taskService.runRolloverSweep(
        household: household,
        tasks: tasks,
        allMemberUids: memberUids,
      );

      final refreshedTasks = await taskService.fetchTasksOnce(householdId);
      final events = <CalendarEvent>[];
      try {
        final evCol = db
            .collection('households')
            .doc(householdId)
            .collection('calendarEvents');
        final groupSnap =
            await evCol.where('visibility', isEqualTo: 'GROUP').get();
        for (final d in groupSnap.docs) {
          events.add(CalendarEvent.fromMap(d.id, d.data()));
        }
      } catch (_) {}

      await NotificationService.instance.init(timezoneName: household.timezone);
      await NotificationService.instance.rescheduleForMember(
        tasks: refreshedTasks,
        events: events,
        memberUid: uid,
        allMemberUids: memberUids,
      );
      return true;
    } catch (_) {
      return false;
    }
  });
}

class BackgroundSyncService {
  BackgroundSyncService._();

  static Future<void> initializeAndSchedule() async {
    await Workmanager().initialize(callbackDispatcher);
    await Workmanager().registerPeriodicTask(
      kChoreSyncUniqueName,
      kChoreSyncTaskName,
      frequency: const Duration(hours: 2),
      existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
      constraints: Constraints(networkType: NetworkType.connected),
    );
  }
}
