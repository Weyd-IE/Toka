# Toka

A lightweight Android family chore board and shared household calendar built with Flutter and Firebase, designed with a hand-drawn notebook and sticky-note aesthetic.

Personal project · 2026 · Solo · In progress

<p align="center">
  <img src="docs/media/chore-board.jpg" alt="Toka sticky-note chore board showing a multi-round chore with rubber-ink priority stamp" width="260" />
  &nbsp;&nbsp;
  <img src="docs/media/dashboard-empty.jpg" alt="Toka daily progress dashboard and empty state" width="260" />
</p>

## Problem and purpose

Coordinating recurring household chores, fair task rotation, and shared family events across phones usually requires heavyweight apps or individual email accounts for every family member (including kids). Toka solves this with an invite-code household model, anonymous sign-in, real-time Firestore sync, and persistent local reminders that keep everyone on the same page without account friction.

**What it does**
- **Sticky-note chore board:** Daily, weekly, monthly, and rotating chores with multi-round tracking (e.g. breakfast/lunch/dinner dishes), completion criteria checklists, timed windows, and rubber-ink priority stamps.
- **Role-based household management:** Admins create or manage groups, invite members via 6-character codes, promote/remove members, configure optional points and privilege-gate rules, and safely delete groups.
- **Shared family calendar:** Month and upcoming agenda views with recurring and multi-day events, visibility controls (`Group`, `Selected`, `Private`), and per-member RSVP attendance.
- **Reminders & rollover:** Persistent Android notifications for pending chores and upcoming/ongoing events, scheduled deadline alerts, and periodic WorkManager rollover sweeps.

## Tech stack

| Area | Technology | Notes |
|---|---|---|
| Language | Dart `^3.14.2` | Flutter Android app |
| UI toolkit | Flutter (Material 3 + custom Canvas painters) | Sketch-notebook theme (`Caveat`, `PatrickHand`, `Nunito`) |
| State & DI | `flutter_riverpod` `^3.5.0` | Reactive Firestore streams and provider scoping |
| Backend & Auth | Firebase Auth `^7.1.0`, Cloud Firestore `^7.2.0` | Anonymous auth, real-time sync, 20 MB offline cache cap |
| Background & Alerts | `flutter_local_notifications` `^23.0.4`, `workmanager` `^0.10.10`, `timezone` `^0.11.2` | Exact/inexact alarms and 2-hour background sync |
| Local persistence | `shared_preferences` `^2.5.6` | Active household ID restoration on startup |
| Target platform | Android (`minSdk` Flutter default / `24`, `compileSdk 37`) | ABI-split R8-minified release APKs (~20 MB `arm64-v8a`) |

## Architecture overview

```mermaid
flowchart LR
  UI[Screens & Sketch Widgets] --> Providers[Riverpod Providers]
  Providers --> Logic[Recurrence & Calendar Logic]
  Providers --> Services[Auth / Household / Task / Calendar Services]
  Services --> Firestore[(Cloud Firestore + 20 MB Cache)]
  Providers --> Notifs[NotificationService]
  WorkManager[BackgroundSyncService] --> Services
  WorkManager --> Notifs
```

- **Screens & Sketch Widgets (`lib/screens/`, `lib/widgets/`, `lib/theme/`):** Tabbed `HomeShell` with lazy-mounted Calendar and Family tabs, custom-painted ruled paper, sticky-note cards, wavy strikethroughs, and rubber-ink stamps.
- **Providers (`lib/providers/`):** Riverpod providers coordinating preloaded startup state, Firestore streams, admin-flag selection to avoid listener churn, and one-time update checks.
- **Domain logic (`lib/logic/`):** Pure Dart engines for chore recurrence/rotation rollover (`RecurrenceEngine`) and recurring/multi-day calendar expansion (`CalendarLogic`).
- **Services (`lib/services/`):** Encapsulated Firestore CRUD/transactions (`HouseholdService`, `TaskService`, `CalendarService`), anonymous authentication (`AuthService`), local notifications (`NotificationService`), and WorkManager background sync (`BackgroundSyncService`).
- **Security rules (`firestore.rules`, `rules-tests/`):** Server-enforced membership, admin permissions, invite-code validation, and transactional group deletion locks.

**Key flow: completing a chore**
1. A member taps a chore checkbox or round chip on `MyChoresScreen`.
2. `TaskService.completeTask` commits an atomic Firestore `WriteBatch` updating the task status/rounds and appending an `activityLogs` entry.
3. Active Firestore listeners push the update to all household devices in real time, updating progress counters and re-syncing local notifications.

