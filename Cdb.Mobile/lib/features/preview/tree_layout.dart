import 'dart:math';
import 'dart:ui';

import 'auction_tree.dart';

/// Miejsce odzywki w scenie. `depth` 0 to poziom wybranej odzywki, a skala maleje jak 1 / (1 + depth).
class Spot {
  const Spot({required this.x, required this.depth, this.opacity = 1, this.size = 1});

  final double x;
  final double depth;
  final double opacity;

  /// Karty z poziomu wybranej odzywki są większe od następnych, niezależnie od perspektywy.
  final double size;

  Spot faded(double by) => Spot(x: x, depth: depth, opacity: opacity * by.clamp(0, 1), size: size);

  Spot moved({double x = 0, double depth = 0}) => Spot(x: this.x + x, depth: this.depth + depth, opacity: opacity, size: size);

  Spot toward(Spot other, double t) => Spot(
    x: lerpDouble(x, other.x, t)!,
    depth: lerpDouble(depth, other.depth, t)!,
    opacity: lerpDouble(opacity, other.opacity, t)!,
    size: lerpDouble(size, other.size, t)!,
  );

  bool near(Spot other) => (x - other.x).abs() < 0.3 && [depth - other.depth, opacity - other.opacity, size - other.size].every((gap) => gap.abs() < 0.004);
}

typedef TreeLayout = Map<AuctionNode, Spot>;

/// Wybrana odzywka. Reszta jej poziomu stoi w tej samej linii, ale jest sporo mniejsza.
const chosenSpot = Spot(x: 0, depth: 0, size: 1.1);
const _mateSize = 0.7;

/// Od wybranej karty do najbliższej sąsiadki - o tyle przesuwa się pasek, gdy się ją wybiera - i między kolejnymi.
const levelStep = 114.0;
const _mateStep = 92.0;

/// Poprzednie odzywki są już za plecami, pod dolną krawędzią.
const _behind = -0.45;

/// Bidding box następnych odzywek, rząd po rzędzie: jak daleko stoi i jak duże ma karty. Maleją wolniej, niż wynikałoby z perspektywy,
/// żeby dalekie dało się przeczytać i trafić palcem.
const _rowScales = [0.74, 0.61, 0.49, 0.38, 0.28, 0.19, 0.11];
const _rowSizes = [0.79, 0.73, 0.67, 0.61, 0.55, 0.49, 0.43];
const _column = 101.0;

/// Głębokość pierwszego rzędu.
final firstRow = 1 / _rowScales.first - 1;

/// Wachlarze sąsiadek: daleko, mało i blado. `_farScales` to głębokość rzędów, a karty są jeszcze mniejsze, niż wynika z perspektywy.
const _farScales = [0.36, 0.31, 0.26, 0.215, 0.175, 0.14, 0.11];
const _farSize = 0.68;
const _farColumn = 75.0;
const _farAside = 142.0;
const _farOpacity = 0.4;

/// Gdzie stoją odzywki, gdy wybrana jest `focus`: ona i jej poziom w jednej linii, a w głębi to, co można po niej powiedzieć.
/// Najbliższe sąsiadki też mają swoje następne odzywki, tylko daleko w tle.
TreeLayout layoutOf(AuctionNode focus) {
  final layout = <AuctionNode, Spot>{};

  void level(AuctionNode node, {required double depth, required double opacity}) {
    for (final mate in node.parent?.next ?? [node]) {
      final away = mate.index - node.index;
      final x = away == 0 ? 0.0 : away.sign * (levelStep + _mateStep * (away.abs() - 1));
      layout[mate] = Spot(x: x, depth: depth, opacity: opacity, size: away == 0 ? chosenSpot.size : _mateSize);
      if (away.abs() == 1 && opacity > 0) {
        layout.addAll(_farBox(mate.next, away * _farAside));
      }
    }
  }

  for (var before = focus.parent; before != null; before = before.parent) {
    level(before, depth: _behind, opacity: 0);
  }
  level(focus, depth: 0, opacity: 0.8);
  layout[focus] = chosenSpot;
  return layout..addAll(_bidBox(focus.next));
}

