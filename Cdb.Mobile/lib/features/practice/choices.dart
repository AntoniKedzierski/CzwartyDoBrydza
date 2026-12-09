import '../bidding/model.dart';

const _openingsRootName = 'Otwarcia';
const _defencesRootName = 'Obrona';

class OpeningChoice {
  const OpeningChoice({required this.nodeId, required this.label, required this.type, required this.color, required this.level, required this.meaning});

  final String nodeId;

  /// Sama odzywka, np. `1♣`. Kilka otwarć może ją dzielić - właśnie dlatego są wymienione osobno.
  final String label;
  final String type;
  final String color;
  final int? level;

  /// Co obiecuje według systemu - to odróżnia trzy różne otwarcia 1♣.
  final String meaning;
}

class DefenceAfter {
  const DefenceAfter({required this.label, required this.type, required this.color, required this.level});

  final String label;
  final String type;
  final String color;
  final int? level;
}

class DefenceChoice extends OpeningChoice {
  const DefenceChoice({
    required super.nodeId,
    required super.label,
    required super.type,
    required super.color,
    required super.level,
    required super.meaning,
    required this.after,
  });

  /// Odzywki przeciwników, po których ta obrona jest robiona - to odróżnia dwa rodzaje kontry.
  final List<DefenceAfter> after;
}

Root? _root(EditableSystem? system, String name) => system?.roots.where((root) => (root.name ?? '').trim() == name).firstOrNull;

String _label(int? value, String? type, String? color) => '${value ?? ''}${bidCode(type, color)}'.trim();

String _meaning(BidNode node) {
  final parts = [node.condition, node.convention == null ? null : '⟨${node.convention}⟩', node.description];
  final first = parts.where((part) => part != null && part.trim().isNotEmpty).firstOrNull;
  return first?.trim() ?? 'bez opisu';
}

/// Każde otwarcie systemu, w kolejności drzewa, każde ze swoim znaczeniem.
List<OpeningChoice> openingChoices(EditableSystem? system) => [
  for (final node in _root(system, _openingsRootName)?.bids ?? const <BidNode>[])
    if (!node.isDisabled && (node.nodeId ?? '').isNotEmpty)
      OpeningChoice(
        nodeId: node.nodeId!,
        label: _label(node.value, node.type, node.color),
        type: node.type ?? 'Submit',
        color: node.color ?? 'NoColor',
        level: node.value,
        meaning: _meaning(node),
      ),
];

/// Każda obrona, którą silnik może zrobić: włączona odzywka korzenia obron, która nazywa odzywki przeciwników, i nie odsyła do
/// otwarć. Tę samą regułę stosuje `TableEngine.FindDefence` na serwerze.
List<DefenceChoice> defenceChoices(EditableSystem? system) => [
  for (final node in _root(system, _defencesRootName)?.bids ?? const <BidNode>[])
    if (!node.isDisabled && !node.goToOpenings && (node.nodeId ?? '').isNotEmpty && node.interjections.isNotEmpty)
      DefenceChoice(
        nodeId: node.nodeId!,
        label: _label(node.value, node.type, node.color),
        type: node.type ?? 'Submit',
        color: node.color ?? 'NoColor',
        level: node.value,
        meaning: _meaning(node),
        after: [
          for (final bid in node.interjections) DefenceAfter(label: _label(bid.value, bid.type, bid.color), type: bid.type, color: bid.color, level: bid.value),
        ],
      ),
];

class ConventionChoice {
  const ConventionChoice({required this.key, required this.label, required this.bids, required this.openings, required this.defence});

  final String key;
  final String label;
  final int bids;
  final List<OpeningChoice> openings;
  final bool defence;
}

final _notLetterOrDigit = RegExp(r'[^\p{L}\p{Nd}]', unicode: true);

/// „Cue-bid", „cue bid" i „cue-bid" to jedna konwencja: wielkość liter, spacje i interpunkcja nie grają roli. `ConventionDealer.Key`
/// na serwerze stosuje tę samą regułę.
String conventionKey(String? name) => (name ?? '').replaceAll(_notLetterOrDigit, '').toLowerCase();

/// Każda konwencja nazwana na osiągalnej odzywce, alfabetycznie, razem z tym, gdzie się pojawia. Wyłączona odzywka wyłącza całą
/// gałąź pod sobą.
List<ConventionChoice> conventionChoices(EditableSystem? system) {
  final spellings = <String, Map<String, int>>{};

  void visit(List<BidNode> nodes) {
    for (final node in nodes) {
      if (node.isDisabled) {
        continue;
      }
      final name = (node.convention ?? '').trim();
      final key = conventionKey(name);
      if (key.isNotEmpty) {
        final counts = spellings.putIfAbsent(key, () => {});
        counts[name] = (counts[name] ?? 0) + 1;
      }
      visit(node.nextBids);
    }
  }

  for (final root in system?.roots ?? const <Root>[]) {
    visit(root.bids);
  }

  final reach = _placesOf(system);

  final choices = [
    for (final entry in spellings.entries)
      () {
        final ranked = entry.value.entries.toList();
        // Najczęstsza pisownia; przy remisie ta, która pojawiła się pierwsza (sortowanie stabilne, jak w przeglądarce).
        final best = stableSorted(ranked, (left, right) => right.value.compareTo(left.value)).first;
        final place = reach[entry.key];
        return ConventionChoice(
          key: entry.key,
          label: best.key,
          bids: ranked.fold(0, (total, item) => total + item.value),
          openings: place?.openings ?? const [],
          defence: place?.defence ?? false,
        );
      }(),
  ];

  choices.sort((left, right) => _polishCompare(left.label, right.label));
  return choices;
}

