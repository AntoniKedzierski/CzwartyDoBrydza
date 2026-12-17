import 'dart:math';

import '../../core/models.dart';
import 'model.dart';

// --- wtrącenia ---

enum InterjectionKind { submit, double, clear, empty }

class InterjectionOption {
  const InterjectionOption(this.kind, this.bid, this.available);

  final InterjectionKind kind;
  final InterjectionBid? bid;

  /// Fałsz, kiedy przepisy nie pozwalają przeciwnikowi na tę odzywkę w tym miejscu sekwencji.
  final bool available;
}

/// Odzywka, dla której wybiera się wtrącenie - liczy się tylko, czym jest.
class InterjectedCall {
  const InterjectedCall(this.type, this.color, this.value);

  factory InterjectedCall.of(BidNode node) => InterjectedCall(node.type, node.color, node.value);

  final String? type;
  final String? color;
  final int? value;
}

const _pickerColors = ['Clubs', 'Diamonds', 'Hearts', 'Spades', 'NoTrump'];

int _colorRank(String? color) => _pickerColors.indexOf(color ?? 'NoColor');

bool _outbids(InterjectionBid candidate, InterjectionBid? current) {
  if (current == null) {
    return true;
  }
  final candidateValue = candidate.value ?? 0;
  final currentValue = current.value ?? 0;
  return candidateValue > currentValue || (candidateValue == currentValue && _colorRank(candidate.color) > _colorRank(current.color));
}

/// Najwyższa odzywka `Submit` powiedziana przed wtrąceniem - razem z wtrąceniami przodków, bo to ta sama licytacja. Przodek z
/// kilkoma wtrąceniami to kilka licytacji; bierze się najniższe, więc komórka zostaje otwarta, póki choć jedna na nią pozwala.
InterjectionBid? highestBidBefore(List<BidNode> ancestors) {
  InterjectionBid? highest;
  for (final ancestor in ancestors) {
    final lowestInterjection = ancestor.interjections.where((interjection) => interjection.type == 'Submit').firstOrNull;
    for (final candidate in [_toInterjectionBid(InterjectedCall.of(ancestor)), lowestInterjection]) {
      if (candidate != null && candidate.type == 'Submit' && _outbids(candidate, highest)) {
        highest = candidate;
      }
    }
  }
  return highest;
}

InterjectionBid _toInterjectionBid(InterjectedCall call) =>
    InterjectionBid(type: call.type ?? 'Submit', color: call.color ?? 'NoColor', value: call.value ?? 0);

bool canInterjectSubmit(List<BidNode> ancestors, InterjectedCall call, int value, String color) {
  final interjection = InterjectionBid(type: 'Submit', color: color, value: value);
  if (!_outbids(interjection, highestBidBefore(ancestors))) {
    return false;
  }
  return switch (call.type ?? 'Submit') {
    'Submit' => _outbids(_toInterjectionBid(call), interjection),
    'Redouble' => false,
    _ => true,
  };
}

/// Kontra jest legalna tylko po odzywce `Submit` rodzica i tylko dla odzywki, która sama kontrą nie jest.
bool canInterjectDouble(List<BidNode> ancestors, InterjectedCall call) => ancestors.isNotEmpty && ancestors.last.type == 'Submit' && call.type != 'Double';

bool isInterjectionLegal(List<BidNode> ancestors, InterjectedCall call, InterjectionBid interjection) =>
    interjection.type == 'Double' ? canInterjectDouble(ancestors, call) : canInterjectSubmit(ancestors, call, interjection.value ?? 0, interjection.color);

/// Siatka wybieraka 8 × 5: siedem rzędów wysokości, potem rząd z kontrą i przyciskiem czyszczenia.
List<InterjectionOption> interjectionOptions(List<BidNode> ancestors, InterjectedCall call) => [
  for (var value = 1; value <= 7; value++)
    for (final color in _pickerColors)
      InterjectionOption(
        InterjectionKind.submit,
        InterjectionBid(type: 'Submit', color: color, value: value),
        canInterjectSubmit(ancestors, call, value, color),
      ),
  InterjectionOption(InterjectionKind.double, const InterjectionBid(type: 'Double'), canInterjectDouble(ancestors, call)),
  const InterjectionOption(InterjectionKind.empty, null, false),
  const InterjectionOption(InterjectionKind.empty, null, false),
  const InterjectionOption(InterjectionKind.empty, null, false),
  const InterjectionOption(InterjectionKind.clear, null, true),
];

