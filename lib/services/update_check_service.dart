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

  Stream<AppUpdateInfo?> watchAvailableUpdate() {
    return _db
        .collection('appConfig')
        .doc('latest')
        .snapshots()
        .map((snap) {
      if (!snap.exists || snap.data() == null) return null;
      final data = snap.data()!;
      final remoteCode = (data['versionCode'] as num?)?.toInt() ?? 0;
      if (remoteCode <= currentVersionCode) return null;
      return AppUpdateInfo(
        versionCode: remoteCode,
        versionName: (data['versionName'] as String?) ?? '$remoteCode',
        apkUrl: (data['apkUrl'] as String?) ?? '',
      );
    }).handleError((_) => null);
  }
}
