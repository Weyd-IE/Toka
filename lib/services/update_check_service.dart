import 'package:cloud_firestore/cloud_firestore.dart';

class AppUpdateInfo {
  final int versionCode;
  final String versionName;
  final String apkUrl;

  const AppUpdateInfo({
    required this.versionCode,
    required this.versionName,
    required this.apkUrl,
  });
}

class UpdateCheckService {
  static const int currentVersionCode = 1;

  final FirebaseFirestore _db;

  UpdateCheckService({FirebaseFirestore? db})
      : _db = db ?? FirebaseFirestore.instance;

  /// One-time check for a newer APK release (avoids keeping a permanent
  /// real-time Firestore listener open for static app version metadata).
  Future<AppUpdateInfo?> checkAvailableUpdate() async {
    try {
      final snap = await _db.collection('appConfig').doc('latest').get();
      if (!snap.exists || snap.data() == null) return null;
      final data = snap.data()!;
      final remoteCode = (data['versionCode'] as num?)?.toInt() ?? 0;
      if (remoteCode <= currentVersionCode) return null;
      return AppUpdateInfo(
        versionCode: remoteCode,
        versionName: (data['versionName'] as String?) ?? '$remoteCode',
        apkUrl: (data['apkUrl'] as String?) ?? '',
      );
    } catch (_) {
      return null;
    }
  }
}
