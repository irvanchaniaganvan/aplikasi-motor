import 'package:flutter/material.dart';

/// Identitas vektor AI Rawatin, dibuat tetap tajam pada berbagai ukuran.
class AssistantAvatar extends StatelessWidget {
  const AssistantAvatar({super.key, this.size = 40});

  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Asisten Rawatin',
    image: true,
    child: SizedBox.square(
      dimension: size,
      child: CustomPaint(painter: _AssistantAvatarPainter()),
    ),
  );
}

class _AssistantAvatarPainter extends CustomPainter {
  static const _background = Color(0xFF1B1D22);
  static const _border = Color(0xFF2E3138);
  static const _ivory = Color(0xFFF7F6F1);
  static const _orange = Color(0xFFFF5A1F);
  static const _yellow = Color(0xFFFFC83D);

  @override
  void paint(Canvas canvas, Size size) {
    final unit = size.shortestSide;
    final center = Offset(size.width / 2, size.height / 2);
    canvas.drawCircle(center, unit / 2, Paint()..color = _background);
    canvas.drawCircle(
      center,
      unit / 2 - .5,
      Paint()
        ..color = _border
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );

    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(-.19);

    final scale = unit / 40;
    canvas.scale(scale);

    // Asimetris, 4-point spark dengan ujung tajam sebagai simbol AI.
    final spark = Path()
      ..moveTo(0, -11)
      ..lineTo(2.7, -2.7)
      ..lineTo(11, 0)
      ..lineTo(2.7, 2.7)
      ..lineTo(0, 11)
      ..lineTo(-2.7, 2.7)
      ..lineTo(-11, 0)
      ..lineTo(-2.7, -2.7)
      ..close();
    canvas.drawPath(spark, Paint()..color = _ivory);

    // Bilah racing sekunder yang mengarah ke kanan-bawah.
    final blade = Path()
      ..moveTo(4, 5)
      ..lineTo(12, 8)
      ..lineTo(8.5, 11)
      ..lineTo(1, 8)
      ..close();
    canvas.drawPath(blade, Paint()..color = _orange);

    canvas.drawCircle(const Offset(10, -9), 1.7, Paint()..color = _yellow);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _AssistantAvatarPainter oldDelegate) => false;
}