/// Ten sam bidding box w miniaturze, z dala od środka: `aside` to przesunięcie na ekranie.
TreeLayout _farBox(List<AuctionNode> nodes, double aside) => {
  for (final (node, column, row) in _placed(nodes))
    node: () {
      final scale = _farScales[row];
      return Spot(x: aside / scale + column * _farColumn, depth: 1 / scale - 1, opacity: _farOpacity, size: _farSize);
    }(),
};

/// Jak w bidding boxie: kolor to zawsze ta sama kolumna, licząc od środkowej, a wysokość to rząd w głąb. Pas i kontry stoją przed nimi,
/// pośrodku.
Iterable<(AuctionNode, double column, int row)> _placed(List<AuctionNode> nodes) {
  final levels = {for (final node in nodes) node.isSubmit ? node.value : null}.toList();
  final calls = nodes.where((node) => !node.isSubmit).toList();
  return nodes.map(
    (node) => (
      node,
      node.isSubmit ? bidSuits.indexOf(node.color) - 2.0 : calls.indexOf(node) - (calls.length - 1) / 2,
      min(levels.indexOf(node.isSubmit ? node.value : null), _rowScales.length - 1),
    ),
  );
}

TreeLayout _bidBox(List<AuctionNode> nodes) => {
  for (final (node, column, row) in _placed(nodes))
    node: () {
      final (scale, size) = (_rowScales[row], _rowSizes[row]);
      return Spot(x: column * _column * size / scale, depth: 1 / scale - 1, opacity: max(0.6, 1 - row * 0.1), size: size / scale);
    }(),
};

/// Następna odzywka stojąca na wprost - do niej prowadzi ruch w dół, dopóki palec nie wskaże innej.
AuctionNode? straightAhead(AuctionNode focus) {
  final spots = _bidBox(focus.next);
  double away(AuctionNode node) => spots[node]!.depth * 1000 + spots[node]!.x.abs();
  return focus.next.isEmpty ? null : focus.next.reduce((a, b) => away(b) < away(a) ? b : a);
}

/// Scena w drodze z `focus` do `target`, `t` od 0 do 1.
///
/// Duży wachlarz jest zawsze najwyżej jeden: stary maleje albo znika w pierwszej połowie ruchu, nowy rośnie albo pojawia się w drugiej.
TreeLayout layoutBetween(AuctionNode focus, AuctionNode target, TreeLayout base, TreeLayout goal, double t) {
  final sideways = focus.parent == target.parent;
  final (first, second) = ((t * 2).clamp(0.0, 1.0), (t * 2 - 1).clamp(0.0, 1.0));

  // Ta z dwóch, która w jednym układzie jest wybrana, a w drugim stoi w bidding boxie.
  final (pivot, box, level) = (base[target]?.depth ?? 0) > 0 ? (target, base, goal) : (focus, goal, base);
  bool keepsSide(AuctionNode node) {
    final from = box[pivot];
    return from != null && (level[node]!.x.abs() <= levelStep) && ((box[node]!.x - from.x) * level[node]!.x > 0);
  }

  final layout = <AuctionNode, Spot>{};
  for (final node in {...base.keys, ...goal.keys}) {
    layout[node] = switch ((base[node], goal[node])) {
      // W bok: stary wachlarz odjeżdża w tło, a dopiero potem podjeżdża nowy.
      (final Spot a, final Spot b) when sideways && node.parent == focus => a.toward(b, first),
      (final Spot a, final Spot b) when sideways && node.parent == target => a.toward(b, second),
      (final Spot a, final Spot b) when a.depth <= 0 && b.depth <= 0 || node == focus || node == target || keepsSide(node) => a.toward(b, t),
      (final Spot a, final Spot b) => t < 0.5 ? a.faded(1 - first) : b.faded(second),
      // Wachlarz bez miejsca w drugim układzie jedzie w bok razem ze swoją odzywką, a przy zmianie poziomu cofa się w głąb.
      (final Spot a, null) => a.moved(x: sideways ? goal[focus]!.x * t : 0, depth: sideways ? 0 : t * 0.5).faded(1 - first),
      (null, final Spot b) => b.moved(x: sideways ? base[target]!.x * (1 - t) : 0, depth: sideways ? 0 : (1 - t) * 0.5).faded(second),
      _ => throw StateError('Odzywka spoza obu układów'),
    };
  }
  return layout;
}
