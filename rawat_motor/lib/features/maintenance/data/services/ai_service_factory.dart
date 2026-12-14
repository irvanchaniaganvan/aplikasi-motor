import '../../domain/services/ai_service.dart';
import 'http_ai_service.dart';

abstract final class AiServiceFactory {
  /// URL dasar backend yang bisa diinjeksi saat build via:
  /// `--dart-define=AI_BACKEND_URL=https://my-backend.domain.com`
  static const String backendUrl = String.fromEnvironment(
    'AI_BACKEND_URL',
    defaultValue: '',
  );

  /// Set `--dart-define=AI_FEATURE=off` untuk menyembunyikan bagian AI
  /// sepenuhnya, misalnya saat backend belum siap.
  static const bool featureEnabled = bool.fromEnvironment(
    'AI_FEATURE',
    defaultValue: true,
  );

  /// Membuat instance [AiService] aktif.
  ///
  /// Menampilkan layanan belum dikonfigurasi jika URL backend kosong.
  static AiService createDefault() {
    if (backendUrl.trim().isNotEmpty) {
      return HttpAiService(baseUrl: backendUrl.trim());
    }
    return const _UnconfiguredAiService();
  }
}

class _UnconfiguredAiService implements AiService {
  const _UnconfiguredAiService();

  @override
  Future<AiOilResponse> askOilGuide(AiOilRequest request) async {
    throw const AiServiceException(
      code: 'ai_unconfigured',
      message: 'PitMate belum tersedia karena backend AI belum dikonfigurasi.',
    );
  }
}