**Folder map**
```text
lib/           Application source (models, logic, services, providers, screens, widgets, theme)
assets/        Bundled fonts (Caveat, PatrickHand, Nunito) and in-app logo
android/       Android Gradle config, manifest, ProGuard/R8 rules, and launcher mipmaps
test/          Flutter unit and widget tests (using fake_cloud_firestore)
rules-tests/   Firebase Emulator Firestore Security Rules test suite
docs/media/    App screenshots used in documentation
```

## Getting started

### Prerequisites
- Flutter SDK (with Dart `^3.14.2`)
- Android Studio / Android SDK (JDK 17)
- A Firebase project with **Anonymous Authentication** and **Cloud Firestore** enabled

### Install
```bash
flutter pub get
```

### Configure
Follow [FIREBASE_SETUP.md](FIREBASE_SETUP.md) to connect your Firebase project:
1. Download `google-services.json` from Firebase Console and place it at `android/app/google-services.json` (git-ignored).
2. Deploy `firestore.rules` and `firestore.indexes.json` to your Firebase project.

### Run
```bash
flutter run
```

### Test
```bash
flutter test
```

### Build or package
Build R8-minified, ABI-split release APKs (the `arm64-v8a` APK is ~20 MB and covers most modern Android phones):
```bash
flutter build apk --release --split-per-abi --obfuscate --split-debug-info=build/app/outputs/symbols
```
Outputs are written to `build/app/outputs/flutter-apk/`.

## Permissions and privacy

Toka requests Android permissions only for core scheduling and notification features:
- `INTERNET`: Firebase Authentication and Cloud Firestore sync.
- `POST_NOTIFICATIONS` & `SCHEDULE_EXACT_ALARM`: Chore deadline reminders, persistent daily checklists, and calendar alerts.
- `RECEIVE_BOOT_COMPLETED` & `WAKE_LOCK`: Re-registering scheduled reminders after device reboot and running periodic WorkManager rollover sync.

No email address, phone number, or personal profile data is required; households are scoped to random 24-character IDs and 6-character invite codes.

## Key design decisions and trade-offs

**Anonymous Firebase Auth + invite-code households.** Users join a family group with just a display name and 6-character code, without creating accounts.
*Why:* Keeps onboarding fast for family members and kids who do not have email accounts.
*Trade-off:* Uninstalling the app wipes the local anonymous UID and leaves the old member entry behind; optional Google Sign-In linking is the planned upgrade path.

**Client-side rollover transactions + WorkManager sync.** Overdue checks and recurring chore rollovers run via idempotent Firestore transactions on app open and in a 2-hour WorkManager job.
*Why:* Avoids requiring paid Cloud Functions / Blaze billing for a small family app.
*Trade-off:* Rollovers happen when any household device opens or runs background sync rather than at exact midnight on a server.

**Lazy-mounted tabs & ABI-split R8 release builds.** `HomeShell` defers mounting the Calendar and Family tabs until first visit, defers WorkManager and timezone initialization past the first frame, and ships ABI-split R8-shrunk APKs.
*Why:* Cuts cold startup time from >6s (debug) to ~2.0s (release), memory from ~490 MB to ~115 MB PSS, and APK size from ~55 MB universal to ~20.4 MB `arm64-v8a`.
*Trade-off:* Requires distributing architecture-specific APKs (or a Play Store `.aab`) instead of a single universal binary.

## What I'd improve with more time

- **Optional Google Sign-In account linking:** Let admins and parents link a Google account (with a `users/{uid}` household pointer) so reinstalling or switching phones restores their exact UID and role without leaving ghost members.
- **iOS support:** Add `ios/` platform scaffolding, `GoogleService-Info.plist`, and Darwin notification/background-fetch configuration for mixed Android/iOS households.
- **In-app APK downloader:** Turn the `appConfig/latest` update banner into a direct download/install flow rather than displaying the release URL.
- **End-to-end integration tests:** Add `integration_test` coverage against the Firebase Emulator Suite for full create/join/complete/delete flows.

## License

[MIT License](LICENSE)

## Acknowledgements

- Fonts: [Caveat](https://fonts.google.com/specimen/Caveat), [Patrick Hand](https://fonts.google.com/specimen/Patrick+Hand), and [Nunito](https://fonts.google.com/specimen/Nunito) via Google Fonts.
- Built with [Flutter](https://flutter.dev/), [Riverpod](https://riverpod.dev/), and [Firebase](https://firebase.google.com/).

Weyd-IE · [https://github.com/Weyd-IE](https://github.com/Weyd-IE)
