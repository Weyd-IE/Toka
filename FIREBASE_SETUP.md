# Firebase & Android Release Setup Guide ($0 Spark Free Tier)

This app runs completely on Firebase's **Spark (Free) Plan** with no Cloud Functions or paid billing required.

## 1. Create the Firebase Project
1. Go to the [Firebase Console](https://console.firebase.google.com/) and create a new project (keep **Spark Plan**).
2. In **Authentication -> Sign-in method**, enable **Anonymous**.
3. In **Firestore Database**, create a database in **Production mode** in your nearest region.
4. Go to **Firestore Database -> Rules**, paste the contents of `firestore.rules`, and click **Publish**.

## 2. Connect the Android App (`google-services.json`)
1. In Firebase Console -> **Project Settings -> Your apps**, click **Add app -> Android**.
2. Enter Android package name: `com.household.household_chores`
3. Download `google-services.json` and place it at:
   `android/app/google-services.json`
4. *(Recommended)* Run `flutterfire configure` (if using FlutterFire CLI) or update `lib/firebase_options.dart` with your project's API key / App ID / Project ID from `google-services.json`.

## 3. Optional: Sideloaded Update Banner (`appConfig/latest`)
To notify family devices when you build a newer APK:
1. In Firestore, create collection `appConfig` -> document `latest`.
2. Add fields:
   - `versionCode` (number): e.g. `2`
   - `versionName` (string): e.g. `"1.1.0"`
   - `apkUrl` (string): direct link to your shared `.apk` (Google Drive / GitHub Release)

## 4. Release Signing Keystore (CRITICAL — Back This Up!)
Because this app uses **Firebase Anonymous Auth**, uninstalling the app clears a device's UID and removes them from the household. **Always sign updates with the same keystore** so family members can update in-place without uninstalling:

```powershell
keytool -genkey -v -keystore android/app/upload-keystore.jks -keyalg RSA -keysize 2048 -validity 10000 -alias household
```

Keep `upload-keystore.jks` and its passwords backed up safely outside your build machine!