class _Place {
  final List<OpeningChoice> openings = [];
  bool defence = false;
}

Map<String, _Place> _placesOf(EditableSystem? system) {
  final places = <String, _Place>{};
  final byId = <String, BidNode>{};

  void index(List<BidNode> nodes) {
    for (final node in nodes) {
      if ((node.nodeId ?? '').isNotEmpty) {
        byId[node.nodeId!] = node;
      }
      index(node.nextBids);
    }
  }

  for (final root in system?.roots ?? const <Root>[]) {
    index(root.bids);
  }

  Set<String> reachable(BidNode start) {
    final keys = <String>{};
    final seen = <BidNode>{};
    final stack = [start];
    while (stack.isNotEmpty) {
      final node = stack.removeLast();
      if (seen.contains(node) || node.isDisabled) {
        continue;
      }
      seen.add(node);
      final key = conventionKey(node.convention);
      if (key.isNotEmpty) {
        keys.add(key);
      }
      stack.addAll(node.nextBids);
      final continuation = (node.continuationNodeId ?? '').isEmpty ? null : byId[node.continuationNodeId];
      if (continuation != null) {
        stack.addAll(continuation.nextBids);
      }
    }
    return keys;
  }

  for (final opening in openingChoices(system)) {
    final node = byId[opening.nodeId];
    for (final key in node == null ? const <String>{} : reachable(node)) {
      places.putIfAbsent(key, _Place.new).openings.add(opening);
    }
  }

  for (final node in _root(system, _defencesRootName)?.bids ?? const <BidNode>[]) {
    for (final key in reachable(node)) {
      places.putIfAbsent(key, _Place.new).defence = true;
    }
  }

  return places;
}

enum PlaceKind { single, variants, several, defence, unreachable }

class ConventionPlace {
  const ConventionPlace(this.kind, {this.opening, this.text = '', this.defence = false});

  final PlaceKind kind;
  final OpeningChoice? opening;
  final String text;
  final bool defence;
}

/// Gdzie konwencja się pojawia: po jednym otwarciu, po wariantach jednej odzywki, po różnych odzywkach, tylko w obronie, nigdzie.
ConventionPlace placeOf(ConventionChoice choice) {
  if (choice.openings.isEmpty) {
    return ConventionPlace(choice.defence ? PlaceKind.defence : PlaceKind.unreachable);
  }
  final first = choice.openings.first;
  if (choice.openings.length == 1) {
    return ConventionPlace(PlaceKind.single, opening: first, defence: choice.defence);
  }
  final count = choice.openings.length;
  final sameBid = choice.openings.skip(1).every((opening) => opening.type == first.type && opening.color == first.color && opening.level == first.level);
  return sameBid
      ? ConventionPlace(PlaceKind.variants, opening: first, text: '$count ${plural(count, 'warianty', 'wariantów')}', defence: choice.defence)
      : ConventionPlace(PlaceKind.several, text: '$count ${plural(count, 'otwarcia', 'otwarć')}', defence: choice.defence);
}

/// Polska liczba mnoga dla dwóch i więcej: 2-4 jedna forma, 5-21 druga, 22-24 znowu pierwsza.
String plural(int count, String few, String many) {
  final ones = count % 10;
  final tens = count % 100;
  return ones >= 2 && ones <= 4 && (tens < 12 || tens > 14) ? few : many;
}

String placeText(ConventionPlace place) => switch (place.kind) {
  PlaceKind.single => '${place.opening!.label} · ${place.opening!.meaning}${place.defence ? ' · także w obronie' : ''}',
  PlaceKind.variants => '${place.opening!.label} · ${place.text}${place.defence ? ' i obrona' : ''}',
  PlaceKind.several => '${place.text}${place.defence ? ' i obrona' : ''}',
  PlaceKind.defence => 'w obronie',
  PlaceKind.unreachable => 'nieosiągalna - żadna gałąź systemu do niej nie prowadzi',
};

const _polishOrder = 'aąbcćdeęfghijklłmnńoóprsśtuvwxyzźż';

/// Porównanie po polsku: ą po a, ł po l, ż na końcu - tak jak `localeCompare(..., 'pl')`.
int _polishCompare(String left, String right) {
  final a = left.toLowerCase();
  final b = right.toLowerCase();
  for (var index = 0; index < a.length && index < b.length; index++) {
    final x = a[index];
    final y = b[index];
    if (x == y) {
      continue;
    }
    final px = _polishOrder.indexOf(x);
    final py = _polishOrder.indexOf(y);
    if (px >= 0 && py >= 0) {
      return px.compareTo(py);
    }
    return x.compareTo(y);
  }
  final byLength = a.length.compareTo(b.length);
  return byLength != 0 ? byLength : left.compareTo(right);
}
