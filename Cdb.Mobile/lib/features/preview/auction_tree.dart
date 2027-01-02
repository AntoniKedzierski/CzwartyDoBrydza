import 'dart:math';

import '../../core/models.dart';
import '../bidding/model.dart';
import '../bidding/rules.dart';

/// Co wiadomo o ręce: dolne i górne granice w kolejności [rangeFields] - punkty, trefle, kara, kiery, piki.
class HandRange {
  const HandRange(this.lower, this.upper);

  static const most = [37, 13, 13, 13, 13];
  static const any = HandRange([0, 0, 0, 0, 0], most);

  final List<int> lower;
  final List<int> upper;

  /// Ręka po tej odzywce albo `null`, jeśli przeczy ona temu, co gracz już powiedział.
  HandRange? narrow(BidNode bid) {
    final (low, high) = ([...lower], [...upper]);
    for (final (index, field) in rangeFields.indexed) {
      if (bid.fields[field] case final Map<dynamic, dynamic> range) {
        low[index] = max(low[index], asInt(range['lower']) ?? 0);
        high[index] = min(high[index], asInt(range['upper']) ?? most[index]);
      }
    }

    // Kart jest trzynaście: długi kolor skraca pozostałe, a krótkie go wydłużają.
    final (lowest, highest) = ([...low], [...high]);
    for (var suit = 1; suit < low.length; suit++) {
      int others(List<int> counts) => counts.skip(1).fold(0, (sum, count) => sum + count) - counts[suit];
      lowest[suit] = max(low[suit], 13 - others(high));
      highest[suit] = min(high[suit], 13 - others(low));
    }
    final possible = [for (var index = 0; index < low.length; index++) lowest[index] <= highest[index]];
    return possible.contains(false) ? null : HandRange(lowest, highest);
  }

  /// Najciaśniejsze granice, w których mieszczą się obie ręce.
  HandRange or(HandRange other) => HandRange(
    [for (final (index, value) in lower.indexed) min(value, other.lower[index])],
    [for (final (index, value) in upper.indexed) max(value, other.upper[index])],
  );
}

/// Jedno znaczenie dotychczasowej licytacji: ostatnia odzywka i ręce obu graczy, które do niego pasują.
typedef _Line = ({BidNode bid, HandRange opener, HandRange responder});

/// Odzywka tak, jak widać ją na stole. System ma osobny węzeł na każde znaczenie 1♣, a tu jest jedno 1♣ ze wszystkimi znaczeniami,
/// które nie przeczą wcześniejszej licytacji. Przeciwnicy pasują: odzywek po wtrąceniu tu nie ma.
class AuctionNode {
  AuctionNode._(this._system, this._lines, this.parent, this.index);

  /// Początek licytacji, przed otwarciem.
  factory AuctionNode.start(EditableSystem system) => AuctionNode._(system, const [], null, 0);

  final EditableSystem _system;
  final List<_Line> _lines;

  /// Poprzednia odzywka, a przy początku licytacji - nic.
  final AuctionNode? parent;

  /// Która to z kolei odzywka poprzedniej.
  final int index;

  bool get isStart => parent == null;
  late final String type = isStart ? 'Start' : _lines.first.bid.type ?? 'Submit';
  late final String color = isStart ? 'NoColor' : _lines.first.bid.color ?? 'NoColor';
  late final int? value = isStart ? null : _lines.first.bid.value;
  bool get isSubmit => type == 'Submit';
  late final bool byOpener = !isStart && _lines.first.bid.openerBid;

  late final List<BidNode> meanings = [for (final line in _lines) line.bid].fold([], (unique, bid) {
    if (!unique.any((other) => _sameMeaning(other, bid))) {
      unique.add(bid);
    }
    return unique;
  });

  late final HandRange opener = isStart ? HandRange.any : _lines.map((line) => line.opener).reduce((a, b) => a.or(b));
  late final HandRange responder = isStart ? HandRange.any : _lines.map((line) => line.responder).reduce((a, b) => a.or(b));

  /// Następne odzywki, od najniższej; pas i kontry przed nimi. Liczone dopiero, gdy ktoś tu zajrzy.
  late final List<AuctionNode> next = _next();

  /// Odzywki od otwarcia do tej włącznie.
  List<AuctionNode> get auction => isStart ? [] : [...parent!.auction, this];

  String get label => switch (type) {
    'Start' => 'Start',
    'Pass' => 'Pas',
    'Double' => 'Kontra',
    'Redouble' => 'Rekontra',
    _ => '$value${const {'Clubs': '♣', 'Diamonds': '♦', 'Hearts': '♥', 'Spades': '♠', 'NoTrump': 'NT'}[color] ?? ''}',
  };

  int get _rank => switch (type) {
    'Pass' => -3,
    'Double' => -2,
    'Redouble' => -1,
    _ => (value ?? 0) * 5 + bidSuits.indexOf(color),
  };

  List<AuctionNode> _next() {
    final calls = <String, List<_Line>>{};
    void add(BidNode bid, HandRange opener, HandRange responder) {
      final hand = (bid.openerBid ? opener : responder).narrow(bid);
      if (!bid.isDisabled && !bid.hasInterjection && hand != null) {
        calls.putIfAbsent('${bid.type ?? 'Submit'} ${bid.value} ${bid.color}', () => []).add((
          bid: bid,
          opener: bid.openerBid ? hand : opener,
          responder: bid.openerBid ? responder : hand,
        ));
      }
    }

    if (isStart) {
      for (final root in _system.roots.where((root) => root.name?.trim() == defaultRootNames.first)) {
        for (final bid in root.bids) {
          add(bid, opener, responder);
        }
      }
    }
    for (final line in _lines) {
      for (final bid in _continuation(line.bid)) {
        add(bid, line.opener, line.responder);
      }
    }

    final groups = calls.values.toList()..sort((a, b) => AuctionNode._(_system, a, this, 0)._rank.compareTo(AuctionNode._(_system, b, this, 0)._rank));
    return [for (final (index, lines) in groups.indexed) AuctionNode._(_system, lines, this, index)];
  }

  /// Odzywka bez własnego ciągu dalszego może wskazywać inną, od której licytacja idzie dalej.
  List<BidNode> _continuation(BidNode bid) {
    final target = bid.nextBids.isEmpty ? findNodeById(_system, bid.continuationNodeId) : null;
    return target == null ? bid.nextBids : childrenAt(_system, target);
  }

  static bool _sameMeaning(BidNode a, BidNode b) => a.condition == b.condition && a.convention == b.convention && a.description == b.description;
}

/// Kolory od najniższego - kolejność licytacji.
const bidSuits = ['Clubs', 'Diamonds', 'Hearts', 'Spades', 'NoTrump'];
