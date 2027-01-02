import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../ui/suits.dart';
import '../../ui/theme.dart';
import 'auction_tree.dart';

/// Wiersz spisu: gdzie staje karta odzywki, już bez ramki, i co stoi obok.
typedef LegendRow = ({Rect card, Offset text});

/// Spis następnych odzywek z ich znaczeniem, od najniższej na górze. Stoi nad palcem, który go przytrzymuje. Dłuższy zaczyna się od
/// górnej krawędzi i przewija się tym samym palcem, aż ostatnia odzywka wyjdzie spod niego.
class BidLegend {
  BidLegend(List<AuctionNode> nodes, {required Rect area, required double above, required TextStyle style, required TextScaler scaler}) {
    _colon = _painter(const TextSpan(text: ':'), style, scaler)..layout();
    final heights = <AuctionNode, double>{};
    for (final node in nodes) {
      final text = _painter(TextSpan(children: labelSpans(_meaningOf(node), AppText.small)), style, scaler)..layout(maxWidth: area.width - _textLeft);
      _texts[node] = text;
      heights[node] = max(_card.height * 0.8, text.height);
    }

    final height = heights.values.fold(_gap * (nodes.length - 1), (sum, row) => sum + row);
    var top = max(area.top, above - height);
    _lowest = min(0, above - (top + height));
    for (final node in nodes) {
      final text = _texts[node]!;
      final start = top + (heights[node]! - text.height) / 2;
      // Odzywka stoi na wysokości pierwszej linijki opisu.
      final center = start + (text.computeLineMetrics().firstOrNull?.height ?? text.preferredLineHeight) / 2;
      _rows[node] = (
        card: Rect.fromCenter(center: Offset(area.left + _wordCenter, center), width: _card.width, height: _card.height),
        text: Offset(area.left + _textLeft, start),
      );
      top += heights[node]! + _gap;
    }
  }

  /// Karta w spisie: napis ma wtedy 22 px.
  static const _card = Size(50, 50 * 64 / 96);
  static const _wordCenter = 18.0;
  static const _colonLeft = 40.0;
  static const _textLeft = 54.0;
  static const _gap = 9.0;

  final _rows = <AuctionNode, LegendRow>{};
  final _texts = <AuctionNode, TextPainter>{};
  late final TextPainter _colon;

  /// Przewinięcie: 0 to początek, a najniżej da się dojechać do `_lowest`.
  late final double _lowest;
  double _scroll = 0;

  void scrollBy(double way) => _scroll = (_scroll + way).clamp(_lowest, 0);

  Iterable<AuctionNode> get nodes => _rows.keys;

  LegendRow? rowOf(AuctionNode node) => switch (_rows[node]) {
    (:final card, :final text) => (card: card.translate(0, _scroll), text: text.translate(0, _scroll)),
    null => null,
  };

  static TextPainter _painter(TextSpan text, TextStyle style, TextScaler scaler) => TextPainter(
    text: TextSpan(style: style.copyWith(height: 1.25), children: [text]),
    textDirection: TextDirection.ltr,
    textScaler: scaler,
  );

  static String _meaningOf(AuctionNode node) {
    final lines = {
      for (final bid in node.meanings) [bid.convention?.trim() ?? '', bid.condition?.trim() ?? ''].where((part) => part.isNotEmpty).join(' · '),
    }..remove('');
    return lines.isEmpty ? 'bez opisu' : lines.join('\n');
  }

  /// Dwukropek i znaczenie jednej odzywki.
  void paint(Canvas canvas, AuctionNode node) {
    final text = rowOf(node)!.text;
    canvas
      ..save()
      ..translate(text.dx, text.dy);
    _colon.paint(canvas, const Offset(_colonLeft - _textLeft, 0));
    _texts[node]!.paint(canvas, Offset.zero);
    canvas.restore();
  }

  void dispose() {
    _colon.dispose();
    for (final text in _texts.values) {
      text.dispose();
    }
  }
}
