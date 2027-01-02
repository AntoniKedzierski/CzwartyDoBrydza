import 'dart:math';
import 'dart:ui' show BoxHeightStyle;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import 'choice.dart';

/// Parametry ruchu całej aplikacji. Nowa animacja bierze je stąd, a nie wymyśla własnych.
abstract final class Motion {
  /// Pisanie tekstu: czas jednej litery i najwięcej, ile może trwać całość - dłuższy tekst pisze się szybciej.
  static const letter = Duration(milliseconds: 15);
  static const typing = Duration(milliseconds: 600);

  /// Zmiana kształtu czegoś, co już stoi na ekranie.
  static const shape = Duration(milliseconds: 270);

  /// Spis znaczeń pod przytrzymaną odzywką podglądu: po jakim czasie przytrzymanie działa i ile trwa ruch.
  static const hold = Duration(milliseconds: 400);
  static const legend = Duration(milliseconds: 243);

  /// Przesunięcie widoku po stuknięciu w zakładkę.
  static const page = Duration(milliseconds: 270);

  /// Jak szybko rzecz przesuwana palcem dogania swoje miejsce: po tym czasie zostaje jej jedna trzecia drogi.
  static const follow = Duration(milliseconds: 45);

  /// Pozycja listy do wyboru ([ChoiceTile]): błysk prostokąta, kiedy zaczyna pierwsza, odstęp między kolejnymi i najwięcej, ile może
  /// czekać ostatnia.
  static const flash = Duration(milliseconds: 256);
  static const flashStart = Duration(milliseconds: 95);
  static const flashStep = Duration(milliseconds: 90);
  static const flashQueue = Duration(milliseconds: 700);

  /// Okno, arkusz i lista razem z tłem.
  static const popup = AnimationStyle(duration: Duration(milliseconds: 170), reverseDuration: Duration(milliseconds: 220));
}

/// Tekst pisze się jak na maszynie, litera po literze, raz przy pojawieniu się; od nowa - z nowym kluczem. Tylko na karcie systemu
/// po jego zmianie i w listach do wyboru: wszędzie indziej tekst jest statyczny.
///
/// W trakcie pisania rysowany jest sam tekst, dlatego w środku nie może stać nic innego.
class TypedText extends StatefulWidget {
  const TypedText({super.key, required this.child});

  final Widget child;

  @override
  State<TypedText> createState() => _TypedTextState();
}

class _TypedTextState extends State<TypedText> with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(vsync: this, duration: Motion.typing);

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
  Widget build(BuildContext context) => _Typing(animation: _controller, child: widget.child);
}

class _Typing extends SingleChildRenderObjectWidget {
  const _Typing({required this.animation, super.child});

  final Animation<double> animation;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderTyping(animation);
}

class _RenderTyping extends RenderProxyBox {
  _RenderTyping(this._animation);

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

    final texts = <(RenderParagraph, int)>[];
    void collect(RenderObject node) {
      if (node is RenderParagraph) {
        texts.add((node, node.text.toPlainText(includeSemanticsLabels: false).length));
      } else {
        node.visitChildren(collect);
      }
    }

    visitChildren(collect);

    final letters = texts.fold(0, (sum, text) => sum + text.$2);
    final letter = min(Motion.letter.inMilliseconds, Motion.typing.inMilliseconds / max(1, letters));
    var typed = (_animation.value * Motion.typing.inMilliseconds / letter).floor();

    for (final (paragraph, length) in texts) {
      if (typed <= 0) {
        break;
      }
      final origin = offset + MatrixUtils.transformPoint(paragraph.getTransformTo(this), Offset.zero);
      if (typed >= length) {
        context.paintChild(paragraph, origin);
      } else {
        final written = Path();
        for (final box in paragraph.getBoxesForSelection(TextSelection(baseOffset: 0, extentOffset: typed), boxHeightStyle: BoxHeightStyle.max)) {
          written.addRect(box.toRect().shift(origin));
        }
        context.canvas
          ..save()
          ..clipPath(written);
        context.paintChild(paragraph, origin);
        context.canvas.restore();
      }
      typed -= length;
    }
  }
}
