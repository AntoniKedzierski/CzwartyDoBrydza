import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/models.dart';
import '../../ui/controls.dart';
import '../../ui/icons.dart';
import '../../ui/packed_rows.dart';
import '../../ui/theme.dart';
import '../../ui/tiles.dart';
import 'systems_controller.dart';

/// System jako karta kolekcjonerska z herbem. Zwinięta pokazuje skrót, rozwinięta (`progress` = 1) dokłada pod nim wszystkie
/// założenia i przewija je pod nieruchomą nazwą. Rozmiar nadaje jej ten, kto ją stawia.
class SystemCard extends StatelessWidget {
  const SystemCard({super.key, required this.progress, required this.scrolled, required this.header, required this.highlight, required this.details});

  final double progress;
  final double scrolled;
  final Widget header;
  final Widget highlight;
  final Widget details;

  /// Jeden odstęp dla całego widoku: opis - otwarcia - przyciski - pasek zakładek.
  static const gap = Space.s5;

  /// Odstęp treści od boków karty i otwarć od siebie nawzajem.
  static const inset = Space.s3;

  /// Nazwa i opis trzymają się dalej od boków niż reszta treści: razem z `inset` 36 px.
  static const textInset = EdgeInsets.symmetric(horizontal: 36 - inset);

  static CrestBorder get _shape => CrestBorder(
    radius: 40,
    bottomRadius: 36,
    crestHeight: 44,
    crestWidth: 210,
    // Krawędź rysuje `_CardLight`; tu zajmuje tylko swoje miejsce.
    side: const BorderSide(color: Colors.transparent, width: 1.5),
  );

  static const gradientStops = [0.0, 0.4, 1.0];

  static List<Color> get gradientColors {
    final top = AppColors.behindText(Color.lerp(AppColors.strong, AppColors.surfaceBase, 0.35)!);
    return [top, Color.lerp(top, AppColors.surfaceBase, 0.55)!, Color.lerp(top, AppColors.surfaceBase, 0.82)!];
  }

  /// Treść rozpływa się u góry, gdy wjeżdża pod nazwę, i u dołu, przy zaokrąglonej krawędzi.
  Shader _fade(Rect bounds) {
    final top = math.min(scrolled, 20) / bounds.height;
    return LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: const [Colors.transparent, Colors.black, Colors.black, Colors.transparent],
      stops: [0, top, 1 - 28 / bounds.height, 1],
    ).createShader(bounds);
  }

  static Future<void> _change(BuildContext context) => showPanelSheet<void>(
    context,
    title: 'TWÓJ SYSTEM',
    builder: (sheetContext) {
      final controller = context.read<SystemsController>();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final system in controller.systems)
            MenuRow(
              icon: AppIcon.layers,
              label: system.name,
              current: system.id == controller.chosen?.id,
              onTap: () {
                Navigator.of(sheetContext).pop();
                controller.choose(system.id);
              },
            ),
        ],
      );
    },
  );

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      DecoratedBox(
        decoration: ShapeDecoration(
          shape: _shape,
          gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: gradientColors, stops: gradientStops),
          shadows: [
            BoxShadow(color: AppColors.strong.withValues(alpha: 0.18), blurRadius: 40, offset: const Offset(0, -4)),
            const BoxShadow(color: Color(0x99000000), blurRadius: 32, offset: Offset(0, 18)),
          ],
        ),
      ),
      CustomPaint(painter: _CardLight(_shape, AppColors.highlight, AppColors.strong)),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: inset),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            header,
            Expanded(
              child: ShaderMask(
                blendMode: BlendMode.dstIn,
                shaderCallback: _fade,
                child: ClipRect(
                  child: OverflowBox(
                    alignment: Alignment.topCenter,
                    minHeight: 0,
                    maxHeight: double.infinity,
                    child: Transform.translate(
                      offset: Offset(0, -scrolled),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          highlight,
                          ExcludeSemantics(
                            excluding: progress < 1,
                            child: Transform.translate(
                              offset: Offset(0, 32 * (1 - progress)),
                              child: Opacity(opacity: const Interval(0.25, 0.9).transform(progress), child: details),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      Positioned.fill(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final center = _shape.shoulderCenter(constraints.maxWidth);
            return Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  left: center.dx - RoundButton.size / 2,
                  top: center.dy - RoundButton.size / 2,
                  child: RoundButton(label: 'Zmień system', icon: AppIcon.swap, onPressed: () => _change(context)),
                ),
              ],
            );
          },
        ),
      ),
    ],
  );
}

