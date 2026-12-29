import 'package:material_ui/material_ui.dart';

/// Jedyny narożnik w aplikacji: superelipsa („squircle" z iOS) zamiast ćwiartki koła. Widoki nie sięgają po `BorderRadius` ani
/// `RoundedRectangleBorder`, tylko biorą kształt stąd.
RoundedSuperellipseBorder squircle(double radius, {BorderSide side = BorderSide.none}) =>
    RoundedSuperellipseBorder(borderRadius: BorderRadius.circular(radius), side: side);

ShapeDecoration squircleBox({required double radius, Color? color, Gradient? gradient, BorderSide side = BorderSide.none}) => ShapeDecoration(
  color: color,
  gradient: gradient,
  shape: squircle(radius, side: side),
);

/// Ten sam narożnik dla ramki pola tekstowego - `OutlineInputBorder` zna tylko łuki.
class SquircleInputBorder extends InputBorder {
  const SquircleInputBorder({required this.radius, super.borderSide});

  final double radius;

  OutlinedBorder get _shape => squircle(radius, side: borderSide);

  @override
  bool get isOutline => true;

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.all(borderSide.width);

  @override
  SquircleInputBorder copyWith({BorderSide? borderSide}) => SquircleInputBorder(radius: radius, borderSide: borderSide ?? this.borderSide);

  @override
  SquircleInputBorder scale(double t) => SquircleInputBorder(radius: radius * t, borderSide: borderSide.scale(t));

  @override
  ShapeBorder? lerpFrom(ShapeBorder? a, double t) => a is SquircleInputBorder
      ? SquircleInputBorder(radius: a.radius + (radius - a.radius) * t, borderSide: BorderSide.lerp(a.borderSide, borderSide, t))
      : super.lerpFrom(a, t);

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) => _shape.getInnerPath(rect, textDirection: textDirection);

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) => _shape.getOuterPath(rect, textDirection: textDirection);

  @override
  void paint(Canvas canvas, Rect rect, {double? gapStart, double gapExtent = 0, double gapPercentage = 0, TextDirection? textDirection}) =>
      _shape.paint(canvas, rect, textDirection: textDirection);

  @override
  bool operator ==(Object other) => other is SquircleInputBorder && other.radius == radius && other.borderSide == borderSide;

  @override
  int get hashCode => Object.hash(radius, borderSide);
}

/// Squircle rysowany kreskami: miejsce na coś, czego jeszcze nie ma.
class DashedSquircleBorder extends RoundedSuperellipseBorder {
  const DashedSquircleBorder({super.side, super.borderRadius, this.dash = 8, this.gap = 6});

  final double dash;
  final double gap;

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    final pen = side.toPaint()..strokeCap = StrokeCap.round;
    for (final line in getOuterPath(rect.deflate(side.width / 2), textDirection: textDirection).computeMetrics()) {
      // Odstęp dopasowany do obwodu, żeby kreski domykały się bez szwu.
      final step = line.length / (line.length / (dash + gap)).round().clamp(1, 1 << 16);
      for (var at = 0.0; at < line.length - 0.5; at += step) {
        canvas.drawPath(line.extractPath(at, at + dash), pen);
      }
    }
  }
}

/// Karta z herbem: squircle, z którego górnej krawędzi wyrasta łagodny garb na znak albo ilustrację.
class CrestBorder extends OutlinedBorder {
  const CrestBorder({super.side, required this.radius, required this.bottomRadius, required this.crestHeight, required this.crestWidth});

  final double radius;
  final double bottomRadius;
  final double crestHeight;
  final double crestWidth;

  Path _path(Rect rect) {
    final top = rect.top;
    final shoulder = top + crestHeight;
    final centre = rect.center.dx;
    final half = crestWidth / 2;
    final body = RoundedSuperellipseBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(radius), bottom: Radius.circular(bottomRadius)),
    ).getOuterPath(Rect.fromLTRB(rect.left, shoulder, rect.right, rect.bottom));
    final crest = Path()
      ..moveTo(centre - half, shoulder + 1)
      ..cubicTo(centre - half * 0.5, shoulder, centre - half * 0.62, top, centre, top)
      ..cubicTo(centre + half * 0.62, top, centre + half * 0.5, shoulder, centre + half, shoulder + 1)
      ..close();
    return Path.combine(PathOperation.union, body, crest);
  }

  /// Środek poziomego odcinka krawędzi między łukiem herbu a prawym rogiem - dla rzeczy, które mają na nim siedzieć.
  Offset shoulderCenter(double width) => Offset(((width + crestWidth) / 2 + width - radius) / 2, crestHeight + side.width / 2);

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) => _path(rect);

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) => _path(rect.deflate(side.width));

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    if (side.style != BorderStyle.none) {
      canvas.drawPath(_path(rect.deflate(side.width / 2)), side.toPaint());
    }
  }

  @override
  CrestBorder copyWith({BorderSide? side}) =>
      CrestBorder(side: side ?? this.side, radius: radius, bottomRadius: bottomRadius, crestHeight: crestHeight, crestWidth: crestWidth);

  @override
  CrestBorder scale(double t) =>
      CrestBorder(side: side.scale(t), radius: radius * t, bottomRadius: bottomRadius * t, crestHeight: crestHeight * t, crestWidth: crestWidth * t);

  @override
  bool operator ==(Object other) =>
      other is CrestBorder &&
      other.side == side &&
      other.radius == radius &&
      other.bottomRadius == bottomRadius &&
      other.crestHeight == crestHeight &&
      other.crestWidth == crestWidth;

  @override
  int get hashCode => Object.hash(side, radius, bottomRadius, crestHeight, crestWidth);
}
