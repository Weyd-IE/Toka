import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/activity_log.dart';
import '../models/chore_task.dart';
import '../models/household.dart';
import '../models/member.dart';
import '../models/unlock_rule.dart';
import '../services/auth_service.dart';
import '../services/household_service.dart';
import '../services/task_service.dart';
import '../services/update_check_service.dart';

final authServiceProvider = Provider<AuthService>((ref) => AuthService());
final householdServiceProvider =
    Provider<HouseholdService>((ref) => HouseholdService());
final taskServiceProvider = Provider<TaskService>((ref) => TaskService());
final updateCheckServiceProvider =
    Provider<UpdateCheckService>((ref) => UpdateCheckService());

class ActiveHouseholdNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  Future<void> loadSaved() async {
    final saved = await ref.read(authServiceProvider).getActiveHouseholdId();
    state = saved;
  }

  Future<void> setHousehold(String? id) async {
    await ref.read(authServiceProvider).setActiveHouseholdId(id);
    state = id;
  }
}

final activeHouseholdIdProvider =
    NotifierProvider<ActiveHouseholdNotifier, String?>(
  ActiveHouseholdNotifier.new,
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

final updateAvailableProvider = StreamProvider<AppUpdateInfo?>((ref) {
  return ref.watch(updateCheckServiceProvider).watchAvailableUpdate();
});
