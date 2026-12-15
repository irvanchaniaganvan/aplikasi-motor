import 'package:flutter_test/flutter_test.dart';
import 'package:rawatin/features/maintenance/domain/entities/ai_personalization.dart';
import 'package:rawatin/features/maintenance/domain/services/ai_service.dart';

void main() {
  test(
    'preferensi default memakai PitMate, gaya santai, dan jawaban ringkas',
    () {
      expect(AiPersonalization.defaults.assistantName, 'PitMate');
      expect(AiPersonalization.defaults.style, AiResponseStyle.casual);
      expect(
        AiPersonalization.defaults.responseLength,
        AiResponseLength.concise,
      );
    },
  );

  test('preferensi terserialisasi sebagai payload terstruktur', () {
    final personalization = AiPersonalization(
      assistantName: 'Sore',
      style: AiResponseStyle.formal,
      responseLength: AiResponseLength.detailed,
    );
    final request = AiOilRequest(
      installId: 'install',
      question: 'Tanya',
      motor: const AiMotorContext(id: 'id', name: 'Motor'),
      reference: 'ref',
      personalization: personalization,
    );

    expect(request.toJson()['personalization'], {
      'assistant_name': 'Sore',
      'style': 'formal',
      'response_length': 'detailed',
    });
    expect(
      AiPersonalization.fromJson(personalization.toJson()).assistantName,
      'Sore',
    );
  });

  test('preferensi rusak atau kosong kembali ke default aman', () {
    expect(
      AiPersonalization.fromJson({'assistant_name': '  '}).assistantName,
      'PitMate',
    );
    expect(
      AiPersonalization.fromJson({'style': 'unknown'}).style,
      AiResponseStyle.casual,
    );
  });
}
