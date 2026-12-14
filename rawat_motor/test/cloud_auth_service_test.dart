import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:rawatin/features/profile/data/services/cloud_auth_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test('email cloud dinormalisasi sebelum autentikasi', () {
    expect(
      normalizeCloudEmail('  IrVan.Example@Gmail.com  '),
      'irvan.example@gmail.com',
    );
  });

  test('OAuth menyediakan provider Google, Apple, dan callback aplikasi', () {
    expect(CloudIdentityProvider.values, hasLength(2));
    expect(CloudAuthService.redirectUrl, 'io.rawatin.app://login-callback');
  });

  test('OAuth platform yang belum punya callback tidak didukung', () {
    for (final platform in ['windows', 'web', 'linux', 'macos']) {
      expect(
        supportsCloudIdentity(CloudIdentityProvider.google, platform: platform),
        isFalse,
      );
      expect(
        supportsCloudIdentity(CloudIdentityProvider.apple, platform: platform),
        isFalse,
      );
    }
    for (final platform in ['android', 'ios']) {
      expect(
        supportsCloudIdentity(CloudIdentityProvider.google, platform: platform),
        isTrue,
      );
      expect(
        supportsCloudIdentity(CloudIdentityProvider.apple, platform: platform),
        isTrue,
      );
    }
  });

  test('pemetaan kegagalan linking tidak mencampur login email/password', () {
    expect(
      identityLinkFailureMessage(
        const OAuthCancelledException(),
        provider: CloudIdentityProvider.google,
      ),
      isNull,
    );
    expect(
      identityLinkFailureMessage(
        AuthRetryableFetchException(),
        provider: CloudIdentityProvider.google,
      ),
      contains('Periksa koneksi internet kamu'),
    );
    expect(
      identityLinkFailureMessage(
        const AuthApiException(
          'Identity already linked',
          code: 'identity_already_exists',
        ),
        provider: CloudIdentityProvider.apple,
      ),
      contains('Apple sudah terhubung'),
    );
    expect(
      identityLinkFailureMessage(
        AuthSessionMissingException(),
        provider: CloudIdentityProvider.google,
      ),
      contains('Masuk ulang'),
    );
    expect(
      identityLinkFailureMessage(
        UnsupportedError('not supported'),
        provider: CloudIdentityProvider.google,
      ),
      contains('Google belum tersedia'),
    );
    expect(
      identityLinkFailureMessage(
        StateError('unknown'),
        provider: CloudIdentityProvider.google,
      ),
      contains('Gagal menghubungkan Google'),
    );
  });

  test('timeout alur login dibatalkan tanpa pesan generik', () {
    expect(
      classifyIdentityLinkFailure(TimeoutException('OAuth flow timeout')),
      IdentityLinkFailure.cancelled,
    );
    expect(
      identityLinkFailureMessage(
        TimeoutException('OAuth flow timeout'),
        provider: CloudIdentityProvider.google,
      ),
      isNull,
    );
  });

  test('pesan pemulihan tidak membocorkan detail auth internal', () {
    expect(
      cloudAuthErrorMessage(Exception('internal test error')),
      'Tidak dapat terhubung. Coba lagi.',
    );
  });
}
