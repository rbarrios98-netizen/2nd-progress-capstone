import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AuthService {
  final FirebaseAuth _firebaseAuth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  static const _localAdminEmail = 'admin';
  static const _localAdminPassword = 'admin123';
  static const _localAdminFlagKey = 'local_admin_logged_in';

  Future<String?> login(String email, String password) async {
    // Returns null on success, or an error message string on failure.
    if (email == _localAdminEmail && password == _localAdminPassword) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_localAdminFlagKey, true);
      return null;
    }

    try {
      // Pre-check Firestore `users` doc by email (if present) to avoid
      // attempting a Firebase sign-in for accounts not yet approved.
      try {
        final q = await _firestore
            .collection('users')
            .where('email', isEqualTo: email)
            .limit(1)
            .get();
        if (q.docs.isNotEmpty) {
          final udata = q.docs.first.data();
          final statusRaw = (udata['accountStatus'] ?? '').toString();
          final status = statusRaw.toLowerCase();
          if (status.isNotEmpty && status != 'approved') {
            if (status.contains('pending')) {
              return 'Your account is awaiting administrator approval.';
            } else if (status == 'rejected' || status.contains('reject')) {
              return 'Your account registration has been rejected. Please contact the administrator.';
            } else if (status == 'inactive') {
              return 'Your account has been deactivated.';
            } else {
              return 'Account not approved. Please contact an administrator.';
            }
          }
        }
      } catch (e) {
        // If pre-check fails for any reason, continue with regular sign-in
        print('Pre-check for accountStatus failed: $e');
      }

      final userCredential = await _firebaseAuth.signInWithEmailAndPassword(
        email: email,
        password: password,
      );

      // Enforce accountStatus in Firestore: must be 'Approved'
      final uid = userCredential.user?.uid;
      if (uid != null) {
        final doc = await _firestore.collection('users').doc(uid).get();
        if (doc.exists) {
          final statusRaw = (doc.data()?['accountStatus'] ?? '').toString();
          final status = statusRaw.toLowerCase();
          if (status.isEmpty || status != 'approved') {
            // Sign out local Firebase session for safety
            await _firebaseAuth.signOut();
            if (status.contains('pending')) {
              return 'Your account is awaiting administrator approval.';
            } else if (status == 'rejected' || status.contains('reject')) {
              return 'Your account registration has been rejected. Please contact the administrator.';
            } else if (status == 'inactive') {
              return 'Your account has been deactivated.';
            } else {
              return 'Account not approved. Please contact an administrator.';
            }
          }
        }
      }

      return null;
    } on FirebaseAuthException catch (e) {
      print('Login error: ${e.message}');
      return e.message ?? 'Login failed';
    } catch (e) {
      print('Login unexpected error: $e');
      return 'Login failed';
    }
  }

  Future<bool> _isLocalAdminLoggedIn() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_localAdminFlagKey) ?? false;
  }

  /// Register a new user. `userData` should contain role-specific fields
  /// such as `fullName`, `studentId`, `employeeId`, `course`, `yearLevel`,
  /// `department`, etc. Password is passed separately.
  Future<bool> register(Map<String, dynamic> userData, String password) async {
    try {
      final email = (userData['email'] ?? '') as String;
      final userCredential = await _firebaseAuth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );

      final uid = userCredential.user!.uid;

      final stored = Map<String, dynamic>.from(userData);
      // Ensure required fields
      stored['email'] = email;
      stored['role'] = userData['role'] ?? 'student';
      stored['accountStatus'] = 'Pending Approval';
      stored['createdAt'] = FieldValue.serverTimestamp();

      await _firestore.collection('users').doc(uid).set(stored);
      return true;
    } on FirebaseAuthException catch (e) {
      print('Registration error: ${e.message}');
      return false;
    }
  }

  Future<String?> getEmailForUsername(String username) async {
    try {
      final q = await _firestore
          .collection('users')
          .where('username', isEqualTo: username)
          .limit(1)
          .get();
      if (q.docs.isEmpty) return null;
      return q.docs.first.data()['email'] as String?;
    } catch (e) {
      return null;
    }
  }

  Future<void> logout() async {
    try {
      await _firebaseAuth.signOut();
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_localAdminFlagKey);
      await prefs.clear();
    } catch (e) {
      print('Logout error: $e');
    }
  }

  Future<String?> getToken() async {
    try {
      final firebaseToken = await _firebaseAuth.currentUser?.getIdToken();
      if (firebaseToken != null) return firebaseToken;
      return await _getLocalAdminToken();
    } catch (e) {
      return null;
    }
  }

  Future<String?> _getLocalAdminToken() async {
    return await _isLocalAdminLoggedIn() ? 'local-admin-token' : null;
  }

  Future<String?> getRole() async {
    try {
      if (await _isLocalAdminLoggedIn()) return 'admin';
      final userId = _firebaseAuth.currentUser?.uid;
      if (userId == null) return null;

      final doc = await _firestore.collection('users').doc(userId).get();
      return doc.data()?['role'] as String?;
    } catch (e) {
      return null;
    }
  }

  Future<String?> getUsername() async {
    try {
      if (await _isLocalAdminLoggedIn()) return _localAdminEmail;
      return _firebaseAuth.currentUser?.email;
    } catch (e) {
      return null;
    }
  }

  Future<bool> isAuthenticated() async {
    return _firebaseAuth.currentUser != null || await _isLocalAdminLoggedIn();
  }

  String? getCurrentUserId() {
    return _firebaseAuth.currentUser?.uid;
  }

  User? getCurrentUser() {
    return _firebaseAuth.currentUser;
  }
}
