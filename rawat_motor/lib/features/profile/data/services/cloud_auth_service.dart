import 'dart:async';
import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

enum CloudAuthResult { signedIn, emailConfirmationRequired }

enum CloudIdentityProvider { google, apple }

/// OAuth callback saat ini hanya terdaftar pada Android dan iOS.
bool supportsCloudIdentity(CloudIdentityProvider provider, {String? platform}) {
  final currentPlatform = platform ?? _currentPlatformName();
  return currentPlatform == 'android' || currentPlatform == 'ios';
}

String _currentPlatformName() {
  if (kIsWeb) return 'web';
  return switch (defaultTargetPlatform) {
    TargetPlatform.android => 'android',
    TargetPlatform.iOS => 'ios',
    TargetPlatform.windows => 'windows',
    TargetPlatform.macOS => 'macos',
    TargetPlatform.linux => 'linux',
    TargetPlatform.fuchsia => 'fuchsia',
  };
}

enum IdentityLinkFailure {
  cancelled,
  offline,
  linkedToAnotherAccount,
  sessionExpired,
  unavailable,
  unknown,
}

IdentityLinkFailure classifyIdentityLinkFailure(Object error) {
  if (error is OAuthCancelledException || error is TimeoutException) {
    return IdentityLinkFailure.cancelled;
  }
  if (error is AuthRetryableFetchException ||
      error.runtimeType.toString() == 'SocketException') {
    return IdentityLinkFailure.offline;
  }
  if (error is AuthSessionMissingException ||
      (error is AuthException &&
          (error.statusCode == '401' ||
              error.code == 'session_not_found' ||
              error.message.toLowerCase().contains('session expired')))) {
    return IdentityLinkFailure.sessionExpired;
  }
  if (error is UnsupportedError || error is UnimplementedError) {
    return IdentityLinkFailure.unavailable;
  }
  if (error is AuthException) {
    final details = '${error.code ?? ''} ${error.message}'.toLowerCase();
    if (details.contains('user_cancelled') ||
        details.contains('user canceled') ||
        details.contains('user cancelled') ||
        details.contains('access_denied')) {
      return IdentityLinkFailure.cancelled;
    }
    if (details.contains('identity_already_exists') ||
        details.contains('already linked') ||
        details.contains('already associated') ||
        details.contains('identity is already linked')) {
      return IdentityLinkFailure.linkedToAnotherAccount;
    }
    if (details.contains('network') ||
        details.contains('fetch') ||
        details.contains('socket')) {
      return IdentityLinkFailure.offline;
    }
  }
  return IdentityLinkFailure.unknown;
}

String? identityLinkFailureMessage(
  Object error, {
  required CloudIdentityProvider provider,
}) {
  final name = provider == CloudIdentityProvider.google ? 'Google' : 'Apple';
  final failure = classifyIdentityLinkFailure(error);
  if (failure == IdentityLinkFailure.cancelled) return null;
  return switch (failure) {
    IdentityLinkFailure.offline =>
      'Gagal menghubungkan $name. Periksa koneksi internet kamu lalu coba lagi.',
    IdentityLinkFailure.linkedToAnotherAccount =>
      '$name sudah terhubung ke akun Rawatin lain. Masuk ke akun tersebut atau gunakan akun $name yang berbeda.',
    IdentityLinkFailure.sessionExpired =>
      'Sesi akun Rawatin kamu sudah berakhir. Masuk ulang lalu coba hubungkan $name.',
    IdentityLinkFailure.unavailable => '$name belum tersedia di perangkat ini.',
    IdentityLinkFailure.unknown =>
      'Gagal menghubungkan $name. Coba lagi sebentar.',
    IdentityLinkFailure.cancelled => null,
  };
}

String? socialSignInFailureMessage(
  Object error, {
  required CloudIdentityProvider provider,
}) {
  final linkMessage = identityLinkFailureMessage(error, provider: provider);
  if (linkMessage == null) return null;
  if (classifyIdentityLinkFailure(error) == IdentityLinkFailure.offline) {
    final name = provider == CloudIdentityProvider.google ? 'Google' : 'Apple';
    return 'Gagal masuk dengan $name. Periksa koneksi internet kamu lalu coba lagi.';
  }
  if (classifyIdentityLinkFailure(error) == IdentityLinkFailure.unknown) {
    final name = provider == CloudIdentityProvider.google ? 'Google' : 'Apple';
    return 'Gagal masuk dengan $name. Coba lagi sebentar.';
  }
  return linkMessage;
}

class OAuthCancelledException implements Exception {
  const OAuthCancelledException();
}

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

  void logIdentityLinkFailure(Object error) {
    developer.log(
      'OAuth identity action failed (${error.runtimeType}).',
      name: 'rawatin.auth',
    );
  }

  bool hasProvider(CloudIdentityProvider provider) =>
      _client.auth.currentUser?.identities?.any(
        (identity) => identity.provider == provider.name,
      ) ??
      false;

  UserIdentity? identityFor(CloudIdentityProvider provider) => _client
      .auth
      .currentUser
      ?.identities
      ?.where((identity) => identity.provider == provider.name)
      .firstOrNull;

  String? identityEmail(CloudIdentityProvider provider) =>
      identityFor(provider)?.identityData?['email'] as String?;

  bool get isEmailVerified =>
      _client.auth.currentUser?.emailConfirmedAt != null;

  String? get displayName {
    final metadata = _client.auth.currentUser?.userMetadata;
    final value = metadata?['display_name'] ?? metadata?['full_name'];
    return value is String && value.trim().isNotEmpty ? value.trim() : null;
  }

  Future<void> updateDisplayName(String name) async {
    await _client.auth.updateUser(
      UserAttributes(data: {'display_name': name.trim()}),
    );
  }

  int get signInMethodCount {
    final user = _client.auth.currentUser;
    if (user == null) return 0;
    final identities = user.identities ?? const <UserIdentity>[];
    final methods = <String>{
      ...identities.map((identity) => identity.provider),
      if (identities.isEmpty && user.email != null && user.email!.isNotEmpty)
        'email',
    };
    return methods.length;
  }

  bool get hasEmailPasswordIdentity {
    final identities = _client.auth.currentUser?.identities;
    return identities == null ||
        identities.isEmpty ||
        identities.any((identity) => identity.provider == 'email');
  }

  Future<void> unlinkProvider(CloudIdentityProvider provider) async {
    if (signInMethodCount <= 1) {
      throw StateError('Cara masuk terakhir tidak dapat diputuskan.');
    }
    final identity = identityFor(provider);
    if (identity == null) return;
    await _client.auth.unlinkIdentity(identity);
  }

  Future<void> changePassword(String password) =>
      _client.auth.updateUser(UserAttributes(password: password));

  Future<void> reauthenticateWithPassword(String password) async {
    final email = currentUserEmail;
    if (email == null || email.isEmpty) {
      throw const AuthException('Email login tidak tersedia.');
    }
    await _client.auth.signInWithPassword(email: email, password: password);
  }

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
