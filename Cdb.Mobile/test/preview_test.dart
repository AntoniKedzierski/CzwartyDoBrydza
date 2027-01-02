import 'dart:convert';
import 'dart:io';

import 'package:cdb_client/features/bidding/model.dart';
import 'package:cdb_client/features/preview/auction_tree.dart';
import 'package:cdb_client/features/preview/bid_legend.dart';
import 'package:cdb_client/features/preview/tree_layout.dart';
import 'package:cdb_client/features/preview/tree_painter.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Podgląd na prawdziwym systemie z serwera.
void main() {
  late AuctionNode start;

  setUpAll(() {
    final text = File('../Cdb.Server/Seed/WJ Jassem.json').readAsStringSync().replaceFirst('\uFEFF', '');
    start = AuctionNode.start(normalizeSystem(jsonDecode(text) as Map<String, dynamic>));
  });

  AuctionNode after(List<String> calls) => calls.fold(start, (node, call) => node.next.firstWhere((next) => next.label == call));

  test('jedna odzywka na stole to jeden węzeł ze wszystkimi znaczeniami', () {
    expect(start.next.take(5).map((node) => node.label), ['1♣', '1♦', '1♥', '1♠', '1NT']);
    expect(after(['1♣']).meanings, hasLength(3));
    final labels = after(['1♣']).next.map((node) => node.label).toList();
    expect(labels.toSet(), hasLength(labels.length));
  });

  test('odzywek po wtrąceniu nie ma', () {
    for (final node in after(['1♣']).next) {
      expect(node.meanings.every((bid) => !bid.hasInterjection), isTrue);
    }
  });

  test('dalsza licytacja zawęża rękę partnera i odrzuca niepasujące znaczenia', () {
    final opening = after(['1♣']).opener;
    expect((opening.lower[0], opening.upper[0]), (12, 37));
    final rebid = after(['1♣', '1♥', '1NT']);
    expect((rebid.opener.lower[0], rebid.opener.upper[0]), (12, 14));
    // Mniej niż cztery karty w obu starszych, a razem trzynaście.
    expect(rebid.opener.upper.sublist(3), [3, 3]);
    expect(rebid.responder.lower[3], 4);
    expect(rebid.auction.map((node) => node.label), ['1♣', '1♥', '1NT']);
  });

  test('karty następnych odzywek nie nachodzą na siebie ani na wybraną i mieszczą się na ekranie', () {
    for (final size in const [Size(412, 735), Size(412, 780), Size(360, 640), Size(320, 430), Size(800, 1100)]) {
      final view = TreeView(size);
      void check(AuctionNode node, int depth) {
        final layout = layoutOf(node);
        final rects = [view.window, for (final next in node.next) view.rectOf(layout[next]!)];
        for (final (index, rect) in rects.indexed) {
          expect(rect.left >= 0 && rect.right <= size.width, isTrue, reason: '$size ${node.label}');
          for (final other in rects.skip(index + 1)) {
            expect(rect.deflate(0.5).overlaps(other.deflate(0.5)), isFalse, reason: '$size ${node.label}');
          }
        }
        if (depth > 0) {
          for (final next in node.next) {
            check(next, depth - 1);
          }
        }
      }

      check(start, 3);
    }
  });

  test('następne odzywki stoją jak w bidding boxie, także gdy jest ich mało', () {
    final focus = after(['1♣', '2♥']);
    final layout = layoutOf(focus);
    Spot spot(String label) => layout[focus.next.firstWhere((node) => node.label == label)]!;
    expect(focus.next.map((node) => node.label), containsAll(['2♠', '2NT', '3♥', '3♠']));
    double column(String label) => spot(label).x / spot(label).size;
    expect(column('2♠'), closeTo(column('3♠'), 0.01));
    expect(column('2NT'), greaterThan(column('2♠')));
    expect(column('3♥'), lessThan(column('3♠')));
    expect(spot('2♠').depth, spot('2NT').depth);
    expect(spot('3♥').depth, greaterThan(spot('2♠').depth));
  });

  test('poziom wybranej stoi w jednej linii i jest sporo mniejszy, a najbliższe sąsiadki mają w oddali swoje wachlarze', () {
    const size = Size(412, 735);
    final view = TreeView(size);
    final focus = after(['1♣', '1♥', '1NT']);
    final layout = layoutOf(focus);
    for (final mate in focus.parent!.next.where((node) => node != focus)) {
      final rect = view.rectOf(layout[mate]!);
      expect(rect.center.dy, closeTo(view.window.center.dy, 0.01));
      expect(rect.height, lessThan(view.window.height * 0.7));
      expect(layout[mate]!.opacity, 0.8);

      final near = (mate.index - focus.index).abs() == 1;
      for (final next in mate.next) {
        expect(layout[next]?.opacity, near ? 0.4 : null);
        if (near) {
          final small = view.rectOf(layout[next]!);
          expect(small.width, lessThan(view.rectOf(layout[focus.next.first]!).width / 2));
          expect(small.left >= 0 && small.right <= size.width, isTrue, reason: next.label);
        }
      }
    }
    // Poza tym nic: ani dalszych poziomów, ani innych gałęzi.
    final seen = layout.entries.where((entry) => entry.value.opacity > 0).map((entry) => entry.key);
    expect(seen.every((node) => node == focus || node.parent == focus || node.parent == focus.parent || node.parent!.parent == focus.parent), isTrue);
  });

  test('spis znaczeń: najniższa na górze, nic nie nachodzi, a każda odzywka daje się wyprowadzić spod palca', () {
    const above = 440.0;
    for (final (area, scaler) in [
      (const Rect.fromLTRB(16, -45, 396, 787), TextScaler.noScaling),
      (const Rect.fromLTRB(16, -45, 304, 480), const TextScaler.linear(1.5)),
    ]) {
      void check(AuctionNode node, int depth) {
        if (node.next.isNotEmpty) {
          final legend = BidLegend(node.next, area: area, above: above, style: const TextStyle(fontSize: 16), scaler: scaler);
          expect(legend.nodes, node.next);
          double center(AuctionNode next) => legend.rowOf(next)!.card.center.dy;
          for (final next in node.next.skip(1)) {
            expect(center(next), greaterThan(center(node.next[next.index - 1]) + 20), reason: node.label);
          }
          final first = center(node.next.first);
          expect(legend.rowOf(node.next.first)!.text.dy, greaterThanOrEqualTo(area.top - 0.5));
          legend.scrollBy(-5000);
          expect(center(node.next.last), lessThan(above), reason: node.label);
          legend.scrollBy(9000);
          expect(center(node.next.first), first);
          legend.dispose();
        }
        if (depth > 0) {
          for (final next in node.next) {
            check(next, depth - 1);
          }
        }
      }

      check(start, 2);
    }
  });

  test('w trakcie ruchu duży wachlarz jest najwyżej jeden, a ruch zaczyna się i kończy dokładnie w swoich układach', () {
    final view = TreeView(const Size(412, 735));
    void travel(AuctionNode from, AuctionNode to) {
      final (base, goal) = (layoutOf(from), layoutOf(to));
      // Karty, które należą do ruszającej się gałęzi, a nie do samego wachlarza.
      bool belongs(AuctionNode node) => node == from || node == to || node.parent == from.parent || node.parent == to.parent;
      for (var step = 0; step <= 20; step++) {
        final layout = layoutBetween(from, to, base, goal, step / 20);
        bool large(AuctionNode node) => node.next.any((next) {
          final spot = layout[next];
          return !belongs(next) && spot != null && spot.opacity > 0.45 && view.rectOf(spot).width > 30;
        });
        expect(large(from) && large(to), isFalse, reason: '${from.label} → ${to.label}, krok $step');
      }
      bool same(TreeLayout a, TreeLayout b) => a.entries.every((entry) => entry.value.opacity == 0 || entry.value.near(b[entry.key]!));
      expect(same(base, layoutBetween(from, to, base, goal, 0)), isTrue);
      expect(same(goal, layoutBetween(from, to, base, goal, 1)), isTrue);
    }

    travel(after(['1♣']), after(['1♦']));
    travel(after(['1♣']), after(['1NT']));
    travel(after(['1♣']), after(['1♣', '1♥']));
    travel(after(['1♣', '1♥']), after(['1♣']));
    travel(after(['1♣']), after(['1♦', '1♥']));
    travel(after(['1♣', '1♥', '1NT', '2♣']), after(['1♣']));
    travel(after(['1♣', '1♥', '1NT', '2♣']), start);
  });
}
