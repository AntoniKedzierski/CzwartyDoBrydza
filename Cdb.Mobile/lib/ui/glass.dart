import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import 'motion.dart';
import 'theme.dart';

/// Szkło w stylu iOS: rozmyte, dosycone tło, jasna krawędź i miękki cień.
///
/// Rozmycie jest drogie i widać je tylko tam, gdzie coś pod szkłem przepływa, więc mają je rzeczy pływające nad treścią. Kafle
/// i wiersze list leżą na gładkim tle - biorą `blur: false` i wyglądają tak samo.
class GlassSurface extends StatelessWidget {
  const GlassSurface({super.key, required this.child, required this.radius, this.blur = true, this.tint, this.glow = false}) : rim = 1;

  /// Pełne koło, z krawędzią na tyle grubą, żeby odcinało się od powierzchni, na której siedzi.
  const GlassSurface.round({super.key, required this.child, this.blur = true, this.rim = 2}) : radius = null, tint = null, glow = false;

  final Widget child;

  /// `null` - koło.
  final double? radius;
  final bool blur;
  final double rim;

  /// Szkło barwione - dla głównej akcji, która ma zostać najmocniejszym kolorem widoku.
  final Color? tint;

  /// Barwione szkło świeci na to, co ma pod sobą. Świeci jedna rzecz na widok.
  final bool glow;

  /// Dosycenie sprawia, że kolory pod szkłem nie szarzeją od rozmycia.
  static final _filter = ui.ImageFilter.compose(
    outer: const ColorFilter.matrix([
      1.45, -0.38, -0.07, 0, 0, //
      -0.15, 1.22, -0.07, 0, 0, //
      -0.15, -0.38, 1.53, 0, 0, //
      0, 0, 0, 1, 0, //
    ]),
    inner: ui.ImageFilter.blur(sigmaX: 14, sigmaY: 14),
  );

  @override
  Widget build(BuildContext context) {
    final radius = this.radius;
    final shape = radius == null ? const CircleBorder() : squircle(radius);
    // Kto prosi system o większy kontrast, dostaje szkło prawie matowe.
    final matte = MediaQuery.highContrastOf(context);
    final frost = switch (tint) {
      final tint? => matte ? tint : tint.withValues(alpha: 0.96),
      null when matte => AppColors.surfaceOverlay,
      null => blur ? AppColors.surfaceRaised.withValues(alpha: 0.36) : Colors.transparent,
    };
    // Biel na barwionym szkle robi z niego szarość, więc odblask bierze jego kolor.
    final sheen = tint == null ? Colors.white : HSLColor.fromColor(tint!).withLightness(0.75).toColor();
    final body = DecoratedBox(
      decoration: ShapeDecoration(shape: shape, color: frost),
      child: DecoratedBox(
        decoration: ShapeDecoration(
          shape: shape,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              for (final alpha in const [0x37, 0x1B, 0x11, 0x17]) sheen.withAlpha(alpha),
            ],
            stops: const [0, 0.4, 0.7, 1],
          ),
        ),
        child: child,
      ),
    );

    return CustomPaint(
      painter: blur ? _GlassShadow(shape, glow ? tint : null) : null,
      foregroundPainter: _GlassRim(shape, rim),
      child: blur
          ? (radius == null
                ? ClipOval(
                    child: BackdropFilter.grouped(filter: _filter, child: body),
                  )
                : ClipRSuperellipse(
                    borderRadius: BorderRadius.circular(radius),
                    child: BackdropFilter.grouped(filter: _filter, child: body),
                  ))
          : body,
    );
  }
}

/// Cień tylko na zewnątrz kształtu - pod przezroczystym szkłem zwykły cień byłby brudną plamą.
class _GlassShadow extends CustomPainter {
  const _GlassShadow(this.shape, this.glow);

  final ShapeBorder shape;
  final Color? glow;

  @override
  void paint(Canvas canvas, Size size) {
    final path = shape.getOuterPath(Offset.zero & size);
    canvas
      ..save()
      ..clipPath(Path.combine(PathOperation.difference, Path()..addRect((Offset.zero & size).inflate(72)), path));
    if (glow case final glow?) {
      canvas.drawPath(
        path.shift(const Offset(0, 4)),
        Paint()
          ..color = glow.withValues(alpha: 0.3)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, 20),
      );
    }
    canvas
      ..drawPath(
        path.shift(const Offset(0, 8)),
        Paint()
          ..color = Color(glow == null ? 0x66000000 : 0x33000000)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12),
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_GlassShadow oldDelegate) => oldDelegate.shape != shape || oldDelegate.glow != glow;
}

