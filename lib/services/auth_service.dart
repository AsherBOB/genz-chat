import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/e2ee_service.dart';
import '../models/profile.dart';

class AuthService {
  final _supabase = Supabase.instance.client;
  final _e2ee = E2eeService();

  User? get currentUser => _supabase.auth.currentUser;

  Future<AuthResponse> signUp({
    required String email,
    required String password,
    required String displayName,
  }) async {
    final res = await _supabase.auth.signUp(
      email: email,
      password: password,
      data: {'display_name': displayName},
    );
    if (res.user != null) {
      await _e2ee.ensureIdentityKeyRegistered(res.user!.id);
    }
    return res;
  }

  Future<AuthResponse> signIn({
    required String email,
    required String password,
  }) async {
    final res = await _supabase.auth.signInWithPassword(
      email: email,
      password: password,
    );
    if (res.user != null) {
      await _e2ee.ensureIdentityKeyRegistered(res.user!.id);
    }
    return res;
  }

  Future<void> signOut() => _supabase.auth.signOut();

  Future<Profile?> fetchMyProfile() async {
    final user = currentUser;
    if (user == null) return null;
    final data = await _supabase.from('profiles').select().eq('id', user.id).single();
    return Profile.fromJson(data);
  }

  Future<void> updateProfile({
    String? displayName,
    String? username,
    bool? hideReadReceipts,
    String? themeKey,
  }) async {
    final user = currentUser;
    if (user == null) return;
    final patch = <String, dynamic>{};
    if (displayName != null) patch['display_name'] = displayName;
    if (username != null) {
      final valid = RegExp(r'^[a-z0-9_]{3,24}$').hasMatch(username);
      if (!valid) {
        throw ArgumentError('Username must be 3-24 lowercase letters, digits, or underscores');
      }
      patch['username'] = username;
    }
    if (hideReadReceipts != null) patch['hide_read_receipts'] = hideReadReceipts;
    if (themeKey != null) patch['theme_key'] = themeKey;
    await _supabase.from('profiles').update(patch).eq('id', user.id);
  }
}
