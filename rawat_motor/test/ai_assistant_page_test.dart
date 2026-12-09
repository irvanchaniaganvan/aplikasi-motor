import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:rawatin/features/maintenance/data/services/ai_consent_storage.dart';
import 'package:rawatin/features/maintenance/domain/entities/maintenance_motor_catalog.dart';
import 'package:rawatin/features/maintenance/domain/services/ai_service.dart';
import 'package:rawatin/features/maintenance/presentation/content/motor_care_content.dart';
import 'package:rawatin/features/maintenance/presentation/pages/ai_assistant_page.dart';
import 'package:rawatin/features/maintenance/domain/entities/oil_specification.dart';
import 'package:rawatin/features/maintenance/presentation/widgets/ai_orb.dart';

class _FakeConsentStorage implements AiConsentStorage {
  _FakeConsentStorage({this.hasConsentValue = true});

  final bool hasConsentValue;
  bool? lastSetConsent;

  @override
  Future<bool> hasConsent() async => hasConsentValue;

  @override
  Future<void> setConsent(bool consent) async {
    lastSetConsent = consent;
  }

  @override
  Future<String> getOrCreateInstallId() async => 'test-install-id';
}

class _CountingAiService implements AiService {
  _CountingAiService({this.response, this.exception, this.failures = 0});

  final AiOilResponse? response;
  final AiServiceException? exception;
  int failures;
  int callCount = 0;

  @override
  Future<AiOilResponse> askOilGuide(AiOilRequest request) async {
    callCount++;
    if (failures > 0) {
      failures--;
      throw const AiServiceException(
        code: 'server_error',
        message: 'Server AI mengalami gangguan (Status: 500).',
      );
    }
    if (exception != null) {
      throw exception!;
    }
    return response ?? const AiOilResponse(answer: 'Jawaban dari AI uji.');
  }
}

Widget _buildPage({
  AiService? aiService,
  AiConsentStorage? consentStorage,
  MaintenanceMotor? motor,
  OilSpecification? specification,
}) {
  return MaterialApp(
    home: AiAssistantPage(
      motor: motor,
      initialOilSpecification: specification,
      aiService: aiService,
      consentStorage: consentStorage,
    ),
  );
}

