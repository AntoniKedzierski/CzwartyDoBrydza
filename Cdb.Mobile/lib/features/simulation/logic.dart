import 'dart:math';

import '../../core/models.dart';
import '../practice/choices.dart';

// --- rozdawanie ---

/// Rozdania powstają w aplikacji (serwer tylko licytuje), więc przebieg da się odtworzyć z tego, co wysłano. Ziarno czyni całą
/// serię powtarzalną - tym samym algorytmem co klient webowy, więc to samo ziarno daje tu i tam te same rozdania.
List<Json> generateDeals(int count, [String? seed]) {
  final random = seed == null || seed.isEmpty ? _systemRandom : Mulberry32(hashSeed(seed)).next;
  return [for (var index = 0; index < count; index++) _generateDeal(playerPositions[index % playerPositions.length], random)];
}

final _secure = Random();
double _systemRandom() => _secure.nextDouble();

Json _generateDeal(String dealer, double Function() random) {
  final deck = [
    for (final color in cardColors)
      for (final value in cardValues) SimulationCard(value, color),
  ];
  // Fisher-Yates: każda permutacja talii jest tak samo prawdopodobna.
  for (var i = deck.length - 1; i > 0; i--) {
    final j = (random() * (i + 1)).floor();
    final swap = deck[i];
    deck[i] = deck[j];
    deck[j] = swap;
  }
  return {
    'dealer': dealer,
    'hands': [
      for (var index = 0; index < playerPositions.length; index++)
        {'position': playerPositions[index], 'cards': deck.sublist(index * 13, (index + 1) * 13).map((card) => card.toJson()).toList()},
    ],
  };
}

/// `Math.imul` z JavaScriptu: mnożenie 32-bitowe, liczone na połówkach, żeby wyszło tak samo w przeglądarce i na telefonie.
int imul(int a, int b) {
  final aHi = (a >> 16) & 0xffff;
  final aLo = a & 0xffff;
  final bHi = (b >> 16) & 0xffff;
  final bLo = b & 0xffff;
  final result = (aLo * bLo + (((aHi * bLo + aLo * bHi) << 16) & 0xffffffff)) & 0xffffffff;
  return result >= 0x80000000 ? result - 0x100000000 : result;
}

/// FNV-1a: dowolne ziarno tekstowe na stabilny stan 32-bitowy.
int hashSeed(String seed) {
  var hash = 0x811c9dc5;
  for (final unit in seed.codeUnits) {
    hash = (hash ^ unit) & 0xffffffff;
    hash = imul(hash, 0x01000193) & 0xffffffff;
  }
  return hash;
}

/// Mulberry32 - mały, szybki i wystarczający do powtarzalnego tasowania.
class Mulberry32 {
  Mulberry32(this._state);

  int _state;

  double next() {
    _state = (_state + 0x6d2b79f5) & 0xffffffff;
    var t = imul(_state ^ (_state >> 15), 1 | _state) & 0xffffffff;
    t = ((t + imul(t ^ (t >> 7), 61 | t)) & 0xffffffff) ^ t;
    t &= 0xffffffff;
    return ((t ^ (t >> 14)) & 0xffffffff) / 4294967296;
  }
}

// --- po partii ---

const _rotation = ['None', 'NorthSouth', 'EastWest', 'Both'];

/// Kto jest po partii w danym rozdaniu - z numeru rozdania, jak na turnieju. `index` liczony od zera.
String vulnerabilityOf(int index) => _rotation[((index % 4) + 4) % 4];

const pairLabels = {'NorthSouth': 'NS', 'EastWest': 'EW'};

// --- sortowanie ---

enum SortKey {
  deal('Kolejność rozdań'),
  contract('Wysokość kontraktu'),
  points('Punkty pary'),
  contractThenPoints('Kontrakt, potem punkty'),
  pointsThenContract('Punkty, potem kontrakt');

  const SortKey(this.label);

  final String label;
}

enum SortDirection {
  desc('Malejąco'),
  asc('Rosnąco');

  const SortDirection(this.label);

  final String label;
}

/// Wysokość, od której kontrakt jest końcówką: 3NT, 4 w starszym, 5 w młodszym.
const gameLevels = {'NoTrump': 3, 'Spades': 4, 'Hearts': 4, 'Diamonds': 5, 'Clubs': 5};

