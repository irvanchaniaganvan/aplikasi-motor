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
  static const _slate = Color(0xFF2E3138);
  static const _ivory = Color(0xFFF7F6F1);
  static const _orange = Color(0xFFFF5A1F);
  static const _yellow = Color(0xFFFFC83D);

  @override
  void paint(Canvas canvas, Size size) {
    final unit = size.shortestSide;
    final center = Offset(size.width / 2, size.height / 2);
    canvas.drawCircle(center, unit / 2, Paint()..color = _background);

    canvas.save();
    canvas.clipPath(
      Path()..addOval(Rect.fromCircle(center: center, radius: unit / 2)),
    );
    canvas.translate(center.dx, center.dy);
    canvas.scale(unit / 40);

    // Garis laju di belakang helm, aksen khas maskot balap Turbo-Gear.
    _stroke(canvas, _orange, 1.45, (path) {
      path
        ..moveTo(-16, -7)
        ..lineTo(-10, -7)
        ..moveTo(-17, -4)
        ..lineTo(-11, -4)
        ..moveTo(-16, -1)
        ..lineTo(-11, -1);
    });

    // Cangkang helm: dome lebar, dagu meruncing lembut, ivory.
    final helmet = Path()
      ..moveTo(-10.5, 3)
      ..lineTo(-10.5, -1.5)
      ..quadraticBezierTo(-10.5, -11, 0, -11)
      ..quadraticBezierTo(10, -11, 11, -3)
      ..lineTo(10, 5)
      ..quadraticBezierTo(9, 10, 3, 11)
      ..lineTo(-4, 10)
      ..quadraticBezierTo(-10, 9, -10.5, 3)
      ..close();
    canvas.drawPath(helmet, Paint()..color = _ivory);

    // Racing stripe di atas helm, miring seperti silkscreen referensi.
    _stroke(canvas, _orange, 2.1, (path) {
      path
        ..moveTo(-2, -10)
        ..lineTo(-5, -5.5)
        ..moveTo(2, -10.3)
        ..lineTo(-1, -5.5);
    });

    // Antena kecil di puncak kanan, glow digambarkan flat tanpa blur.
    _stroke(canvas, _slate, 1.15, (path) {
      path
        ..moveTo(7, -9)
        ..lineTo(9, -13)
        ..moveTo(11.5, -15)
        ..lineTo(13, -16)
        ..moveTo(13.4, -12.8)
        ..lineTo(15, -12.8)
        ..moveTo(9.8, -16)
        ..lineTo(9.2, -17.3);
    });
    canvas.drawCircle(const Offset(10, -14.5), 1.75, Paint()..color = _yellow);

    // Roda besar di sisi kiri, seperti helm yang berpadu bot roda.
    canvas.drawCircle(const Offset(-9, 5), 5.1, Paint()..color = _slate);
    canvas.drawCircle(
      const Offset(-9, 5),
      3.8,
      Paint()
        ..color = _ivory
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
    canvas.drawCircle(const Offset(-9, 5), 1.15, Paint()..color = _orange);
    _stroke(canvas, _ivory, .9, (path) {
      path
        ..moveTo(-9, 1.7)
        ..lineTo(-9, 8.3)
        ..moveTo(-12.3, 5)
        ..lineTo(-5.7, 5)
        ..moveTo(-11.3, 2.7)
        ..lineTo(-6.7, 7.3)
        ..moveTo(-11.3, 7.3)
        ..lineTo(-6.7, 2.7);
    });

    // Visor gelap lebar dengan mata ceria dan senyum amber.
    _roundRect(canvas, const Rect.fromLTRB(-6, -2.5, 9, 6), 3.6, _background);
    _stroke(canvas, _yellow, 1.25, (path) {
      path
        // Mata ekspresif berbentuk chevron.
        ..moveTo(-3.8, -.2)
        ..lineTo(-2.3, .8)
        ..lineTo(-3.8, 1.8)
        ..moveTo(6.8, -.2)
        ..lineTo(5.3, .8)
        ..lineTo(6.8, 1.8)
        // Senyum kecil di tengah visor.
        ..moveTo(.2, 2.6)
        ..quadraticBezierTo(1.6, 4, 3.1, 2.6);
    });
    _stroke(canvas, _orange, .9, (path) {
      // Tiga aksen pipi memberi ekspresi tanpa memenuhi visor.
      path
        ..moveTo(-4.2, 3.2)
        ..lineTo(-3.8, 3.8)
        ..moveTo(-2.9, 3.4)
        ..lineTo(-2.5, 4)
        ..moveTo(6, 3.2)
        ..lineTo(6.4, 3.8)
        ..moveTo(4.7, 3.4)
        ..lineTo(5.1, 4);
    });

    // Panel dagu kecil menegaskan bentuk helm, bukan kepala robot kapsul.
    _stroke(canvas, _slate, .8, (path) {
      path
        ..moveTo(-2, 8.8)
        ..quadraticBezierTo(1, 7.6, 5, 8.7);
    });

    canvas.restore();
    canvas.drawCircle(
      center,
      unit / 2 - .8,
      Paint()
        ..color = _yellow
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6 * unit / 40,
    );
  }

  void _roundRect(Canvas canvas, Rect rect, double radius, Color color) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(radius)),
      Paint()..color = color,
    );
  }

  void _stroke(
    Canvas canvas,
    Color color,
    double width,
    void Function(Path path) draw,
  ) {
    final path = Path();
    draw(path);
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(covariant _AssistantAvatarPainter oldDelegate) => false;
}
