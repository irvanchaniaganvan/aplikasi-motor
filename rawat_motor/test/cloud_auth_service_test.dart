import 'package:flutter_test/flutter_test.dart';
import 'package:rawatin/features/profile/data/services/cloud_auth_service.dart';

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

  test('pesan pemulihan tidak membocorkan detail auth internal', () {
    expect(
      cloudAuthErrorMessage(Exception('internal test error')),
      'Tidak dapat terhubung. Coba lagi.',
    );
  });
}