bool makesGame(SimulationContract contract) {
  final value = contract.value;
  if (contract.passed || value == null) {
    return false;
  }
  final required = gameLevels[contract.color];
  return required != null && value >= required;
}

/// Sortuje kopię; rozdania przepasowane zawsze są najniżej.
List<SimulationDealResult> sortDeals(List<SimulationDealResult> deals, SortKey key, SortDirection direction) {
  final indexed = [for (final deal in deals) (deal, deal.index)];
  if (key == SortKey.deal) {
    indexed.sort((left, right) => left.$2.compareTo(right.$2));
    final ordered = indexed.map((entry) => entry.$1).toList();
    return direction == SortDirection.asc ? ordered : ordered.reversed.toList();
  }

  final sign = direction == SortDirection.asc ? 1 : -1;
  indexed.sort((left, right) {
    final result = sign * _compare(left.$1, right.$1, key);
    return result != 0 ? result : left.$2.compareTo(right.$2);
  });
  return indexed.map((entry) => entry.$1).toList();
}

int _compare(SimulationDealResult left, SimulationDealResult right, SortKey key) {
  int byContract() => _contractRank(left).compareTo(_contractRank(right));
  int byPoints() => _pairPoints(left).compareTo(_pairPoints(right));
  switch (key) {
    case SortKey.contract:
      return byContract();
    case SortKey.points:
      return byPoints();
    case SortKey.contractThenPoints:
      final first = byContract();
      return first != 0 ? first : byPoints();
    default:
      final first = byPoints();
      return first != 0 ? first : byContract();
  }
}

const _rankOrder = {'Clubs': 0, 'Diamonds': 1, 'Hearts': 2, 'Spades': 3, 'NoTrump': 4};

int _contractRank(SimulationDealResult deal) {
  final value = deal.contract.value;
  if (deal.contract.passed || value == null) {
    return -1;
  }
  return value * 10 + (_rankOrder[deal.contract.color] ?? 0);
}

int _pairPoints(SimulationDealResult deal) => deal.contract.pairPoints ?? -1;

// --- filtry ---

enum SideFilter {
  any('Dowolna licytacja'),
  oneSide('Licytacja jednostronna'),
  twoSide('Licytacja dwustronna');

  const SideFilter(this.label);

  final String label;
}

/// Filtry wysokości kontraktu, niezależne od tego, kto licytował. Łączone przez „i".
enum GameFilter {
  game('Partie'),
  gameWithPoints('Partie z pokryciem'),
  gameWithoutPoints('Partie bez pokrycia'),
  pointsWithoutGame('Pokrycie bez partii'),
  errors('Błędy'),
  anyGame('Partie i szlemy'),
  slam('Szlemiki i szlemy (6+)'),
  grandSlam('Szlemy (7)');

  const GameFilter(this.label);

  final String label;
}

class DealFilters {
  const DealFilters({this.bid = '', this.side = SideFilter.any, this.games = const [], this.opening = '', this.convention = '', this.defence = ''});

  final String bid;
  final SideFilter side;
  final List<GameFilter> games;
  final String opening;
  final String convention;
  final String defence;

  DealFilters copyWith({String? bid, SideFilter? side, List<GameFilter>? games, String? opening, String? convention, String? defence}) => DealFilters(
    bid: bid ?? this.bid,
    side: side ?? this.side,
    games: games ?? this.games,
    opening: opening ?? this.opening,
    convention: convention ?? this.convention,
    defence: defence ?? this.defence,
  );

  /// Ile ograniczeń naprawdę obowiązuje - licznik na wyzwalaczu, który je schował.
  int get activeCount =>
      (bid.trim().isEmpty ? 0 : 1) +
      (side == SideFilter.any ? 0 : 1) +
      games.length +
      (opening.isEmpty ? 0 : 1) +
      (convention.isEmpty ? 0 : 1) +
      (defence.isEmpty ? 0 : 1);
}

const _gameRequirements = {'NoTrump': (25, null), 'Spades': (24, 8), 'Hearts': (24, 8), 'Diamonds': (27, 9), 'Clubs': (27, 9)};

