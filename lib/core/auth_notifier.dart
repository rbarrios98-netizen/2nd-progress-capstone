import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../services/auth_service.dart';
import 'providers.dart';

class AuthState {
  final bool loading;
  final bool authenticated;
  final String? uid;
  final String? role;
  final String? username;
  final String? message;

  const AuthState({
    this.loading = false,
    this.authenticated = false,
    this.uid,
    this.role,
    this.username,
    this.message,
  });

  AuthState copyWith({
    bool? loading,
    bool? authenticated,
    String? uid,
    String? role,
    String? username,
    String? message,
  }) {
    return AuthState(
      loading: loading ?? this.loading,
      authenticated: authenticated ?? this.authenticated,
      uid: uid ?? this.uid,
      role: role ?? this.role,
      username: username ?? this.username,
      message: message ?? this.message,
    );
  }

  factory AuthState.initial() => const AuthState();
}

class AuthNotifier extends StateNotifier<AuthState> {
  final AuthService _auth;

  AuthNotifier(this._auth) : super(AuthState.initial()) {
    _init();
  }

  Future<void> _init() async {
    state = state.copyWith(loading: true);
    final isAuth = await _auth.isAuthenticated();
    if (isAuth) {
      final uid = _auth.getCurrentUserId();
      final role = await _auth.getRole();
      final username = await _auth.getUsername();
      state = state.copyWith(
        loading: false,
        authenticated: true,
        uid: uid,
        role: role,
        username: username,
      );
    } else {
      state = state.copyWith(loading: false, authenticated: false);
    }
  }

  Future<String?> login(String email, String password) async {
    state = state.copyWith(loading: true, message: null);
    final res = await _auth.login(email, password);
    if (res == null) {
      final uid = _auth.getCurrentUserId();
      final role = await _auth.getRole();
      final username = await _auth.getUsername();
      state = state.copyWith(
        loading: false,
        authenticated: true,
        uid: uid,
        role: role,
        username: username,
      );
      return null;
    }
    state = state.copyWith(loading: false, authenticated: false, message: res);
    return res;
  }

  Future<bool> register(Map<String, dynamic> userData, String password) async {
    state = state.copyWith(loading: true, message: null);
    final ok = await _auth.register(userData, password);
    state = state.copyWith(loading: false);
    return ok;
  }

  Future<void> logout() async {
    state = state.copyWith(loading: true);
    await _auth.logout();
    state = AuthState.initial();
  }

  Future<void> refresh() async {
    final uid = _auth.getCurrentUserId();
    final role = await _auth.getRole();
    final username = await _auth.getUsername();
    state = state.copyWith(uid: uid, role: role, username: username);
  }
}

final authNotifierProvider = StateNotifierProvider<AuthNotifier, AuthState>((
  ref,
) {
  final svc = ref.read(authServiceProvider);
  return AuthNotifier(svc);
});
