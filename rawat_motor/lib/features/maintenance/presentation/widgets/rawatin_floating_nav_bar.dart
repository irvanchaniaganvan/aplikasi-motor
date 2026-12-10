import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import 'app_shell.dart' show AppSection;

/// Bottom navigation khusus layar kecil dengan ikon vektor yang digambar sendiri.
class RawatinFloatingNavBar extends StatelessWidget {
  const RawatinFloatingNavBar({
    required this.selected,
    required this.onSelect,
    super.key,
  });

  final AppSection selected;
  final ValueChanged<AppSection> onSelect;

  static const _background = Color(0xFF1B1D22);
  static const _border = Color(0xFF2E3138);
  static const _inactive = Color(0xFF9CA3AF);
  static const _orange = Color(0xFFFF5A1F);

  @override
  Widget build(BuildContext context) {
    final availableWidth = MediaQuery.sizeOf(context).width - 24;
    final barWidth = math.min(400.0, availableWidth);
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(12, 0, 12, 16),
      child: Align(
        alignment: Alignment.bottomCenter,
        heightFactor: 1,
        child: Container(
          width: barWidth,
          height: 68,
          padding: const EdgeInsets.all(5),
          decoration: BoxDecoration(
            color: _background,
            borderRadius: BorderRadius.circular(36),
            border: Border.all(color: _border),
            boxShadow: const [
              BoxShadow(
                color: Color(0x26000000),
                blurRadius: 16,
                offset: Offset(0, 5),
              ),
            ],
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final slotWidth = constraints.maxWidth / AppSection.values.length;
              // Font aktif sedikit lebih kecil di layar sempit supaya label
              // panjang seperti "Perawatan" tidak terhimpit kapsul.
              final activeFontSize = slotWidth < 82 ? 10.0 : 11.0;
              final activeLabelStyle = TextStyle(
                fontSize: activeFontSize,
                fontWeight: FontWeight.w700,
                fontFamily: bodyFontFamily,
              );
              final labelPainter = TextPainter(
                text: TextSpan(text: selected.label, style: activeLabelStyle),
                textDirection: Directionality.of(context),
                textScaler: MediaQuery.textScalerOf(context),
                maxLines: 1,
              )..layout(maxWidth: slotWidth * 1.5);
              // Lebar kapsul mengikuti isi aktif: ikon + jarak + label +
              // padding lega. Dibatasi ruang slot terdekat ke tepi bar
              // (plus 4 dp ke area padding) agar tidak keluar bar.
              final desiredPillWidth = 24 + 6 + labelPainter.width + 32;
              final edgeRoom = math.min(
                selected.index * slotWidth,
                (AppSection.values.length - 1 - selected.index) * slotWidth,
              );
              final maxPillWidth = math.min(
                slotWidth + 20,
                slotWidth + edgeRoom * 2 + 8,
              );
              final pillWidth = desiredPillWidth
                  .clamp(76.0, math.max(76.0, maxPillWidth))
                  .toDouble();
              final pillLeft =
                  slotWidth * selected.index + (slotWidth - pillWidth) / 2;

              return Stack(
                children: [
                  AnimatedPositioned(
                    duration: const Duration(milliseconds: 420),
                    curve: Curves.easeInOutCubic,
                    left: pillLeft,
                    top: 8,
                    bottom: 8,
                    width: pillWidth,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: _orange,
                        borderRadius: BorderRadius.circular(999),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x33FF5A1F),
                            blurRadius: 6,
                            offset: Offset(0, 2),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      for (final section in AppSection.values)
                        Expanded(child: _item(section, activeFontSize)),
                    ],
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _item(AppSection section, double activeFontSize) {
    final active = section == selected;
    return Semantics(
      button: true,
      selected: active,
      label: section.label,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(30),
        child: InkWell(
          borderRadius: BorderRadius.circular(30),
          splashColor: const Color(0x26FFFFFF),
          highlightColor: Colors.transparent,
          onTap: () => onSelect(section),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 260),
              reverseDuration: const Duration(milliseconds: 220),
              switchInCurve: Curves.easeInOutCubic,
              switchOutCurve: Curves.easeInOutCubic,
              transitionBuilder: (child, animation) => FadeTransition(
                opacity: animation,
                child: ScaleTransition(
                  scale: Tween<double>(begin: .97, end: 1).animate(animation),
                  child: child,
                ),
              ),
              child: active
                  ? Row(
                      key: const ValueKey('active'),
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        _AnimatedNavIcon(section: section, active: true),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            section.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: activeFontSize,
                              height: 1.1,
                              fontWeight: FontWeight.w700,
                              fontFamily: bodyFontFamily,
                            ),
                          ),
                        ),
                      ],
                    )
                  : Column(
                      key: const ValueKey('inactive'),
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _AnimatedNavIcon(section: section, active: false),
                        const SizedBox(height: 1),
                        Text(
                          section.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: _inactive,
                            fontSize: 10,
                            height: 1.1,
                            fontWeight: FontWeight.w500,
                            fontFamily: bodyFontFamily,
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Ikon nav dengan bentuk dan ukuran yang selalu sama.
///
/// Hanya warnanya yang bertransisi mengikuti pill aktif: di atas latar
/// hitam ikonnya abu-abu dengan aksen oranye, di atas pill oranye ikonnya
/// putih solid sepenuhnya supaya tidak ada aksen yang melebur dengan
/// background kapsul.
class _AnimatedNavIcon extends StatefulWidget {
  const _AnimatedNavIcon({required this.section, required this.active});

  final AppSection section;
  final bool active;

  @override
  State<_AnimatedNavIcon> createState() => _AnimatedNavIconState();
}

class _AnimatedNavIconState extends State<_AnimatedNavIcon>
    with SingleTickerProviderStateMixin {
  static const _inactiveBase = Color(0xFF9CA3AF);
  static const _activeBase = Color(0xFFFFFFFF);
  static const _inactiveAccent = Color(0xFFFF5A1F);
  static const _activeAccent = Color(0xFFFFFFFF);
  static const _inactiveHole = Color(0xFF1B1D22);
  static const _activeHole = Color(0xFFFF5A1F);

  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  );

  late Color _fromBase;
  late Color _toBase;
  late Color _fromAccent;
  late Color _toAccent;
  late Color _fromHole;
  late Color _toHole;

  double get _t => Curves.easeInOutCubic.transform(_controller.value);

  Color _current(Color from, Color to) => Color.lerp(from, to, _t)!;

  @override
  void initState() {
    super.initState();
    _fromBase = _toBase = widget.active ? _activeBase : _inactiveBase;
    _fromAccent = _toAccent = widget.active ? _activeAccent : _inactiveAccent;
    _fromHole = _toHole = widget.active ? _activeHole : _inactiveHole;
  }

  @override
  void didUpdateWidget(covariant _AnimatedNavIcon oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active == widget.active) return;
    _fromBase = _current(_fromBase, _toBase);
    _toBase = widget.active ? _activeBase : _inactiveBase;
    _fromAccent = _current(_fromAccent, _toAccent);
    _toAccent = widget.active ? _activeAccent : _inactiveAccent;
    _fromHole = _current(_fromHole, _toHole);
    _toHole = widget.active ? _activeHole : _inactiveHole;
    _controller.forward(from: 0);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) => SizedBox(
        width: 24,
        height: 24,
        child: CustomPaint(
          painter: _NavIconPainter(
            section: widget.section,
            color: _current(_fromBase, _toBase),
            accent: _current(_fromAccent, _toAccent),
            hole: _current(_fromHole, _toHole),
          ),
        ),
      ),
    );
  }
}

class _NavIconPainter extends CustomPainter {
  const _NavIconPainter({
    required this.section,
    required this.color,
    required this.accent,
    required this.hole,
  });

  final AppSection section;
  final Color color;
  final Color accent;
  final Color hole;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 32, size.height / 32);
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.1
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final fill = Paint()..style = PaintingStyle.fill;
    switch (section) {
      case AppSection.home:
        _home(canvas, stroke);
      case AppSection.care:
        _wrench(canvas, stroke);
      case AppSection.history:
        _history(canvas, stroke, fill);
      case AppSection.trips:
        _trip(canvas, stroke, fill);
    }
    canvas.restore();
  }