/// Każdy filtr musi być spełniony: wybór jest koniunkcją. Pusty niczego nie ogranicza.
List<SimulationDealResult> filterDeals(List<SimulationDealResult> deals, DealFilters filters) {
  final wanted = parseBid(filters.bid);
  return deals.where((deal) {
    final bidding = deal.bidding;
    return _matchesSide(bidding, filters.side) &&
        filters.games.every((game) => _matchesGame(deal, game)) &&
        _matchesBid(bidding, wanted) &&
        (filters.opening.isEmpty || bidding.where((bid) => bid.type != 'Pass').firstOrNull?.nodeId == filters.opening) &&
        (filters.convention.isEmpty || bidding.any((bid) => conventionKey(bid.convention) == filters.convention)) &&
        (filters.defence.isEmpty || bidding.any((bid) => bid.nodeId == filters.defence));
  }).toList();
}

bool _matchesSide(List<SimulationBid> bidding, SideFilter filter) {
  final pairs = {
    for (final bid in bidding)
      if (bid.type == 'Submit') playerPositions.indexOf(bid.bidder) % 2,
  };
  return switch (filter) {
    SideFilter.oneSide => pairs.length <= 1,
    SideFilter.twoSide => pairs.length == 2,
    SideFilter.any => true,
  };
}

bool _matchesGame(SimulationDealResult deal, GameFilter filter) {
  final contract = deal.contract;
  final game = makesGame(contract) && !_atLeastLevel(contract, 6);
  return switch (filter) {
    GameFilter.game => game,
    GameFilter.gameWithPoints => game && _hasGameValues(contract),
    GameFilter.gameWithoutPoints => game && !_hasGameValues(contract),
    GameFilter.pointsWithoutGame => !makesGame(contract) && _hasGameValues(contract),
    GameFilter.errors => (deal.error ?? '').isNotEmpty,
    GameFilter.anyGame => makesGame(contract),
    GameFilter.slam => _atLeastLevel(contract, 6),
    GameFilter.grandSlam => _atLeastLevel(contract, 7),
  };
}

bool _hasGameValues(SimulationContract contract) {
  final requirement = _gameRequirements[contract.color];
  final points = contract.pairPoints;
  if (contract.passed || requirement == null || points == null) {
    return false;
  }
  final trumps = contract.trumpCount ?? 0;
  return points >= requirement.$1 && (requirement.$2 == null || trumps >= requirement.$2!);
}

bool _atLeastLevel(SimulationContract contract, int level) {
  final value = contract.value;
  return !contract.passed && value != null && value >= level;
}

class BidQuery {
  const BidQuery(this.type, this.color, this.value);

  final String type;
  final String color;
  final int? value;
}

const _searchColors = {
  'c': 'Clubs',
  't': 'Clubs',
  '♣': 'Clubs',
  'd': 'Diamonds',
  'k': 'Diamonds',
  '♦': 'Diamonds',
  '♢': 'Diamonds',
  'h': 'Hearts',
  '♥': 'Hearts',
  '♡': 'Hearts',
  's': 'Spades',
  'p': 'Spades',
  '♠': 'Spades',
  'nt': 'NoTrump',
  'n': 'NoTrump',
  'ba': 'NoTrump',
};

/// `1NT`, `2h`, `x`, `pass`. Sama wysokość (`3`) pasuje do każdej odzywki na tej wysokości, sam kolor (`nt`) - do każdej wysokości.
BidQuery? parseBid(String term) {
  final text = term.trim().toLowerCase();
  if (text.isEmpty) {
    return null;
  }
  if (text == 'pass' || text == 'pas' || text == 'p') {
    return const BidQuery('Pass', 'NoColor', null);
  }
  if (text == 'x' || text == 'db' || text == 'ktr') {
    return const BidQuery('Double', 'NoColor', null);
  }
  if (text == 'xx' || text == 'rdb' || text == 'rktr') {
    return const BidQuery('Redouble', 'NoColor', null);
  }

  final match = RegExp(r'^([1-7])?\s*(.*)$').firstMatch(text);
  if (match == null) {
    return null;
  }
  final level = match[1];
  final rest = match[2] ?? '';
  final color = rest.isEmpty ? null : _searchColors[rest];
  if (level == null && color == null) {
    return null;
  }
  return BidQuery('Submit', color ?? 'NoColor', level == null ? null : int.parse(level));
}

bool _matchesBid(List<SimulationBid> bidding, BidQuery? query) =>
    query == null ||
    bidding.any((bid) => bid.type == query.type && (query.color == 'NoColor' || bid.color == query.color) && (query.value == null || bid.value == query.value));
