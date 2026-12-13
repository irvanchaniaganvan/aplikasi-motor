import 'package:supabase_flutter/supabase_flutter.dart';

enum CloudAuthResult { signedIn, emailConfirmationRequired }

class CloudAuthService {
  CloudAuthService(this._client);

  final SupabaseClient _client;

  Future<CloudAuthResult> submit({
    required bool createAccount,
    required String email,
    required String password,
  }) async {
    if (createAccount) {
      final response = await _client.auth.signUp(
        email: normalizeCloudEmail(email),
        password: password,
      );
      if (response.session == null) {
        return CloudAuthResult.emailConfirmationRequired;
      }
      return CloudAuthResult.signedIn;
    }

    await _client.auth.signInWithPassword(
      email: normalizeCloudEmail(email),
      password: password,
    );
    return CloudAuthResult.signedIn;
  }

  Future<void> signOut() => _client.auth.signOut();

  Future<void> requestPasswordReset(String email) =>
      _client.auth.resetPasswordForEmail(normalizeCloudEmail(email));

  Future<void> completePasswordReset({
    required String email,
    required String token,
    required String newPassword,
  }) async {
    await _client.auth.verifyOTP(
      email: normalizeCloudEmail(email),
      token: token.trim(),
      type: OtpType.recovery,
    );
    await _client.auth.updateUser(UserAttributes(password: newPassword));
  }

  String? get currentUserId => _client.auth.currentUser?.id;
  String? get currentUserEmail => _client.auth.currentUser?.email;
}

String normalizeCloudEmail(String email) => email.trim().toLowerCase();

String cloudAuthErrorMessage(Object error) {
  if (error is! AuthException) return 'Tidak dapat terhubung. Coba lagi.';
  final message = error.message.toLowerCase();
  if (message.contains('invalid login credentials')) {
    return 'Email atau kata sandi salah.';
  }
  if (message.contains('email not confirmed')) {
    return 'Konfirmasi email kamu dulu, lalu coba masuk kembali.';
  }
  if (message.contains('already registered') ||
      message.contains('user already registered')) {
    return 'Email ini sudah terdaftar. Pilih Masuk.';
  }
  if (message.contains('password should be at least')) {
    return 'Kata sandi terlalu pendek. Gunakan minimal 6 karakter.';
  }
  if (message.contains('rate limit') || message.contains('email rate limit')) {
    return 'Terlalu banyak percobaan. Coba lagi beberapa saat nanti.';
  }
  return 'Autentikasi gagal. Periksa email, kata sandi, dan koneksi internet.';
}