  void _home(Canvas canvas, Paint base) {
    base.color = color;
    final path = Path()
      ..moveTo(4, 15)
      ..lineTo(15, 5)
      ..lineTo(27, 15)
      ..moveTo(7, 14)
      ..lineTo(7, 27)
      ..lineTo(24, 27)
      ..lineTo(24, 18);
    canvas.drawPath(path, base);
    base.color = accent;
    canvas.drawLine(const Offset(15, 5), const Offset(27, 15), base);
  }

  void _wrench(Canvas canvas, Paint base) {
    base.color = color;
    final shaft = Path()
      ..moveTo(8, 25)
      ..lineTo(21, 12);
    canvas.drawPath(shaft, base);
    canvas.drawCircle(const Offset(6.5, 26.5), 2.2, base);
    final head = Path()
      ..moveTo(21, 12)
      ..cubicTo(17, 8, 19, 3, 23, 2)
      ..lineTo(22, 7)
      ..lineTo(25, 10)
      ..lineTo(30, 8)
      ..cubicTo(29, 13, 24, 16, 21, 12);
    canvas.drawPath(head, base);
    base.color = accent;
    canvas.drawLine(const Offset(22, 7), const Offset(25, 10), base);
    canvas.drawLine(const Offset(25, 10), const Offset(30, 8), base);
  }

