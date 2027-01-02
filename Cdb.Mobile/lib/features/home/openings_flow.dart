import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../../ui/theme.dart';
import '../../ui/tiles.dart';

/// Wiersz: dwa otwarcia obok siebie, jedno na całą szerokość (`wide`) albo ostatnie, które nie ma pary.
typedef FlowRow = ({DigestCard first, DigestCard? second, bool wide});

/// Wysokość otwarcia w kolumnie albo na całej szerokości; `most` - patrz [FactCard.most].
typedef FactHeight = double Function(DigestCard card, {required bool wide, int? most});

/// Rozkład otwarć, który najlepiej wypełnia kartę, nie przekraczając jej wysokości i nie zmieniając kolejności.
///
/// Dopóki otwarcia mieszczą się jedno pod drugim, stoją w jednej kolumnie. Jeżeli nie - w dwóch, czytanych wierszami. Otwarcie,
/// którego tekst złamałby się w kolumnie, dostaje cały wiersz; przy nieparzystej liczbie dostaje go to, które ma najwięcej treści.
/// Otwarcia o wspólnym znaczeniu (`1♦♥♠`) rozdziela się na młodsze i starsze, ale tylko wtedy, gdy poprawia to wypełnienie. Gdy i to za mało, najpierw
/// ucinany jest opis systemu (`tight`), a potem same otwarcia (`most`).
class OpeningsFlow {
  const OpeningsFlow._(this.rows, this.height, {this.tight = false, this.most});

  factory OpeningsFlow.fit(List<DigestCard> cards, {required double room, required double tightRoom, required double gap, required FactHeight heightOf}) {
    final variants = _variants(cards);

    OpeningsFlow? single;
    for (final variant in variants) {
      final height = _stack([for (final card in variant) heightOf(card, wide: true)], gap);
      if (height <= room && (single == null || height > single.height)) {
        single = OpeningsFlow._([for (final card in variant) (first: card, second: null, wide: true)], height);
      }
    }
    final whole = single ?? _inRows(variants, room, gap, heightOf) ?? _inRows(variants, tightRoom, gap, heightOf, tight: true);
    if (whole != null) {
      return whole;
    }

    for (var most = cards.fold(1, (most, card) => max(most, card.meanings.length)); most > 0; most--) {
      final cut = _inRows(variants, tightRoom, gap, heightOf, tight: true, most: most);
      if (cut != null) {
        return cut;
      }
    }
    return _inRows([cards], double.infinity, gap, heightOf, tight: true, most: 1)!;
  }

  final List<FlowRow> rows;
  final double height;

  /// Czy opis systemu ma zostać ucięty do jednego wiersza.
  final bool tight;

  /// Ile znaczeń zostaje w każdym otwarciu, jeśli i one musiały zostać ucięte.
  final int? most;

  static double _stack(List<double> heights, double gap) => heights.fold(0.0, (a, b) => a + b) + gap * max(0, heights.length - 1);

  /// Najlepszy układ w dwóch kolumnach, który się mieści. Kolejno liczy się: jak najmniej pustych miejsc, złamanych otwarć,
  /// rozdzieleń i otwarć na całą szerokość, potem to, czy szerokie są te z największą treścią, a na końcu wysokość.
  static OpeningsFlow? _inRows(List<List<DigestCard>> variants, double room, double gap, FactHeight heightOf, {bool tight = false, int? most}) {
    OpeningsFlow? best;
    var bestCost = <double>[];

    for (final variant in variants) {
      final wide = [for (final card in variant) heightOf(card, wide: true, most: most)];
      final narrow = [for (final card in variant) heightOf(card, wide: false, most: most)];
      final breaks = [for (final card in variant) heightOf(card, wide: false) > heightOf(card, wide: true)];

      for (var mask = 0; mask < 1 << variant.length; mask++) {
        bool isWide(int index) => mask & (1 << index) != 0;
        final rows = <FlowRow>[];
        final heights = <double>[];
        var (holes, broken, wides, content) = (0, 0, 0, 0.0);

        for (var index = 0; index < variant.length; index++) {
          if (isWide(index)) {
            rows.add((first: variant[index], second: null, wide: true));
            heights.add(wide[index]);
            wides++;
            content += wide[index];
            continue;
          }
          final paired = index + 1 < variant.length && !isWide(index + 1);
          rows.add((first: variant[index], second: paired ? variant[index + 1] : null, wide: false));
          heights.add(paired ? max(narrow[index], narrow[index + 1]) : narrow[index]);
          broken += breaks[index] ? 1 : 0;
          if (paired) {
            index++;
            broken += breaks[index] ? 1 : 0;
          } else {
            holes++;
          }
        }

        final height = _stack(heights, gap);
        final cost = [holes.toDouble(), broken.toDouble(), variant.length.toDouble(), wides.toDouble(), -content, height];
        if (height <= room && (best == null || _less(cost, bestCost))) {
          best = OpeningsFlow._(rows, height, tight: tight, most: most);
          bestCost = cost;
        }
      }
    }
    return best;
  }

  static bool _less(List<double> a, List<double> b) {
    for (final (index, value) in a.indexed) {
      if (value != b[index]) {
        return value < b[index];
      }
    }
    return false;
  }

  /// Wszystkie układy wspólnych otwarć, od nierozdzielonych. To samo znaczenie wolno rozdzielić tylko na kolory młodsze i starsze.
  static List<List<DigestCard>> _variants(List<DigestCard> cards) {
    var variants = <List<DigestCard>>[[]];
    for (final card in cards) {
      final minors = card.calls.where((call) => call.color == 'Clubs' || call.color == 'Diamonds').toList();
      final majors = card.calls.where((call) => call.color == 'Hearts' || call.color == 'Spades').toList();
      variants = [
        for (final variant in variants) [...variant, card],
        if (minors.isNotEmpty && majors.isNotEmpty)
          for (final variant in variants) [...variant, card.withCalls(minors), card.withCalls(majors)],
      ];
    }
    return variants;
  }
}

class OpeningsView extends StatelessWidget {
  const OpeningsView(this.flow, {super.key, required this.cut});

  final OpeningsFlow flow;

  /// Czy uciąć to, co się nie mieści - rozwinięta karta ma miejsce na całość.
  final bool cut;

  Widget _fact(DigestCard card) => FactCard(card, most: cut ? flow.most : null);

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: Space.s3,
    children: [
      for (final (:first, :second, :wide) in flow.rows)
        if (wide)
          _fact(first)
        else
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: Space.s3,
            children: [
              Expanded(child: _fact(first)),
              Expanded(child: second == null ? const SizedBox() : _fact(second)),
            ],
          ),
    ],
  );
}
