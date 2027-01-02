import 'dart:math';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../ui/bridge.dart';
import '../../ui/theme.dart';
import 'auction_tree.dart';
import 'bid_legend.dart';
import 'tree_layout.dart';

const _card = Size(96, 64);

/// Perspektywa: scena narysowana dla Pixela 7, przeskalowana do widoku.
class TreeView {
  TreeView(this.size) : unit = min(size.width / 412, size.height / 800);

  final Size size;
  final double unit;

  double get _horizon => size.height * 0.16;
  double get _ground => size.height * 0.68;

  /// O tyle niżej, bliżej kciuka, stoi poziom wybranej odzywki - następne zostają na swoich miejscach.
  double get _drop => 32 * unit;

  /// Miejsce wybranej karty.
  late final Rect window = rectOf(chosenSpot);

  /// Pod wybraną kartą zaczyna się opis.
  double get noteTop => window.bottom + Space.s3;

  Rect rectOf(Spot spot) {
    final scale = 1 / (1 + spot.depth);
    final drop = _drop * (1 - spot.depth / firstRow).clamp(0, 1);
    return Rect.fromCenter(
      center: Offset(size.width / 2 + spot.x * unit * scale, _horizon + (_ground - _horizon) * scale + drop),
      width: _card.width * unit * scale * spot.size,
      height: _card.height * unit * scale * spot.size,
    );
  }

  /// Odzywka pod palcem, z małym zapasem: dalekie karty są mniejsze od opuszki.
  AuctionNode? hit(TreeLayout layout, Offset point) {
    AuctionNode? best;
    var nearest = 14.0;
    for (final MapEntry(key: node, value: spot) in layout.entries) {
      final rect = rectOf(spot);
      final away = Offset(max(0, (point.dx - rect.center.dx).abs() - rect.width / 2), max(0, (point.dy - rect.center.dy).abs() - rect.height / 2)).distance;
      // Bliższa karta zasłania dalszą.
      if (spot.opacity > 0.3 && away + spot.depth < nearest) {
        nearest = away + spot.depth;
        best = node;
      }
    }
    return best;
  }
}

/// Rysunki kart: każdy powstaje raz, a potem jest tylko skalowany. Ramka i napis są osobno, bo w spisie znaczeń zostaje sam napis.
class TreeCards {
  TreeCards({required this.style, required this.paper, required this.ink});

  final TextStyle style;
  final Color paper;
  final Color ink;

  final _pictures = <(String?, bool), ui.Picture>{};

  ui.Picture _draw(String? label, bool filled, void Function(Canvas canvas) paint) => _pictures.putIfAbsent((label, filled), () {
    final recorder = ui.PictureRecorder();
    paint(Canvas(recorder));
    return recorder.endRecording();
  });

  ui.Picture frame({required bool filled}) => _draw(
    null,
    filled,
    (canvas) => canvas
      ..drawRect(Offset.zero & _card, Paint()..color = filled ? ink : paper)
      ..drawRect(
        (Offset.zero & _card).deflate(0.75),
        Paint()
          ..color = ink
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      ),
  );

