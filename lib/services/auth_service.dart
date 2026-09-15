import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AuthService {
  final SupabaseClient supabase = Supabase.instance.client;

  // =========================================================
  // ADMIN
  // =========================================================

  static const String adminEmail = 'magangdinaskebudayaan@gmail.com';

  // =========================================================
  // REDIRECT URL
  // =========================================================

  static const String mobileAuthRedirect = 'katalogdisbud://login-callback/';

  static const String mobileResetRedirect = 'katalogdisbud://reset-password/';

  // =========================================================
  // LOGIN EMAIL + PASSWORD
  // =========================================================

  Future<AuthResponse> login({
    required String email,
    required String password,
  }) async {
    final cleanEmail = email.trim();

    if (cleanEmail.isEmpty) {
      throw const AuthException('Email wajib diisi.');
    }

    if (password.isEmpty) {
      throw const AuthException('Password wajib diisi.');
    }

    return await supabase.auth.signInWithPassword(
      email: cleanEmail,
      password: password,
    );
  }

  // =========================================================
  // REGISTER
  // =========================================================

  Future<AuthResponse> register({
    required String email,
    required String password,
    String? nama,
  }) async {
    final cleanEmail = email.trim();
    final cleanNama = nama?.trim() ?? '';

    if (cleanEmail.isEmpty) {
      throw const AuthException('Email wajib diisi.');
    }

    if (password.length < 6) {
      throw const AuthException('Password minimal 6 karakter.');
    }

    return await supabase.auth.signUp(
      email: cleanEmail,
      password: password,
      data: {'nama': cleanNama},
      emailRedirectTo: kIsWeb ? null : mobileAuthRedirect,
    );
  }

  // =========================================================
  // LOGIN GOOGLE
  // =========================================================

  Future<bool> loginWithGoogle() async {
    final redirectUrl = kIsWeb ? null : mobileAuthRedirect;

    return await supabase.auth.signInWithOAuth(
      OAuthProvider.google,
      redirectTo: redirectUrl,
      authScreenLaunchMode: kIsWeb
          ? LaunchMode.platformDefault
          : LaunchMode.externalApplication,
    );
  }

  // =========================================================
  // LUPA PASSWORD
  // =========================================================

  Future<void> sendPasswordResetEmail({required String email}) async {
    final cleanEmail = email.trim();

    if (cleanEmail.isEmpty) {
      throw const AuthException('Email wajib diisi.');
    }

    await supabase.auth.resetPasswordForEmail(
      cleanEmail,
      redirectTo: kIsWeb ? null : mobileResetRedirect,
    );
  }

  // =========================================================
  // UPDATE PASSWORD
  // =========================================================

  Future<UserResponse> updatePassword({required String password}) async {
    if (password.length < 6) {
      throw const AuthException('Password minimal 6 karakter.');
    }

    return await supabase.auth.updateUser(UserAttributes(password: password));
  }

  // =========================================================
  // CEK LOGIN
  // =========================================================

  bool get isLoggedIn {
    return supabase.auth.currentSession != null;
  }

  // =========================================================
  // USER SEKARANG
  // =========================================================

  User? get currentUser {
    return supabase.auth.currentUser;
  }

  // =========================================================
  // CEK APAKAH USER ADMIN
  // =========================================================

  Future<bool> isAdmin() async {
    final user = supabase.auth.currentUser;

    if (user == null) {
      return false;
    }

    final email = user.email?.trim().toLowerCase();

    // ADMIN UTAMA
    if (email == adminEmail.toLowerCase()) {
      return true;
    }

    // CEK ROLE DATABASE
    try {
      final result = await supabase
          .from('user_roles')
          .select('role')
          .eq('user_id', user.id)
          .eq('role', 'admin')
          .maybeSingle();

      return result != null;
    } catch (_) {
      return false;
    }
  }

  // =========================================================
  // LOGOUT
  // =========================================================

  Future<void> logout() async {
    await supabase.auth.signOut();
  }
}
