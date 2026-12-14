import 'package:flutter_test/flutter_test.dart';
import 'package:rawatin/features/maintenance/data/services/ai_service_factory.dart';
import 'package:rawatin/features/maintenance/domain/services/ai_service.dart';

void main() {
  group('AiServiceFactory', () {
    test('does not return a fake answer when backend is not configured', () {
      expect(AiServiceFactory.backendUrl, isEmpty);

      final service = AiServiceFactory.createDefault();
      final request = AiOilRequest(
        installId: 'test-install',
        question: 'Oli apa yang cocok?',
        motor: const AiMotorContext(id: 'motor-1', name: 'Motor'),
        reference: 'Referensi perawatan',
      );

      expect(
        () => service.askOilGuide(request),
        throwsA(
          isA<AiServiceException>().having(
            (error) => error.code,
            'code',
            'ai_unconfigured',
          ),
        ),
      );
    });
  });
}