/// Światło pada z góry, zza herbu: rozjaśnia garb od środka i gaśnie na krawędzi, im niżej, tym mocniej.
class _CardLight extends CustomPainter {
  const _CardLight(this.shape, this.edge, this.light);

  final ShapeBorder shape;
  final Color edge;
  final Color light;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final outline = shape.getOuterPath(rect.deflate(0.75));
    final crest = Offset(size.width / 2, SystemHeader.emblemCentre);
    Shader fade(double radius, List<(Color, double)> colors) =>
        RadialGradient(colors: [for (final (color, alpha) in colors) color.withValues(alpha: alpha)])
            .createShader(Rect.fromCircle(center: crest, radius: radius));

    canvas
      ..save()
      ..clipPath(outline)
      ..drawRect(rect, Paint()..shader = fade(130, [(light, 0.3), (light, 0.1), (light, 0)]))
      ..restore()
      ..drawPath(
        outline,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..shader = fade(size.width, [(edge, 0.7), (edge, 0.35), (edge, 0.14)]),
      );
  }

  @override
  bool shouldRepaint(_CardLight oldDelegate) => oldDelegate.shape != shape || oldDelegate.edge != edge || oldDelegate.light != light;
}

/// Herb i nazwa.
class SystemHeader extends StatelessWidget {
  const SystemHeader(this.system, {super.key});

  final SystemDigest system;

  static const _emblem = 64.0;

  /// Wysokość środka herbu na karcie - stąd pada światło.
  static const emblemCentre = Space.s3 + _emblem / 2;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: Space.s3),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: _emblem,
          height: _emblem,
          alignment: Alignment.center,
          decoration: squircleBox(
            radius: Radii.lg,
            color: AppColors.surfaceBase,
            side: BorderSide(color: AppColors.highlight.withValues(alpha: 0.4)),
          ),
          child: const AppLogo(size: 46),
        ),
        const SizedBox(height: Space.s3),
        Padding(
          padding: SystemCard.textInset,
          child: Text(
            system.name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: AppText.xxl + 2, letterSpacing: -1, fontWeight: FontWeight.w800, height: 1.2, color: AppColors.highlight),
          ),
        ),
      ],
    ),
  );
}

/// To, po czym poznaje się system: typ i otwarcia na wysokości jednego.
class SystemHighlight extends StatelessWidget {
  const SystemHighlight(this.system, {super.key});

  final SystemDigest system;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SizedBox(height: Space.s2),
      if (system.summary.isNotEmpty)
        Padding(
          padding: SystemCard.textInset,
          child: Text(
            system.summary,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: AppText.base, height: 1.4),
          ),
        ),
      const SizedBox(height: SystemCard.gap),
      PackedRows(spacing: SystemCard.inset, children: [for (final card in system.openings) FactCard(card)]),
    ],
  );
}

/// Pozostałe założenia, sekcja pod sekcją: te same karty co w skrócie, tak samo upakowane.
class SystemDetails extends StatelessWidget {
  const SystemDetails(this.system, {super.key});

  final SystemDigest system;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: Space.s6),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final section in system.sections) ...[
          Padding(
            padding: const EdgeInsets.only(top: SystemCard.gap, bottom: SystemCard.inset),
            child: Text(
              section.title,
              style: TextStyle(fontSize: AppText.base, fontWeight: FontWeight.w700, color: AppColors.highlight),
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: SystemCard.inset,
            children: [
              if (section.cards.isNotEmpty) PackedRows(spacing: SystemCard.inset, children: [for (final card in section.cards) FactCard(card)]),
              if (section.tags.isNotEmpty) TagWrap(section.tags),
            ],
          ),
        ],
      ],
    ),
  );
}
