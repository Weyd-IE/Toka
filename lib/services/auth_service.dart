import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AuthService {
  static const _householdPrefKey = 'active_household_id';

  final FirebaseAuth _auth;

  AuthService({FirebaseAuth? auth}) : _auth = auth ?? FirebaseAuth.instance;

  User? get currentUser => _auth.currentUser;

  Stream<User?> authStateChanges() => _auth.authStateChanges();

  Future<User> ensureSignedIn() async {
    final existing = _auth.currentUser;
    if (existing != null) return existing;
    final cred = await _auth.signInAnonymously();
    return cred.user!;
  }

  Future<String?> getActiveHouseholdId() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_householdPrefKey);
  }

  Future<void> setActiveHouseholdId(String? householdId) async {
    final prefs = await SharedPreferences.getInstance();
    if (householdId == null || householdId.isEmpty) {
      await prefs.remove(_householdPrefKey);
    } else {
      await prefs.setString(_householdPrefKey, householdId);
    }
  }
}
