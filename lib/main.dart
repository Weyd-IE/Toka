import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'providers/app_providers.dart';
import 'screens/home_shell.dart';
import 'screens/onboarding_screen.dart';
import 'services/background_sync_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  String? firebaseInitError;
  try {
    await Firebase.initializeApp();
    await BackgroundSyncService.initializeAndSchedule();
  } catch (e) {
    firebaseInitError = e.toString();
  }

  runApp(
    ProviderScope(
      child: HouseholdChoresApp(firebaseInitError: firebaseInitError),
    ),
  );
}

class HouseholdChoresApp extends ConsumerWidget {
  final String? firebaseInitError;

  const HouseholdChoresApp({super.key, this.firebaseInitError});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp(
      title: 'Household Chores',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorSchemeSeed: Colors.teal,
        useMaterial3: true,
      ),
      home: firebaseInitError != null
          ? _FirebaseSetupNeededScreen(error: firebaseInitError!)
          : const _RootGate(),
    );
  }
}

class _RootGate extends ConsumerStatefulWidget {
  const _RootGate();

  @override
  ConsumerState<_RootGate> createState() => _RootGateState();
}

class _RootGateState extends ConsumerState<_RootGate> {
  @override
  void initState() {
    super.initState();
    Future.microtask(
      () => ref.read(activeHouseholdIdProvider.notifier).loadSaved(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final uidAsync = ref.watch(currentUidProvider);
    final householdId = ref.watch(activeHouseholdIdProvider);

    return uidAsync.when(
      loading: () => const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      ),
      error: (err, _) => Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text('Auth error: $err'),
          ),
        ),
      ),
      data: (uid) {
        if (householdId == null || householdId.isEmpty) {
          return const OnboardingScreen();
        }
        return HomeShell(myUid: uid);
      },
    );
  }
}

class _FirebaseSetupNeededScreen extends StatelessWidget {
  final String error;

  const _FirebaseSetupNeededScreen({required this.error});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.cloud_off, size: 56),
                const SizedBox(height: 16),
                Text(
                  'Firebase Configuration Needed',
                  style: Theme.of(context).textTheme.titleLarge,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                const Text(
                  'Add android/app/google-services.json from your Firebase Spark '
                  'project (see FIREBASE_SETUP.md) and rebuild.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                Text(
                  error,
                  style: Theme.of(context).textTheme.bodySmall,
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