/// Odblask na krawędzi: światło z lewej góry, słabsze odbicie po przekątnej.
class _GlassRim extends CustomPainter {
  const _GlassRim(this.shape, this.width);

  final ShapeBorder shape;
  final double width;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    // Grubość szkła: światło zbiera się w środku tuż przy krawędzi, mocniej od góry i od dołu niż po bokach.
    canvas
      ..save()
      ..clipPath(shape.getOuterPath(rect))
      ..drawPath(
        shape.getOuterPath(rect),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 7
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3)
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0x2BFFFFFF), Color(0x0AFFFFFF), Color(0x0AFFFFFF), Color(0x1CFFFFFF)],
            stops: [0, 0.4, 0.6, 1],
          ).createShader(rect),
      )
      ..restore();
    canvas.drawPath(
      shape.getOuterPath(rect.deflate(width / 2)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xADFFFFFF), Color(0x2BFFFFFF), Color(0x1FFFFFFF), Color(0x75FFFFFF)],
          stops: [0, 0.35, 0.65, 1],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_GlassRim oldDelegate) => oldDelegate.shape != shape || oldDelegate.width != width;
}

class GlassTab {
  const GlassTab({required this.icon, required this.label});

  final Widget icon;
  final String label;
}

/// Pływający pasek zakładek. Soczewka jedzie za `position` (ułamkowym), więc idzie za palcem, a nie dopiero po zmianie widoku;
/// wybrana zakładka jest szersza i podniesiona.
class GlassTabBar extends StatelessWidget {
  const GlassTabBar({super.key, required this.tabs, required this.position, required this.onSelect});

  final List<GlassTab> tabs;
  final Animation<double> position;
  final ValueChanged<int> onSelect;

  static const height = 68.0;
  static const _inset = 5.0;
  static const _grow = 0.3;

  @override
  Widget build(BuildContext context) => GlassSurface(
    radius: Radii.xl,
    child: SizedBox(
      height: height,
      child: Padding(
        padding: const EdgeInsets.all(_inset),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final unit = constraints.maxWidth / (tabs.length + _grow);
            return AnimatedBuilder(
              animation: position,
              builder: (context, _) {
                final at = position.value.clamp(0.0, tabs.length - 1.0);
                final travel = at - at.floor();
                // W pół drogi soczewka się rozciąga, jak kropla.
                final stretch = unit * 0.5 * (travel < 0.5 ? travel : 1 - travel);

                return Stack(
                  children: [
                    Positioned(
                      left: unit * at - stretch / 2,
                      width: unit * (1 + _grow) + stretch,
                      top: 0,
                      bottom: 0,
                      child: DecoratedBox(
                        decoration: squircleBox(
                          radius: Radii.xl - _inset,
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [AppColors.highlight.withValues(alpha: 0.28), AppColors.highlight.withValues(alpha: 0.12)],
                          ),
                          side: BorderSide(color: AppColors.highlight.withValues(alpha: 0.2)),
                        ),
                      ),
                    ),
                    Row(
                      children: [
                        for (final (index, tab) in tabs.indexed)
                          Builder(
                            builder: (context) {
                              final near = (1 - (at - index).abs()).clamp(0.0, 1.0);
                              return SizedBox(
                                width: unit * (1 + _grow * near),
                                child: _Tab(tab: tab, near: near, onTap: () => onSelect(index)),
                              );
                            },
                          ),
                      ],
                    ),
                  ],
                );
              },
            );
          },
        ),
      ),
    ),
  );
}

class _Tab extends StatelessWidget {
  const _Tab({required this.tab, required this.near, required this.onTap});

  final GlassTab tab;

  /// 1 - wybrana, 0 - daleko od wybranej.
  final double near;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = Color.lerp(AppColors.textSoft, AppColors.highlight, near)!;

    return Semantics(
      button: true,
      selected: near > 0.5,
      label: tab.label,
      onTap: onTap,
      excludeSemantics: true,
      child: Pressable(
        onTap: onTap,
        shape: squircle(Radii.xl - GlassTabBar._inset),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Transform.translate(
              offset: Offset(0, -2 * near),
              child: Transform.scale(
                scale: 1 + 0.22 * near,
                child: IconTheme(
                  data: IconThemeData(color: color, size: 22),
                  child: tab.icon,
                ),
              ),
            ),
            const SizedBox(height: Space.s1),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                tab.label,
                maxLines: 1,
                style: TextStyle(fontSize: AppText.xxs, height: 1.2, color: color, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