  ui.Picture word(AuctionNode node, {required bool filled}) => _draw(node.label, filled, (canvas) {
    // Kontra z `bidSpans` jest widgetem, a tu rysuje się wprost na płótnie.
    final word = switch (node.type) {
      'Start' || 'Pass' => node.label,
      'Double' => 'X',
      'Redouble' => 'XX',
      _ => null,
    };
    final size = word == null ? 42.0 : (word.length > 3 ? 26.0 : 34.0);
    final painter = TextPainter(
      text: TextSpan(
        style: style.copyWith(color: filled ? paper : ink, fontSize: size, fontWeight: FontWeight.bold),
        children: word != null ? [TextSpan(text: word)] : bidSpans(type: node.type, color: node.color, value: node.value, fontSize: size),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(canvas, _card.center(Offset.zero) - painter.size.center(Offset.zero));
    painter.dispose();
  });

  void dispose() {
    for (final picture in _pictures.values) {
      picture.dispose();
    }
  }
}

class TreePainter extends CustomPainter {
  TreePainter({
    required this.layout,
    required this.chosen,
    required this.cards,
    required this.legend,
    required this.reveal,
    required this.room,
    required Listenable repaint,
  }) : super(repaint: Listenable.merge([repaint, reveal]));

  final TreeLayout layout;

  /// Odzywka w inwersie.
  final AuctionNode Function() chosen;
  final TreeCards cards;

  /// Spis znaczeń i jak bardzo jest już odsłonięty. Wychodzi poza scenę: o `room` w górę i w dół.
  final BidLegend? Function() legend;
  final Animation<double> reveal;
  final EdgeInsets room;

  @override
  void paint(Canvas canvas, Size size) {
    final view = TreeView(size);
    final screen = Offset.zero & size;
    final visible = {
      for (final MapEntry(key: node, value: spot) in layout.entries)
        if (spot.opacity > 0.01) node: view.rectOf(spot),
    };
    final order = visible.keys.toList()..sort((a, b) => layout[b]!.depth.compareTo(layout[a]!.depth));

    final list = legend();
    final shown = list == null ? 0.0 : Curves.easeInOutCubic.transform(reveal.value);
    // Wszystko poza spisem znika w pierwszej połowie, a linie od razu, bo nie mają już dokąd prowadzić. Znaczenia pojawiają się na końcu,
    // gdy odzywki zjechały im z drogi.
    final rest = (1 - shown * 2).clamp(0.0, 1.0);

    canvas.clipRect(shown == 0 ? screen : room.inflateRect(screen));
    for (final node in order) {
      _lines(canvas, node, visible, (1 - shown * 8).clamp(0, 1));
    }
    for (final node in order.where((node) => visible[node]!.overlaps(screen))) {
      final (rect, opacity) = (visible[node]!, layout[node]!.opacity);
      if (list?.rowOf(node) case final LegendRow row when shown > 0) {
        _drawCard(canvas, Rect.lerp(rect, row.card, shown)!, node, ui.lerpDouble(opacity, 1, shown)!, filled: false, framed: rest);
      } else {
        _drawCard(canvas, rect, node, opacity * rest, filled: node == chosen());
      }
    }
    if (list != null && shown > 0.85) {
      final entered = (shown - 0.85) / 0.15;
      canvas
        ..saveLayer(null, Paint()..color = Color.fromRGBO(0, 0, 0, entered))
        ..translate((entered - 1) * Space.s4, 0);
      for (final node in list.nodes) {
        list.paint(canvas, node);
      }
      canvas.restore();
    }
  }

  void _lines(Canvas canvas, AuctionNode node, Map<AuctionNode, Rect> visible, double rest) {
    final (to, spot) = (visible[node]!, layout[node]!);
    if (visible[node.parent] case final Rect from when spot.depth > 0) {
      final aside = node.parent != chosen();
      // Dalsze rzędy mają cieńsze i słabsze linie, żeby wachlarz nie zamienił się w kratę.
      final scale = 1 / (1 + spot.depth);
      _line(
        canvas,
        from.topCenter,
        to.bottomCenter,
        min(layout[node.parent]!.opacity, spot.opacity) * rest * (aside ? 0.55 : pow(scale / 0.74, 2).clamp(0, 1)),
        1.8 * scale,
        dashed: aside,
      );
    }

    // Odzywki z jednego poziomu łączy linia przerywana.
    final before = node.index > 0 ? node.parent?.next[node.index - 1] : null;
    if (visible[before] case final Rect from when from.right < to.left) {
      final flat = 1 - max(spot.depth.abs(), layout[before]!.depth.abs()) / 0.3;
      _line(canvas, from.centerRight, to.centerLeft, min(layout[before]!.opacity, spot.opacity) * rest * flat, 1.5, dashed: true);
    }
  }

  void _line(Canvas canvas, Offset from, Offset to, double opacity, double width, {bool dashed = false}) {
    if (opacity < 0.02) {
      return;
    }
    final paint = Paint()
      ..color = cards.ink.withValues(alpha: min(1, opacity))
      ..strokeWidth = width;
    if (!dashed) {
      canvas.drawLine(from, to, paint);
      return;
    }
    const dash = 6.0;
    const gap = 5.0;
    final way = to - from;
    final length = way.distance;
    // Kreski są wyśrodkowane, więc po obu stronach zostaje tyle samo.
    final count = ((length + gap) / (dash + gap)).floor();
    final margin = (length - count * dash - (count - 1) * gap) / 2;
    for (var index = 0; index < count; index++) {
      final at = margin + index * (dash + gap);
      canvas.drawLine(from + way * (at / length), from + way * ((at + dash) / length), paint);
    }
  }

  void _drawCard(Canvas canvas, Rect rect, AuctionNode node, double opacity, {required bool filled, double framed = 1}) {
    if (opacity < 0.01) {
      return;
    }
    // Nawet blada karta zasłania linie, które za nią przechodzą.
    canvas.drawRect(rect, Paint()..color = cards.paper.withValues(alpha: min(1, opacity * 1.6) * framed));

    final layered = opacity < 0.99;
    if (layered) {
      canvas.saveLayer(rect.inflate(1), Paint()..color = Color.fromRGBO(0, 0, 0, opacity));
    }
    canvas
      ..save()
      ..translate(rect.left, rect.top)
      ..scale(rect.width / _card.width);
    if (framed == 1) {
      canvas.drawPicture(cards.frame(filled: filled));
    } else if (framed > 0) {
      canvas
        ..saveLayer(Offset.zero & _card, Paint()..color = Color.fromRGBO(0, 0, 0, framed))
        ..drawPicture(cards.frame(filled: filled))
        ..restore();
    }
    canvas
      ..drawPicture(cards.word(node, filled: filled))
      ..restore();
    if (layered) {
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(TreePainter old) => old.cards != cards || old.layout != layout;
}