// --- zakresy ---

const rangeFields = ['pointsRange', 'clubsCardRange', 'diamondsCardRange', 'heartsCardRange', 'spadesCardRange'];

class Range {
  const Range(this.lower, this.upper);

  final int? lower;
  final int? upper;
}

/// Zakresy obiecane wcześniej przez tego samego gracza, po jednym na pole.
typedef InheritedRanges = Map<String, Range>;

Range? _rangeOf(BidNode node, String field) {
  final raw = node.fields[field];
  return raw is Map ? Range(asInt(raw['lower']), asInt(raw['upper'])) : null;
}

Range? _narrow(Range? accumulated, Range? range) {
  final lower = range?.lower;
  final upper = range?.upper;
  if (lower == null && upper == null) {
    return accumulated;
  }
  final previous = accumulated ?? const Range(null, null);
  return Range(
    previous.lower == null ? lower : (lower == null ? previous.lower : max(previous.lower!, lower)),
    previous.upper == null ? upper : (upper == null ? previous.upper : min(previous.upper!, upper)),
  );
}

/// Przecięcie zakresów przodków tego samego gracza (drzewo przeplata otwierającego i odpowiadającego). Sama odzywka się nie liczy.
InheritedRanges inheritedRanges(EditableSystem system, NodePath? target) {
  final inherited = <String, Range>{};
  if (target == null || target.path.isEmpty || target.rootIndex < 0 || target.rootIndex >= system.roots.length) {
    return inherited;
  }

  final ancestors = <BidNode>[];
  var nodes = system.roots[target.rootIndex].bids;
  for (final index in target.path) {
    if (index < 0 || index >= nodes.length) {
      return inherited;
    }
    ancestors.add(nodes[index]);
    nodes = nodes[index].nextBids;
  }

  final current = ancestors.removeLast();
  for (final ancestor in ancestors) {
    if (ancestor.openerBid != current.openerBid) {
      continue;
    }
    for (final field in rangeFields) {
      final narrowed = _narrow(inherited[field], _rangeOf(ancestor, field));
      if (narrowed != null) {
        inherited[field] = narrowed;
      }
    }
  }
  return inherited;
}

InheritedRanges narrowInto(InheritedRanges promised, BidNode node) {
  final next = <String, Range>{...promised};
  for (final field in rangeFields) {
    final narrowed = _narrow(promised[field], _rangeOf(node, field));
    if (narrowed != null) {
      next[field] = narrowed;
    }
  }
  return next;
}

/// Odzywka, której nie da się powiedzieć: któryś jej zakres nie ma części wspólnej z tym, co gracz już obiecał.
bool contradictsPromised(InheritedRanges promised, BidNode node) => rangeFields.any((field) {
  final merged = _narrow(promised[field], _rangeOf(node, field));
  return merged != null && merged.lower != null && merged.upper != null && merged.lower! > merged.upper!;
});

String? placeholderFor(Range? inherited, String bound) {
  final value = bound == 'lower' ? inherited?.lower : inherited?.upper;
  return value?.toString();
}

/// Wartość poza obiecanym oknem albo para odwrócona - pole dostaje czerwoną ramkę.
bool conflicts(Range? inherited, Json? range, String bound) {
  final value = asInt(range?[bound]);
  if (value == null) {
    return false;
  }
  final lower = asInt(range?['lower']);
  final upper = asInt(range?['upper']);
  if (lower != null && upper != null && lower > upper) {
    return true;
  }
  if (inherited == null) {
    return false;
  }
  return (inherited.lower != null && value < inherited.lower!) || (inherited.upper != null && value > inherited.upper!);
}

// --- odczyt zakresów z opisu ---

