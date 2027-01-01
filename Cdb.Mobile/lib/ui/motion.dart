import 'dart:math';

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import 'choice.dart';

/// Parametry ruchu całej aplikacji. Nowa animacja bierze je stąd, a nie wymyśla własnych.
abstract final class Motion {
  /// Wjazd linijki tekstu od lewej, odstęp między kolejnymi linijkami i najwięcej, ile może czekać ostatnia.
  static const line = Duration(milliseconds: 270);
  static const step = Duration(milliseconds: 30);
  static const queue = Duration(milliseconds: 540);
  static const distance = 72.0;
  static const curve = Curves.easeOutCubic;

  /// Zmiana kształtu czegoś, co już stoi na ekranie.
  static const shape = Duration(milliseconds: 270);

  /// Pozycja listy do wyboru ([ChoiceTile]): błysk prostokąta, odstęp między kolejnymi i najwięcej, ile może czekać ostatnia.
  static const flash = Duration(milliseconds: 256);
  static const flashStep = Duration(milliseconds: 90);
  static const flashQueue = Duration(milliseconds: 700);

  /// Okno, arkusz i lista razem z tłem.
  static const popup = AnimationStyle(duration: Duration(milliseconds: 280), reverseDuration: Duration(milliseconds: 220));
}

/// Tekst wjeżdża od lewej, linijka po linijce, raz przy pojawieniu się; od nowa - z nowym kluczem. Tylko na karcie systemu i w listach
/// do wyboru: wszędzie indziej tekst jest statyczny.
///
/// Linijkami są prawdziwe wiersze po złamaniu, a nie widżety, więc długi akapit też wchodzi po wierszu. W trakcie ruchu rysowany
/// jest sam tekst, dlatego w środku nie może stać nic innego.
class LinesIn extends StatefulWidget {
  const LinesIn({super.key, required this.child});

  final Widget child;

  @override
  State<LinesIn> createState() => _LinesInState();
}

class _LinesInState extends State<LinesIn> with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(vsync: this, duration: Motion.queue + Motion.line);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 1;
    } else if (_controller.isDismissed) {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _Lines(animation: _controller, child: widget.child);
}

class _Lines extends SingleChildRenderObjectWidget {
  const _Lines({required this.animation, super.child});

  final Animation<double> animation;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderLinesIn(animation);
}

class _RenderLinesIn extends RenderProxyBox {
  _RenderLinesIn(this._animation);

  final Animation<double> _animation;

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _animation.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    _animation.removeListener(markNeedsPaint);
    super.detach();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (_animation.isCompleted) {
      super.paint(context, offset);
      return;
    }

    final lines = <(RenderParagraph, Rect)>[];
    void collect(RenderObject node) {
      if (node is! RenderParagraph) {
        node.visitChildren(collect);
        return;
      }
      final count = max(1, (node.size.height / node.getFullHeightForCaret(const TextPosition(offset: 0))).round());
      final height = node.size.height / count;
      for (var line = 0; line < count; line++) {
        lines.add((node, Rect.fromLTWH(0, line * height, node.size.width, height)));
      }
    }

    visitChildren(collect);

    final elapsed = _animation.value * (Motion.queue + Motion.line).inMilliseconds;
    final step = min(Motion.step.inMilliseconds, Motion.queue.inMilliseconds / max(1, lines.length));
    for (final (index, (paragraph, line)) in lines.indexed) {
      final progress = ((elapsed - index * step) / Motion.line.inMilliseconds).clamp(0.0, 1.0);
      if (progress == 0) {
        break;
      }
      final entered = Motion.curve.transform(progress);
      final origin = offset + MatrixUtils.transformPoint(paragraph.getTransformTo(this), Offset.zero) + Offset((entered - 1) * Motion.distance, 0);
      final bounds = line.shift(origin);
      context.canvas
        ..save()
        ..clipRect(bounds)
        ..saveLayer(bounds, Paint()..color = Color.fromRGBO(0, 0, 0, entered));
      context.paintChild(paragraph, origin);
      context.canvas
        ..restore()
        ..restore();
    }
  }
}
