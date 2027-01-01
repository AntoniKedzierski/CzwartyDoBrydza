import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// Stoi na całej aplikacji - z tego popup robi zdjęcie, które rozmywa na kafelki.
final screenKey = GlobalKey();

/// Tło wszystkiego, co wyskakuje nad ekranem: rozpada się na kafelki i ciemnieje, a przy zamykaniu składa się z powrotem. Wystarczy
/// dołożyć do trasy: `class MojaTrasa<T> extends PopupRoute<T> with MosaicRoute<T>`.
mixin MosaicRoute<T> on ModalRoute<T> {
  _Mosaic? _mosaic;

  Color get _paper => AppColors.paper(navigator!.context);

  /// Zdjęcie musi powstać, zanim trasa sama znajdzie się na ekranie.
  @override
  void install() {
    _mosaic = _Mosaic.capture(_paper);
    super.install();
  }

  /// Po zmianie motywu w ustawieniach zdjęcie jest nieaktualne - zostaje samo przyciemnienie.
  @override
  Widget buildModalBarrier() => Stack(
    fit: StackFit.expand,
    children: [
      IgnorePointer(child: CustomPaint(painter: _MosaicPainter(_mosaic?.paper == _paper ? _mosaic : null, animation!, _paper))),
      super.buildModalBarrier(),
    ],
  );

  @override
  void dispose() {
    _mosaic?.dispose();
    super.dispose();
  }
}

/// Zdjęcie ekranu w coraz grubszych kafelkach.
class _Mosaic {
  const _Mosaic(this.levels, this.size, this.paper);

  /// Po jednym obrazie na krok, od najdrobniejszych kafelków; jeden piksel to jeden kafelek.
  final List<ui.Image> levels;
  final Size size;

  /// Motyw, w którym zrobiono zdjęcie.
  final Color paper;

  /// Docelowy kafelek i liczba kroków, z których każdy jest dwa razy większy od poprzedniego: 2, 4, 8 px. Cztery kafelki składają się
  /// dokładnie w jeden następny. Rozmiar jest zaokrąglany tak, żeby na szerokość i na wysokość ekranu wchodziła całkowita ich liczba.
  static const _tile = 8;
  static const _steps = 3;

  static _Mosaic? capture(Color paper) {
    final screen = screenKey.currentContext?.findRenderObject();
    if (screen is! RenderRepaintBoundary || screen.size.isEmpty) {
      return null;
    }
    final Size(:width, :height) = screen.size;
    final columns = max(1, (width / _tile).round());
    final rows = max(1, (height / _tile).round());

    // Najdrobniejszy kafelek to średnia z 4 × 4 próbek.
    var scale = 4 << (_steps - 1);
    final ratio = max(columns / width, rows / height) * scale;
    final shot = screen.toImageSync(pixelRatio: ratio);
    var image = _scaled(shot, Offset.zero & screen.size * ratio, columns * scale, rows * scale, paper);
    shot.dispose();

    final levels = <ui.Image>[];
    while (scale > 1) {
      scale ~/= 2;
      final next = _scaled(image, _whole(image), columns * scale, rows * scale, paper);
      if (!levels.contains(image)) {
        image.dispose();
      }
      image = next;
      if (scale < 1 << _steps) {
        levels.add(image);
      }
    }
    return _Mosaic(levels, screen.size, paper);
  }

  /// Rysuje `source` w nowym rozmiarze. Przy dokładnym zmniejszeniu o połowę to średnia z czterech pikseli.
  static ui.Image _scaled(ui.Image source, Rect from, int width, int height, Color paper) {
    final recorder = ui.PictureRecorder();
    Canvas(recorder)
      ..drawColor(paper, BlendMode.src)
      ..drawImageRect(source, from, Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()), Paint()..filterQuality = FilterQuality.low);
    final picture = recorder.endRecording();
    final image = picture.toImageSync(width, height);
    picture.dispose();
    return image;
  }

  static Rect _whole(ui.Image image) => Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble());

  void dispose() {
    for (final level in levels) {
      level.dispose();
    }
  }
}

class _MosaicPainter extends CustomPainter {
  _MosaicPainter(this.mosaic, this.animation, this.paper) : super(repaint: animation);

  final _Mosaic? mosaic;
  final Animation<double> animation;
  final Color paper;

  /// Tło ciemnieje o połowę, w miarę jak się rozmywa.
  static const _dim = 0.5;

  @override
  void paint(Canvas canvas, Size size) {
    final progress = animation.value;
    if (progress == 0) {
      return;
    }
    if (mosaic case _Mosaic(:final levels, size: final whole)) {
      final image = levels[min(levels.length - 1, (progress * levels.length).floor())];
      canvas.drawImageRect(image, _Mosaic._whole(image), Offset.zero & whole, Paint()..filterQuality = FilterQuality.none);
    }
    canvas.drawRect(Offset.zero & size, Paint()..color = paper.withValues(alpha: _dim * progress));
  }

  @override
  bool shouldRepaint(_MosaicPainter old) => old.mosaic != mosaic || old.paper != paper;
}
