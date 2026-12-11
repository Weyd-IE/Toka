import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/activity_log.dart';
import '../models/calendar_event.dart';
import '../models/chore_task.dart';
import '../models/household.dart';
import '../models/member.dart';
import '../models/unlock_rule.dart';
import '../services/auth_service.dart';
import '../services/calendar_service.dart';
import '../services/household_service.dart';
import '../services/notification_service.dart';
import '../services/task_service.dart';
import '../services/update_check_service.dart';

final authServiceProvider = Provider<AuthService>((ref) => AuthService());
final householdServiceProvider =
    Provider<HouseholdService>((ref) => HouseholdService());
final taskServiceProvider = Provider<TaskService>((ref) => TaskService());
final calendarServiceProvider =
    Provider<CalendarService>((ref) => CalendarService());
final updateCheckServiceProvider =
    Provider<UpdateCheckService>((ref) => UpdateCheckService());

/// Preloaded from SharedPreferences during parallel bootstrap in `main()`.
final preloadedHouseholdIdProvider = Provider<String?>((ref) => null);
final preloadedHouseholdReadyProvider = Provider<bool>((ref) => false);

class ActiveHouseholdNotifier extends Notifier<String?> {
  @override
  String? build() => ref.read(preloadedHouseholdIdProvider);

  Future<void> loadSaved() async {
    if (ref.read(activeHouseholdLoadedProvider)) return;
    final saved = await ref.read(authServiceProvider).getActiveHouseholdId();
    state = saved;
    ref.read(activeHouseholdLoadedProvider.notifier).markLoaded();
  }

  Future<void> setHousehold(String? id) async {
    final normalized = (id == null || id.isEmpty) ? null : id;
    await ref.read(authServiceProvider).setActiveHouseholdId(normalized);
    if (normalized == null) {
      await NotificationService.instance.cancelAll();
    }
    state = normalized;
    // Clear any cached stream data/errors (such as a prior permission-denied
    // from a deleted group) so the next household starts completely fresh.
    ref.invalidate(householdStreamProvider);
    ref.invalidate(myMemberStreamProvider);
    ref.invalidate(membersStreamProvider);
    ref.invalidate(tasksStreamProvider);
    ref.invalidate(calendarEventsStreamProvider);
    ref.invalidate(activityLogsStreamProvider);
    ref.invalidate(unlockRulesStreamProvider);
    ref.read(activeHouseholdLoadedProvider.notifier).markLoaded();
  }
}

class ActiveHouseholdLoadedNotifier extends Notifier<bool> {
  @override
  bool build() => ref.read(preloadedHouseholdReadyProvider);

  void markLoaded() => state = true;
}

class SessionNoticeNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  void setNotice(String? message) => state = message;
  void clear() => state = null;
}

final activeHouseholdIdProvider =
    NotifierProvider<ActiveHouseholdNotifier, String?>(
  ActiveHouseholdNotifier.new,
);

final activeHouseholdLoadedProvider =
    NotifierProvider<ActiveHouseholdLoadedNotifier, bool>(
  ActiveHouseholdLoadedNotifier.new,
);

final sessionNoticeProvider = NotifierProvider<SessionNoticeNotifier, String?>(
  SessionNoticeNotifier.new,
);

final currentUidProvider = FutureProvider<String>((ref) async {
  final user = await ref.read(authServiceProvider).ensureSignedIn();
  return user.uid;
});

final householdStreamProvider = StreamProvider<Household?>((ref) {
  final id = ref.watch(activeHouseholdIdProvider);
  if (id == null || id.isEmpty) return Stream.value(null);
  return ref.watch(householdServiceProvider).watchHousehold(id);
});

final myMemberStreamProvider = StreamProvider<Member?>((ref) {
  final id = ref.watch(activeHouseholdIdProvider);
  final uid = ref.watch(currentUidProvider).value;
  if (id == null || id.isEmpty || uid == null || uid.isEmpty) {
    return Stream.value(null);
  }
  return ref.watch(householdServiceProvider).watchMember(id, uid);
});

final membersStreamProvider = StreamProvider<List<Member>>((ref) {
  final id = ref.watch(activeHouseholdIdProvider);
  if (id == null || id.isEmpty) return Stream.value(const []);
  return ref.watch(householdServiceProvider).watchMembers(id);
});

final tasksStreamProvider = StreamProvider<List<ChoreTask>>((ref) {
  final id = ref.watch(activeHouseholdIdProvider);
  if (id == null || id.isEmpty) return Stream.value(const []);
  return ref.watch(taskServiceProvider).watchTasks(id);
});

final calendarEventsStreamProvider = StreamProvider<List<CalendarEvent>>((ref) {
  final id = ref.watch(activeHouseholdIdProvider);
  final uid = ref.watch(currentUidProvider).value;
  // Select only the admin flag (and wait until myMember resolves) so we never
  // open 3 queries as non-admin and immediately tear them down to re-subscribe
  // as admin, and so unrelated member field updates (e.g. points) don't churn
  // calendar listeners.
  final isAdmin = ref.watch(
    myMemberStreamProvider.select((a) => a.hasValue ? (a.value?.isAdmin ?? false) : null),
  );
  if (id == null || id.isEmpty || uid == null || uid.isEmpty || isAdmin == null) {
    return Stream.value(const []);
  }
  return ref.watch(calendarServiceProvider).watchEvents(
        householdId: id,
        myUid: uid,
        isAdmin: isAdmin,
      );
});

final activityLogsStreamProvider = StreamProvider<List<ActivityLog>>((ref) {
  final id = ref.watch(activeHouseholdIdProvider);
  if (id == null || id.isEmpty) return Stream.value(const []);
  return ref.watch(taskServiceProvider).watchActivityLogs(id, limit: 50);
});

final unlockRulesStreamProvider = StreamProvider<List<UnlockRule>>((ref) {
  final id = ref.watch(activeHouseholdIdProvider);
  if (id == null || id.isEmpty) return Stream.value(const []);
  return ref.watch(householdServiceProvider).watchUnlockRules(id);
});

final updateAvailableProvider = FutureProvider<AppUpdateInfo?>((ref) {
  return ref.watch(updateCheckServiceProvider).checkAvailableUpdate();
});

/// Emits the current local [DateTime] immediately and every minute so
/// countdowns, ongoing/upcoming/ended event states, and overdue checks stay
/// seamlessly up to date without manual reloading.
final minuteTickProvider = StreamProvider<DateTime>((ref) async* {
  yield DateTime.now();
  await for (final _ in Stream<void>.periodic(const Duration(minutes: 1))) {
    yield DateTime.now();
  }
});
