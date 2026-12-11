# Keep Flutter plugin classes and models serialized by Gson / WorkManager / notifications
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }

# Keep flutter_local_notifications scheduled notification models & receivers
-keep class com.dexterous.** { *; }
-keep class androidx.work.** { *; }

# Flutter Play Store deferred components are unused in standalone APK builds
-dontwarn com.google.android.play.core.**
