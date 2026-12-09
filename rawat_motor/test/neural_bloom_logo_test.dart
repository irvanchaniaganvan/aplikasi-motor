import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rawatin/core/widgets/neural_bloom_logo.dart';

void main() {
  group('NeuralBloomLogo', () {
    testWidgets('renders in badge mode with scalable vector painter', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: Center(child: NeuralBloomLogo(size: 56))),
        ),
      );

      expect(find.byType(NeuralBloomLogo), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(NeuralBloomLogo),
          matching: find.byType(CustomPaint),
        ),
        findsOneWidget,
      );
      expect(tester.getSize(find.byType(NeuralBloomLogo)), const Size(56, 56));
      expect(tester.takeException(), isNull);
    });

    testWidgets('supports standalone and glow-free variants', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Center(
              child: NeuralBloomLogo(
                size: 36,
                showBadge: false,
                enableGlow: false,
              ),
            ),
          ),
        ),
      );

      expect(tester.getSize(find.byType(NeuralBloomLogo)), const Size(36, 36));
      expect(tester.takeException(), isNull);
    });

    testWidgets('supports a custom badge color and semantic label', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Center(child: NeuralBloomLogo(badgeColor: Color(0xFF202020))),
          ),
        ),
      );

      expect(find.bySemanticsLabel('Asisten Rawatin'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