const _suitFields = {'tr': 'clubsCardRange', 'ka': 'diamondsCardRange', 'ki': 'heartsCardRange', 'pi': 'spadesCardRange'};

/// `ka` nie może połknąć „kart", „kartowy" ani „karty" - te liczą karty, a nie nazywają kar.
const _suitMarkers = r'tr|ka(?!rt)|ki|pi';
const _dash = r'[-–—]';

final _pointsPatterns = <(RegExp, Json Function(RegExpMatch))>[
  (RegExp('(\\d+)\\s*$_dash\\s*(\\d+)\\s*pc\\b', caseSensitive: false), (match) => {'lower': int.parse(match[1]!), 'upper': int.parse(match[2]!)}),
  (RegExp(r'(\d+)\s*\+\s*pc\b', caseSensitive: false), (match) => {'lower': int.parse(match[1]!), 'upper': null}),
  // „Poniżej N PC" nazywa granicę, a nie ją wyklucza: N albo mniej.
  (RegExp(r'poni[żz]ej\s+(\d+)\s*pc\b', caseSensitive: false), (match) => {'lower': null, 'upper': int.parse(match[1]!)}),
];

final _suitPatterns = <(RegExp, Map<String, int> Function(int count))>[
  (RegExp('(\\d+)\\s*\\+\\s*($_suitMarkers)', caseSensitive: false), (count) => {'lower': count}),
  (RegExp('brak\\s+(\\d+)\\s*($_suitMarkers)', caseSensitive: false), (count) => {'upper': max(0, count - 1)}),
  (RegExp('dok[łl]adnie\\s+(\\d+)\\s*($_suitMarkers)', caseSensitive: false), (count) => {'lower': count, 'upper': count}),
];

/// Punkty i długości kolorów odczytane z opisu odzywki - tylko to, co dało się odczytać. Zakres równy temu, co gracz już obiecał,
/// jest pomijany: powtarzałby wprost to, co sekwencja i tak mówi.
Json readCondition(String text, InheritedRanges inherited) {
  final found = <String, Json>{};
  final suits = <String, Map<String, int?>>{};

  for (final section in text.split(',')) {
    if (!found.containsKey('pointsRange')) {
      for (final (pattern, read) in _pointsPatterns) {
        final match = pattern.firstMatch(section);
        if (match != null) {
          found['pointsRange'] = read(match);
          break;
        }
      }
    }

    for (final (pattern, read) in _suitPatterns) {
      for (final match in pattern.allMatches(section)) {
        final marker = match[2]!.toLowerCase();
        final current = suits[marker] ?? {'lower': null, 'upper': null};
        suits[marker] = {...current, ...read(int.parse(match[1]!))};
      }
    }
  }

  for (final entry in suits.entries) {
    final field = _suitFields[entry.key];
    if (field != null) {
      found[field] = {'lower': entry.value['lower'], 'upper': entry.value['upper']};
    }
  }

  final patch = <String, dynamic>{};
  for (final field in rangeFields) {
    final range = found[field];
    final promised = inherited[field];
    if (range != null && !(promised != null && asInt(range['lower']) == promised.lower && asInt(range['upper']) == promised.upper)) {
      patch[field] = range;
    }
  }
  return patch;
}

// --- czyszczenie nieosiągalnych ---

class CleanupResult {
  const CleanupResult(this.system, this.removed, this.relaxed);

  final EditableSystem system;

  /// Usunięte odzywki, razem ze wszystkim, co pod nimi wisiało.
  final int removed;

  /// Wyczyszczone górne limity, które leżały powyżej obiecanych i niczego nie zawężały.
  final int relaxed;
}

class _Promised {
  const _Promised(this.opener, this.responder);

  final InheritedRanges opener;
  final InheritedRanges responder;

  InheritedRanges of(bool opener) => opener ? this.opener : responder;

  _Promised withSide(bool opener, InheritedRanges ranges) => opener ? _Promised(ranges, responder) : _Promised(this.opener, ranges);
}

