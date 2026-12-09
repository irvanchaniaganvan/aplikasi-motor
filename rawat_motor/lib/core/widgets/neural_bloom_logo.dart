import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Logo AI Neural Bloom berbasis vektor, dapat dipakai ulang di seluruh UI.
class NeuralBloomLogo extends StatelessWidget {
  const NeuralBloomLogo({
    super.key,
    this.size = 40,
    this.showBadge = true,
    this.badgeColor = const Color(0xFF121624),
    this.enableGlow = true,
  });

  final double size;
  final bool showBadge;
  final Color badgeColor;
  final bool enableGlow;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Asisten Rawatin',
    image: true,
    child: SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: _NeuralBloomPainter(
          showBadge: showBadge,
          badgeColor: badgeColor,
          enableGlow: enableGlow,
        ),
      ),
    ),
  );
}

class _NeuralBloomPainter extends CustomPainter {
  const _NeuralBloomPainter({
    required this.showBadge,
    required this.badgeColor,
    required this.enableGlow,
  });

  final bool showBadge;
  final Color badgeColor;
  final bool enableGlow;

  static const _borderColor = Color(0xFF262C40);
  static const _violet = Color(0xFF7E6CEB);
  static const _mauve = Color(0xFFC687A8);
  static const _peach = Color(0xFFF5AA88);
  static const _sparkColor = Color(0xFFF4A588);

  @override
  void paint(Canvas canvas, Size size) {
    final dimension = size.shortestSide;
    if (dimension <= 0) return;

    final center = Offset(size.width / 2, size.height / 2);
    final radius = dimension / 2;
    if (showBadge) {
      canvas.drawCircle(center, radius, Paint()..color = badgeColor);
      canvas.drawCircle(
        center,
        radius - dimension * .012,
        Paint()
          ..color = _borderColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = dimension * .018,
      );
    }

    // Simbol dijaga di dalam 82% radius agar memiliki ruang napas di badge.
    final symbolScale = dimension * (showBadge ? .82 : .96) / 22;
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.scale(symbolScale);

    final gradient = const LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [_violet, _mauve, _peach],
      stops: [0, .5, 1],
    ).createShader(const Rect.fromLTRB(-24, -24, 24, 24));

    final loops = _buildLoops();
    final strokeWidth = dimension * .04 / symbolScale;
    final linePaint = Paint()
      ..shader = gradient
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    if (enableGlow) {
      final glowPaint = Paint()
        ..shader = gradient
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth * 1.4
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = Colors.white.withValues(alpha: .3)
        ..maskFilter = ui.MaskFilter.blur(
          ui.BlurStyle.normal,
          dimension * .022 / symbolScale,
        );
      for (final path in loops) {
        canvas.drawPath(path, glowPaint);
      }
    }

    for (final path in loops) {
      canvas.drawPath(path, linePaint);
    }

    final nodePaint = Paint()..shader = gradient;
    final nodeRadius = dimension * .022 / symbolScale;
    for (final node in const [
      Offset(-15, -15),
      Offset(15, -15),
      Offset(-15, 15),
      Offset(15, 15),
    ]) {
      if (enableGlow) {
        canvas.drawCircle(
          node,
          nodeRadius * 1.8,
          Paint()
            ..color = _mauve.withValues(alpha: .3)
            ..maskFilter = ui.MaskFilter.blur(
              ui.BlurStyle.normal,
              dimension * .022 / symbolScale,
            ),
        );
      }
      canvas.drawCircle(node, nodeRadius, nodePaint);
    }

    canvas.drawPath(
      _buildSparkle(),
      Paint()
        ..color = _sparkColor
        ..style = PaintingStyle.fill,
    );
    canvas.restore();
  }

  List<Path> _buildLoops() => [
    // Empat kelopak utama, simetris terhadap pusat.
    for (var i = 0; i < 4; i++)
      _rotatePath(
        Path()
          ..moveTo(0, -4.6)
          ..cubicTo(-2, -10, -11.5, -10.8, -14.5, -17.5)
          ..cubicTo(-8, -21.5, 1.5, -17.2, 1.8, -8.2),
        i * 3.141592653589793 / 2,
      ),
    // Lengkungan diagonal yang menganyam empat kelopak.
    for (var i = 0; i < 4; i++)
      _rotatePath(
        Path()
          ..moveTo(-3.5, -5.5)
          ..cubicTo(-9.5, -9, -10.5, -15.5, -7.8, -20)
          ..cubicTo(-2, -22.8, 6.2, -18, 7, -11.4),
        3.141592653589793 / 4 + i * 3.141592653589793 / 2,
      ),
  ];

  Path _rotatePath(Path source, double angle) {
    final matrix = Matrix4.identity()..rotateZ(angle);
    return source.transform(matrix.storage);
  }

  Path _buildSparkle() => Path()
    ..moveTo(0, -5.2)
    ..cubicTo(1.1, -1.1, 1.1, -1.1, 5.2, 0)
    ..cubicTo(1.1, 1.1, 1.1, 1.1, 0, 5.2)
    ..cubicTo(-1.1, 1.1, -1.1, 1.1, -5.2, 0)
    ..cubicTo(-1.1, -1.1, -1.1, -1.1, 0, -5.2)
    ..close();

  @override
  bool shouldRepaint(covariant _NeuralBloomPainter oldDelegate) =>
      showBadge != oldDelegate.showBadge ||
      badgeColor != oldDelegate.badgeColor ||
      enableGlow != oldDelegate.enableGlow;
}
