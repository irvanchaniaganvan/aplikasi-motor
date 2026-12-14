import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

enum CloudAuthResult { signedIn, emailConfirmationRequired }

enum CloudIdentityProvider { google, apple }

class CloudAuthService {
  CloudAuthService(this._client);

  static const redirectUrl = 'io.rawatin.app://login-callback';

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

  Stream<AuthState> get authStateChanges => _client.auth.onAuthStateChange;

  Future<void> signInWithProvider(CloudIdentityProvider provider) async {
    final authenticated = _waitForAuthEvent(AuthChangeEvent.signedIn);
    final launched = await _client.auth.signInWithOAuth(
      _oauthProvider(provider),
      redirectTo: redirectUrl,
    );
    if (!launched) throw StateError('Browser login tidak dapat dibuka.');
    await authenticated;
  }

  Future<void> linkProvider(CloudIdentityProvider provider) {
    if (_client.auth.currentUser == null) {
      throw StateError('Masuk ke akun Rawatin sebelum menghubungkan provider.');
    }
    return _linkProvider(provider);
  }

  Future<void> _linkProvider(CloudIdentityProvider provider) async {
    final linked = _waitForAuthEvent(AuthChangeEvent.userUpdated);
    final launched = await _client.auth.linkIdentity(
      _oauthProvider(provider),
      redirectTo: redirectUrl,
    );
    if (!launched) throw StateError('Browser login tidak dapat dibuka.');
    await linked;
  }

  Future<void> _waitForAuthEvent(AuthChangeEvent expected) async {
    await _client.auth.onAuthStateChange
        .firstWhere((state) => state.event == expected)
        .timeout(const Duration(minutes: 3));
  }

  bool hasProvider(CloudIdentityProvider provider) =>
      _client.auth.currentUser?.identities?.any(
        (identity) => identity.provider == provider.name,
      ) ??
      false;

  Future<void> requestPasswordReset(String email) =>
      _client.auth.resetPasswordForEmail(normalizeCloudEmail(email));

  Future<void> completePasswordReset({
    required String email,
    required String recoveryLink,
    required String newPassword,
  }) async {
    final uri = Uri.tryParse(recoveryLink.trim());
    if (uri == null) {
      throw const FormatException('Tautan pemulihan tidak valid.');
    }
    if (uri.host == 'localhost' || uri.host == '127.0.0.1') {
      final callbackParameters = <String, String>{
        ...uri.queryParameters,
        ...Uri.splitQueryString(uri.fragment),
      };
      final accessToken = callbackParameters['access_token'];
      final refreshToken = callbackParameters['refresh_token'];
      if (accessToken != null && refreshToken != null) {
        await _client.auth.setSession(refreshToken);
        await _client.auth.updateUser(UserAttributes(password: newPassword));
        await _client.auth.signOut();
        return;
      }
      final tokenHash = callbackParameters['token_hash'];
      if (tokenHash != null) {
        await _client.auth.verifyOTP(
          tokenHash: tokenHash,
          type: OtpType.recovery,
        );
        await _client.auth.updateUser(UserAttributes(password: newPassword));
        await _client.auth.signOut();
        return;
      }
      final error =
          callbackParameters['error_description'] ??
          callbackParameters['error_code'];
      if (error != null) throw FormatException('Tautan reset gagal: $error');
      throw const FormatException(
        'URL localhost tidak memuat token. Salin tautan asli dari email reset.',
      );
    }

    final fragmentParameters = Uri.splitQueryString(uri.fragment);
    final tokenHash =
        uri.queryParameters['token_hash'] ?? fragmentParameters['token_hash'];
    final token = uri.queryParameters['token'] ?? fragmentParameters['token'];
    if (uri.pathSegments.contains('verify') &&
        token != null &&
        token.isNotEmpty &&
        uri.queryParameters['type'] == 'recovery') {
      await _client.auth.verifyOTP(tokenHash: token, type: OtpType.recovery);
    } else if (tokenHash != null && tokenHash.isNotEmpty) {
      await _client.auth.verifyOTP(
        tokenHash: tokenHash,
        type: OtpType.recovery,
      );
    } else if (uri.queryParameters.containsKey('code') ||
        fragmentParameters.containsKey('access_token')) {
      await _client.auth.getSessionFromUrl(uri);
    } else {
      throw const FormatException(
        'Tautan tidak berisi token pemulihan. Salin tautan langsung dari email reset.',
      );
    }
    await _client.auth.updateUser(UserAttributes(password: newPassword));
    await _client.auth.signOut();
  }

  String? get currentUserId => _client.auth.currentUser?.id;
  String? get currentUserEmail => _client.auth.currentUser?.email;
}

OAuthProvider _oauthProvider(CloudIdentityProvider provider) =>
    switch (provider) {
      CloudIdentityProvider.google => OAuthProvider.google,
      CloudIdentityProvider.apple => OAuthProvider.apple,
    };

String normalizeCloudEmail(String email) => email.trim().toLowerCase();

String cloudAuthErrorMessage(Object error) {
  if (error is FormatException) return error.message.toString();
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