void main() {
  // ─── 1. Tampilan awal ─────────────────────────────────────────────────────

  group('AiAssistantPage – tampilan awal', () {
    testWidgets('menampilkan header asisten AI', (tester) async {
      await tester.pumpWidget(_buildPage(aiService: _CountingAiService()));
      await tester.pumpAndSettle();

      // Branding tetap di kartu intro; judul utama berada di AppBar.
      expect(find.text('PitMate'), findsOneWidget);
      expect(find.text('Asisten AI Rawatin'), findsOneWidget);
      expect(find.textContaining('Menjawab untuk:'), findsOneWidget);
    });

    testWidgets('menampilkan chip pertanyaan contoh', (tester) async {
      await tester.pumpWidget(_buildPage(aiService: _CountingAiService()));
      await tester.pumpAndSettle();

      expect(find.byType(ActionChip), findsWidgets);
      expect(find.text(MotorCareContent.sampleQuestions.first), findsOneWidget);
    });

    testWidgets('menampilkan intro pertanyaan saat belum ada chat', (
      tester,
    ) async {
      await tester.pumpWidget(_buildPage(aiService: _CountingAiService()));
      await tester.pumpAndSettle();

      expect(
        find.text(
          'Halo, aku PitMate, asisten AI Rawatin. Tanya apa saja soal perawatan motormu.',
        ),
        findsOneWidget,
      );
    });

    testWidgets(
      'spesifikasi terverifikasi menampilkan JASO tunggal dan koma desimal',
      (tester) async {
        await tester.pumpWidget(
          _buildPage(
            aiService: _CountingAiService(),
            motor: const MaintenanceMotor(
              id: 'test',
              name: 'Motor Test',
              transmission: 'matic',
              cooling: 'udara',
              parts: [],
              oilSpec: OilSpecification(
                sae: '10W-40',
                jaso: 'JASO MB',
                volume: '0.8 L',
                verified: true,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('MB'), findsOneWidget);
        expect(find.text('0,8 L'), findsOneWidget);
        expect(find.text('JASO MB'), findsNothing);
        expect(find.text('Terverifikasi'), findsOneWidget);
      },
    );

    testWidgets('spesifikasi belum verified tidak menampilkan angka', (
      tester,
    ) async {
      await tester.pumpWidget(
        _buildPage(
          aiService: _CountingAiService(),
          specification: const OilSpecification(
            sae: '10W-40',
            jaso: 'MB',
            volume: '0.8 L',
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Cek buku manual motor kamu untuk spesifikasi yang tepat.'),
        findsOneWidget,
      );
      expect(find.text('10W-40'), findsNothing);
      expect(find.text('0,8 L'), findsNothing);
    });

    testWidgets('disclaimer tetap satu baris setelah ada jawaban', (
      tester,
    ) async {
      await tester.pumpWidget(
        _buildPage(
          aiService: _CountingAiService(
            response: const AiOilResponse(
              answer: 'Jawaban tanpa angka.',
              refused: false,
            ),
          ),
          consentStorage: _FakeConsentStorage(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(MotorCareContent.sampleQuestions.first).last);
      await tester.pumpAndSettle();
      expect(find.text(MotorCareContent.disclaimer), findsOneWidget);
    });

    testWidgets('chip hilang saat pengguna mulai mengetik', (tester) async {
      await tester.pumpWidget(_buildPage(aiService: _CountingAiService()));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Oli apa');
      await tester.pumpAndSettle();
      expect(find.byType(ActionChip), findsNothing);
    });

    testWidgets('penghitung hanya tampil mulai 400 karakter', (tester) async {
      await tester.pumpWidget(_buildPage(aiService: _CountingAiService()));
      await tester.pumpAndSettle();
      expect(find.textContaining('Sisa '), findsNothing);
      await tester.enterText(find.byType(TextField), 'a' * 400);
      await tester.pumpAndSettle();
      expect(find.text('Sisa 100 karakter'), findsOneWidget);
    });

    testWidgets('layout tetap terbaca pada 360 dp dan skala teks 200%', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(2)),
          child: _buildPage(aiService: _CountingAiService()),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(TextField), findsOneWidget);
      expect(find.byType(AiOrb), findsOneWidget);
      expect(
        find.bySemanticsLabel('PitMate, asisten AI Rawatin'),
        findsWidgets,
      );
    });
  });

  // ─── 2. Alur pertanyaan ───────────────────────────────────────────────────

  group('AiAssistantPage – alur pertanyaan', () {
    testWidgets('tanpa persetujuan AI tidak dipanggil dan dialog muncul', (
      tester,
    ) async {
      final service = _CountingAiService();
      final consent = _FakeConsentStorage(hasConsentValue: false);

      await tester.pumpWidget(
        _buildPage(aiService: service, consentStorage: consent),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text(MotorCareContent.sampleQuestions.first).last);
      await tester.pumpAndSettle();

      // Dialog persetujuan muncul; AI belum dipanggil.
      expect(find.text('Setuju & Tanya'), findsOneWidget);
      expect(service.callCount, 0);

      await tester.tap(find.text('Setuju & Tanya'));
      await tester.pumpAndSettle();

      expect(service.callCount, 1);
      expect(find.text(MotorCareContent.sampleQuestions.first), findsOneWidget);
    });

    testWidgets('setelah persetujuan menjawab pertanyaan', (tester) async {
      final service = _CountingAiService(
        response: const AiOilResponse(
          answer: 'Ini jawaban uji dari AI.',
          refused: false,
        ),
      );

      await tester.pumpWidget(
        _buildPage(aiService: service, consentStorage: _FakeConsentStorage()),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text(MotorCareContent.sampleQuestions.first).last);
      await tester.pumpAndSettle();

      expect(service.callCount, 1);
      expect(find.byType(RichText), findsWidgets);
      expect(find.text(MotorCareContent.sampleQuestions.first), findsOneWidget);
      expect(
        find.text('Ada yang ingin kamu tanyakan soal perawatan motor?'),
        findsNothing,
      );
    });
  });

  // ─── 3. Kondisi error dan konfigurasi ─────────────────────────────────────

  group('AiAssistantPage – kondisi error dan konfigurasi', () {
    testWidgets('pesan error menampilkan tombol Coba lagi', (tester) async {
      final service = _CountingAiService(
        exception: const AiServiceException(
          code: 'rate_limited',
          message: 'Terlalu banyak pertanyaan dari perangkat ini. Silakan coba lagi nanti.',
        ),
      );

      await tester.pumpWidget(
        _buildPage(aiService: service, consentStorage: _FakeConsentStorage()),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text(MotorCareContent.sampleQuestions.first).last);
      await tester.pumpAndSettle();

      expect(
        find.text(
          'Terlalu banyak pertanyaan dari perangkat ini. Silakan coba lagi nanti.',
        ),
        findsOneWidget,
      );
      expect(find.text('Coba lagi'), findsOneWidget);
    });

    testWidgets('coba lagi tidak menggandakan pesan pertanyaan', (
      tester,
    ) async {
      final question = MotorCareContent.sampleQuestions.first;
      final service = _CountingAiService(failures: 1);

      await tester.pumpWidget(
        _buildPage(aiService: service, consentStorage: _FakeConsentStorage()),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text(question).last);
      await tester.pumpAndSettle();
      expect(find.text(question), findsOneWidget);

      await tester.tap(find.text('Coba lagi'));
      await tester.pumpAndSettle();

      expect(service.callCount, 2);
      expect(find.text(question), findsOneWidget);
      expect(find.byType(RichText), findsWidgets);
    });

    testWidgets('AI belum dikonfigurasi menampilkan state kosong', (
      tester,
    ) async {
      final service = _CountingAiService(
        exception: const AiServiceException(
          code: 'ai_unconfigured',
          message: 'Layanan AI belum dikonfigurasi.',
        ),
      );

      await tester.pumpWidget(
        _buildPage(aiService: service, consentStorage: _FakeConsentStorage()),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text(MotorCareContent.sampleQuestions.first).last);
      await tester.pumpAndSettle();

      expect(
        find.text('Asisten AI Rawatin belum dikonfigurasi.'),
        findsOneWidget,
      );
      expect(find.byTooltip('Kirim pertanyaan'), findsNothing);
    });
  });
}
