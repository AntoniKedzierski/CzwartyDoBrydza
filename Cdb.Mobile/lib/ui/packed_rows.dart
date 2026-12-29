import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

/// Karty w kolejności, ułożone w rzędy tak, żeby całość była jak najniższa, a przy tej samej wysokości - żeby w kartach zostało jak
/// najmniej pustego miejsca.
///
/// Każdy podział na rzędy jest mierzony, a nie zgadywany: karta może się zwęzić do najdłuższego kawałka, którego nie da się
/// złamać, jeśli dzięki temu obok zmieści się następna. Rząd zawsze wypełnia całą szerokość, a jego karty są tego samego rozmiaru.
class PackedRows extends MultiChildRenderObjectWidget {
  const PackedRows({super.key, required this.spacing, this.maxPerRow = 3, super.children});

  final double spacing;
  final int maxPerRow;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderPackedRows(spacing, maxPerRow);

  @override
  void updateRenderObject(BuildContext context, covariant RenderObject renderObject) => (renderObject as _RenderPackedRows).update(spacing, maxPerRow);
}

class _Slot extends ContainerBoxParentData<RenderBox> {}

typedef _Row = ({int count, double width, double height});

class _RenderPackedRows extends RenderBox with ContainerRenderObjectMixin<RenderBox, _Slot>, RenderBoxContainerDefaultsMixin<RenderBox, _Slot> {
  _RenderPackedRows(this._spacing, this._maxPerRow);

  double _spacing;
  int _maxPerRow;

  void update(double spacing, int maxPerRow) {
    if (spacing != _spacing || maxPerRow != _maxPerRow) {
      _spacing = spacing;
      _maxPerRow = maxPerRow;
      markNeedsLayout();
    }
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _Slot) {
      child.parentData = _Slot();
    }
  }

  /// Najlepszy podział liczony od końca: dla każdej karty wiadomo już, ile najmniej zajmie wszystko, co stoi za jej rzędem.
  List<_Row> _arrange(List<RenderBox> cards, double width) {
    // Zapas na zaokrąglenia, od których ostatnie słowo spadłoby do następnej linijki.
    double fitted(double natural) => math.min(natural.ceilToDouble() + 1, width);
    final narrow = [for (final card in cards) fitted(card.getMinIntrinsicWidth(double.infinity))];

    final best = List<({double height, double waste, List<_Row> rows})>.filled(cards.length + 1, (height: 0, waste: 0, rows: const []));
    for (var start = cards.length - 1; start >= 0; start--) {
      ({double height, double waste, List<_Row> rows})? found;
      for (var end = start + 1; end <= math.min(start + _maxPerRow, cards.length); end++) {
        final room = width - _spacing * (end - start - 1);
        final cardWidth = room / (end - start);
        // Karta sama w rzędzie nie ma już skąd wziąć więcej miejsca.
        if (end - start > 1 && narrow.sublist(start, end).any((needed) => needed > cardWidth)) {
          break;
        }
        final heights = [for (final card in cards.sublist(start, end)) card.getMaxIntrinsicHeight(cardWidth)];
        final height = heights.reduce(math.max);
        final below = best[end];
        final total = height + (below.rows.isEmpty ? 0 : _spacing) + below.height;
        final waste = heights.fold(below.waste, (sum, own) => sum + height - own);
        final gain = found == null ? 1.0 : found.height - total;
        if (gain > 0.5 || (gain > -0.5 && waste < found!.waste - 0.5)) {
          found = (height: total, waste: waste, rows: [(count: end - start, width: cardWidth, height: height), ...below.rows]);
        }
      }
      best[start] = found!;
    }
    return best.first.rows;
  }

  double _heightOf(List<_Row> rows) => rows.fold(-_spacing, (sum, row) => sum + _spacing + row.height).clamp(0, double.infinity);

  @override
  double computeMinIntrinsicHeight(double width) => _heightOf(_arrange(getChildrenAsList(), width));

  @override
  double computeMaxIntrinsicHeight(double width) => computeMinIntrinsicHeight(width);

  @override
  Size computeDryLayout(BoxConstraints constraints) =>
      constraints.constrain(Size(constraints.maxWidth, _heightOf(_arrange(getChildrenAsList(), constraints.maxWidth))));

  @override
  void performLayout() {
    final cards = getChildrenAsList();
    final rows = _arrange(cards, constraints.maxWidth);
    var next = 0;
    var top = 0.0;
    for (final row in rows) {
      var left = 0.0;
      for (var column = 0; column < row.count; column++) {
        final card = cards[next++];
        card.layout(BoxConstraints.tightFor(width: row.width, height: row.height));
        (card.parentData! as _Slot).offset = Offset(left, top);
        left += row.width + _spacing;
      }
      top += row.height + _spacing;
    }
    size = constraints.constrain(Size(constraints.maxWidth, _heightOf(rows)));
  }

  @override
  void paint(PaintingContext context, Offset offset) => defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) => defaultHitTestChildren(result, position: position);
}
