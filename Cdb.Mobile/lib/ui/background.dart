import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import 'palette.dart';

/// Tło aplikacji: ciemne, z jednym miękkim światłem u góry i lekkim rysunkiem z prostych w prawym górnym rogu.
class AmbientBackground extends StatelessWidget {
  const AmbientBackground({super.key});

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(painter: _BackgroundPainter(activePalette.value), size: Size.infinite),
  );
}

class _BackgroundPainter extends CustomPainter {
  const _BackgroundPainter(this.palette);

  final AppPalette palette;

  static const _lines = 16;

  @override
  void paint(Canvas canvas, Size size) {
    final screen = Offset.zero & size;
    canvas
      ..drawRect(screen, Paint()..color = palette.base)
      ..drawRect(
        screen,
        Paint()
          ..shader = ui.Gradient.radial(
            Offset(size.width / 2, size.height * 0.3),
            size.longestSide * 0.6,
            [
              for (final alpha in const [0.22, 0.12, 0.04, 0.0]) palette.strong.withValues(alpha: alpha),
            ],
            const [0, 0.3, 0.65, 1],
          ),
      );

    // Każda prosta łączy oba boki rogu; razem układają się w łuk, choć żadna nie jest krzywa.
    final reach = size.shortestSide * 0.85;
    final pen = Paint()
      ..strokeWidth = 1
      ..shader = ui.Gradient.radial(Offset(size.width, 0), reach, [palette.highlight.withValues(alpha: 0.2), palette.highlight.withValues(alpha: 0.03)]);
    for (var line = 0; line <= _lines; line++) {
      final part = line / _lines;
      canvas.drawLine(Offset(size.width - reach * part, 0), Offset(size.width, reach * (1 - part)), pen);
    }
  }

  @override
  bool shouldRepaint(_BackgroundPainter oldDelegate) => oldDelegate.palette != palette;
}