/// Porządkuje poddrzewo pod `target`: zbędne górne limity są czyszczone, a odzywki sprzeczne z obietnicą znikają razem z dalszym
/// ciągiem. Dolnych limitów nie rusza. Bez zaznaczenia czyści cały system.
CleanupResult removeUnreachable(EditableSystem system, NodePath? target) {
  if (target == null) {
    var result = CleanupResult(system, 0, 0);
    for (var rootIndex = 0; rootIndex < system.roots.length; rootIndex++) {
      final cleaned = removeUnreachable(result.system, NodePath(rootIndex, const []));
      result = CleanupResult(cleaned.system, result.removed + cleaned.removed, result.relaxed + cleaned.relaxed);
    }
    return result;
  }

  final container = isFolderPath(target) ? parentPath(target) : target;
  final (children, removed, relaxed) = _prune(childrenAt(system, container), _promisedAt(system, container));
  if (removed == 0 && relaxed == 0) {
    return CleanupResult(system, 0, 0);
  }
  return CleanupResult(updateChildrenAt(system, container, (_) => children), removed, relaxed);
}

(List<BidNode>, int, int) _prune(List<BidNode> children, _Promised promised) {
  final kept = <BidNode>[];
  var removed = 0;
  var relaxed = 0;

  for (final node in children) {
    final opener = node.openerBid;
    final promisedHere = promised.of(opener);
    final (tidied, cleared) = _dropLooseUpperBounds(promisedHere, node);
    relaxed += cleared;

    if (contradictsPromised(promisedHere, tidied)) {
      removed += 1 + _countBelow(node);
      continue;
    }

    final (below, belowRemoved, belowRelaxed) = _prune(tidied.nextBids, promised.withSide(opener, narrowInto(promisedHere, tidied)));
    removed += belowRemoved;
    relaxed += belowRelaxed;
    kept.add(tidied.copyWith(nextBids: below));
  }

  return (kept, removed, relaxed);
}

(BidNode, int) _dropLooseUpperBounds(InheritedRanges promised, BidNode node) {
  var result = node;
  var cleared = 0;
  for (final field in rangeFields) {
    final ceiling = promised[field]?.upper;
    final raw = node.fields[field];
    final range = raw is Map ? Map<String, dynamic>.from(raw) : null;
    final upper = asInt(range?['upper']);
    if (ceiling == null || upper == null || upper <= ceiling) {
      continue;
    }
    final lower = asInt(range?['lower']);
    cleared++;
    result = result.copyWith(
      patch: {
        field: lower == null ? null : {...range!, 'upper': null},
      },
    );
  }
  return (result, cleared);
}

_Promised _promisedAt(EditableSystem system, NodePath container) {
  var promised = const _Promised({}, {});
  if (container.rootIndex < 0 || container.rootIndex >= system.roots.length) {
    return promised;
  }
  var nodes = system.roots[container.rootIndex].bids;
  for (final index in container.path) {
    if (index < 0 || index >= nodes.length) {
      break;
    }
    final node = nodes[index];
    promised = promised.withSide(node.openerBid, narrowInto(promised.of(node.openerBid), node));
    nodes = node.nextBids;
  }
  return promised;
}

int _countBelow(BidNode node) => node.nextBids.fold(0, (total, child) => total + 1 + _countBelow(child));

/// Polski odmienia przymiotnik i rzeczownik, na trzy sposoby, więc wybierana jest cała fraza, a nie końcówka.
String inflect(int count, String one, String few, String many) {
  if (count == 1) {
    return '1 $one';
  }
  final tens = count % 100;
  final units = count % 10;
  return '$count ${units >= 2 && units <= 4 && (tens < 12 || tens > 14) ? few : many}';
}

String? summariseCleanup(CleanupResult result) {
  final parts = [
    if (result.removed > 0) inflect(result.removed, 'nieosiągalną odzywkę', 'nieosiągalne odzywki', 'nieosiągalnych odzywek'),
    if (result.relaxed > 0) inflect(result.relaxed, 'zbędny górny limit', 'zbędne górne limity', 'zbędnych górnych limitów'),
  ];
  return parts.isEmpty ? null : parts.join(' oraz ');
}