  void _history(Canvas canvas, Paint base, Paint fill) {
    // Dial simetris terhadap sumbu vertikal (pusat 16,16): busur putus di
    // kiri bawah, 7 titik penanda sejajar dari kiri bawah mengelilingi
    // atas ke kanan bawah, jarum aksen ke kanan atas.
    base.color = color;
    final arc = Path()
      ..addArc(
        const Rect.fromLTWH(4, 4, 24, 24),
        math.pi * .95,
        math.pi * 1.65,
      );
    canvas.drawPath(arc, base);
    for (var i = 0; i < 7; i++) {
      final angle = math.pi * (.9 + i * .2);
      final center = Offset(16 + math.cos(angle) * 9, 16 + math.sin(angle) * 9);
      fill.color = color;
      canvas.drawCircle(center, 0.8, fill);
    }
    base.color = accent;
    canvas.drawLine(const Offset(16, 16), const Offset(21, 11), base);
    fill.color = accent;
    canvas.drawCircle(const Offset(16, 16), 1.7, fill);
    base.color = color;
    canvas.drawCircle(const Offset(16, 25), 3.6, base);
    canvas.drawLine(const Offset(16, 25), const Offset(16, 22.9), base);
    canvas.drawLine(const Offset(16, 25), const Offset(17.5, 25.9), base);
  }

  void _trip(Canvas canvas, Paint base, Paint fill) {
    // Jalur S simetris rotasi 180 derajat terhadap pusat (16,16): node
    // awal di kiri bawah dan node akhir di kanan atas sama jauhnya.
    base.color = color;
    final path = Path()
      ..moveTo(8, 24)
      ..lineTo(20, 24)
      ..cubicTo(26, 24, 26, 16, 20, 16)
      ..lineTo(12, 16)
      ..cubicTo(6, 16, 6, 8, 12, 8)
      ..lineTo(24, 8);
    canvas.drawPath(path, base);
    fill.color = accent;
    canvas.drawCircle(const Offset(8, 24), 3, fill);
    canvas.drawCircle(const Offset(24, 8), 3, fill);
    fill.color = hole;
    canvas.drawCircle(const Offset(8, 24), 1.2, fill);
    canvas.drawCircle(const Offset(24, 8), 1.2, fill);
  }

  @override
  bool shouldRepaint(covariant _NavIconPainter oldDelegate) =>
      oldDelegate.section != section ||
      oldDelegate.color != color ||
      oldDelegate.accent != accent ||
      oldDelegate.hole != hole;
}
