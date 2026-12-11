import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'providers/app_providers.dart';
import 'screens/home_shell.dart';
import 'screens/onboarding_screen.dart';
import 'services/background_sync_service.dart';
import 'theme/toka_theme.dart';
import 'widgets/toka_widgets.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  String? firebaseInitError;
  String? preloadedHouseholdId;
  var preloadedHouseholdReady = false;

  // Run Firebase init and SharedPreferences lookup concurrently so the saved
  // household ID is already available on the first frame.
  final prefsFuture = SharedPreferences.getInstance()
      .then((prefs) => prefs.getString('active_household_id'))
      .catchError((_) => null);

  final firebaseFuture = Firebase.initializeApp().then((_) {
    // Cap Firestore offline cache to 20 MB so local storage never bloats.
    FirebaseFirestore.instance.settings = const Settings(
      persistenceEnabled: true,
      cacheSizeBytes: 20 * 1024 * 1024,
    );
  }).catchError((Object e) {
    firebaseInitError = e.toString();
  });

  final results = await Future.wait<Object?>([prefsFuture, firebaseFuture]);
  preloadedHouseholdId = results[0] as String?;
  preloadedHouseholdReady = true;

  runApp(
    ProviderScope(
      overrides: [
        preloadedHouseholdIdProvider.overrideWithValue(preloadedHouseholdId),
        preloadedHouseholdReadyProvider
            .overrideWithValue(preloadedHouseholdReady),
      ],
      child: HouseholdChoresApp(firebaseInitError: firebaseInitError),
    ),
  );

  // Defer WorkManager initialization until after the first UI frame renders.
  if (firebaseInitError == null) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(
        BackgroundSyncService.initializeAndSchedule().catchError((_) {}),
      );
    });
  }
}

class HouseholdChoresApp extends ConsumerWidget {
  final String? firebaseInitError;

  const HouseholdChoresApp({super.key, this.firebaseInitError});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp(
      title: 'Toka',
      debugShowCheckedModeBanner: false,
      theme: TokaTheme.light(),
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
    if (!ref.read(activeHouseholdLoadedProvider)) {
      Future.microtask(
        () => ref.read(activeHouseholdIdProvider.notifier).loadSaved(),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final uidAsync = ref.watch(currentUidProvider);
    final loaded = ref.watch(activeHouseholdLoadedProvider);
    final householdId = ref.watch(activeHouseholdIdProvider);

    return uidAsync.when(
      loading: () => const _SplashLoadingScreen(),
      error: (err, _) => Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const TokaLogo(size: 64),
                const SizedBox(height: 16),
                Text(
                  'Could not sign in',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                Text(
                  '$err',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: () => ref.invalidate(currentUidProvider),
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Try Again'),
                ),
              ],
            ),
          ),
        ),
      ),
      data: (uid) {
        if (!loaded) {
          return const _SplashLoadingScreen();
        }
        if (householdId == null || householdId.isEmpty) {
          return const OnboardingScreen();
        }
        // Key by householdId so switching/recreating a group always mounts a
        // clean HomeShell without stale state from a previous household.
        return HomeShell(
          key: ValueKey(householdId),
          myUid: uid,
        );
      },
    );
  }
}

class _SplashLoadingScreen extends StatelessWidget {
  const _SplashLoadingScreen();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const TokaLogo(size: 72),
            const SizedBox(height: 18),
            Text(
              'Toka',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 16),
            const SizedBox(
              width: 26,
              height: 26,
              child: CircularProgressIndicator(strokeWidth: 2.8),
            ),
          ],
        ),
      ),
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
                const TokaLogo(size: 64),
                const SizedBox(height: 16),
                Text(
                  'Firebase Configuration Needed',
                  style: Theme.of(context).textTheme.titleLarge,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                const Text(
                  'Add android/app/google-services.json from your Firebase '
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
