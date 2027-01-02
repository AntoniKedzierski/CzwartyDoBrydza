import 'dart:math';

import '../../core/models.dart';

/// Odzywka przeciwnika wciśnięta między odzywkę nadrzędną a tę. Dozwolone tylko `Submit` i `Double`.
class InterjectionBid {
  const InterjectionBid({required this.type, this.color = 'NoColor', this.value});

  factory InterjectionBid.fromJson(Json json) =>
      InterjectionBid(type: asStr(json['type']) ?? 'Submit', color: asStr(json['color']) ?? 'NoColor', value: asInt(json['value']));

  final String type;
  final String color;
  final int? value;

  Json toJson() => {'type': type, 'color': color, 'value': value};
}

/// Odzywka w edytowanym drzewie. Wszystko poza listami trzymane jest w `fields` dokładnie tak, jak przyszło z serwera, więc pola,
/// których edytor nie zna, wracają przy zapisie nietknięte.
class BidNode {
  BidNode({required this.fields, required this.interjections, required this.nextBids});

  final Json fields;

  /// Odzywki przeciwnika, po których ta obowiązuje, w kolejności licytacji.
  final List<InterjectionBid> interjections;
  final List<BidNode> nextBids;

  String? get nodeId => asStr(fields['nodeId']);

  /// Surowy typ: brak znaczy zwykłą odzywkę - tak zapisuje je drzewko, gdzie „Submit" jest domyślne.
  String? get type => asStr(fields['type']);
  String? get color => asStr(fields['color']);
  int? get value => asInt(fields['value']);
  String? get condition => asStr(fields['condition']);
  String? get convention => asStr(fields['convention']);
  String? get description => asStr(fields['description']);
  String? get continuationNodeId => asStr(fields['continuationNodeId']);
  bool flag(String name) => fields[name] == true;
  bool get openerBid => flag('openerBid');
  bool get isDisabled => flag('isDisabled');
  bool get goToOpenings => flag('goToOpenings');

  bool get hasInterjection => interjections.isNotEmpty;

  BidNode copyWith({Json? patch, List<InterjectionBid>? interjections, List<BidNode>? nextBids}) =>
      BidNode(fields: patch == null ? fields : {...fields, ...patch}, interjections: interjections ?? this.interjections, nextBids: nextBids ?? this.nextBids);

  Json toJson() => {...fields, 'interjections': interjections.map((bid) => bid.toJson()).toList(), 'nextBids': nextBids.map((node) => node.toJson()).toList()};
}

class Root {
  Root({required this.fields, required this.bids});

  final Json fields;
  final List<BidNode> bids;

  String? get name => asStr(fields['name']);

  Root withBids(List<BidNode> bids) => Root(fields: fields, bids: bids);

  Json toJson() => {...fields, 'bids': bids.map((node) => node.toJson()).toList()};
}

class EditableSystem {
  EditableSystem({required this.systemName, required this.roots, this.extra = const {}});

  final String systemName;
  final List<Root> roots;
  final Json extra;

  EditableSystem withRoots(List<Root> roots) => EditableSystem(systemName: systemName, roots: roots, extra: extra);

  /// Ustalenia spoza drzewa: `responses`, `leads` i `discards`.
  Json get details => Map<String, dynamic>.from(extra['details'] as Map? ?? const {});

  EditableSystem withDetails(Json details) => EditableSystem(systemName: systemName, roots: roots, extra: {...extra, 'details': details});

  Json toJson() => {...extra, 'systemName': systemName, 'roots': roots.map((root) => root.toJson()).toList()};
}

/// Adres odzywki w drzewie: który korzeń, potem indeks dziecka na każdym poziomie. Pusta ścieżka wskazuje sam korzeń.
class NodePath {
  const NodePath(this.rootIndex, this.path);

  final int rootIndex;
  final List<int> path;

  @override
  bool operator ==(Object other) => other is NodePath && other.rootIndex == rootIndex && _sameList(other.path, path);

  @override
  int get hashCode => Object.hash(rootIndex, Object.hashAll(path));

  static bool _sameList(List<int> left, List<int> right) {
    if (left.length != right.length) {
      return false;
    }
    for (var index = 0; index < left.length; index++) {
      if (left[index] != right[index]) {
        return false;
      }
    }
    return true;
  }
}

const defaultRootNames = ['Otwarcia', 'Obrona', 'Konwencje', 'Reguły'];

EditableSystem createEmptySystem([String systemName = 'NewSystem']) => EditableSystem(
  systemName: systemName,
  roots: [
    for (final name in defaultRootNames) Root(fields: {'name': name}, bids: []),
  ],
);

final _random = Random.secure();

/// Identyfikator odzywki - UUID v4.
String newNodeId() {
  final bytes = List<int>.generate(16, (_) => _random.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  final hex = bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
}

BidNode createBidNode(String? color, int? value, bool openerBid) => BidNode(
  fields: {'nodeId': newNodeId(), 'type': 'Submit', 'color': color ?? 'NoColor', 'value': value, 'openerBid': openerBid},
  interjections: const [],
  nextBids: const [],
);

EditableSystem normalizeSystem(Json system) => EditableSystem(
  systemName: asStr(system['systemName']) ?? 'NewSystem',
  extra: {
    for (final entry in system.entries)
      if (entry.key != 'systemName' && entry.key != 'roots') entry.key: entry.value,
  },
  roots: [
    for (final root in asList(system['roots']))
      Root(
        fields: {
          for (final entry in root.entries)
            if (entry.key != 'bids') entry.key: entry.value,
        },
        bids: groupInterjected(asList(root['bids']).map(_normalizeNode).toList()),
      ),
  ],
);

BidNode _normalizeNode(Json node) {
  // Pojedyncze, odziedziczone pole `interjection` na odzywce systemu jest zawsze puste - liczy się lista.
  final fields = <String, dynamic>{
    for (final entry in node.entries)
      if (entry.key != 'interjection' && entry.key != 'interjections' && entry.key != 'nextBids') entry.key: entry.value,
  };
  fields['nodeId'] = asStr(node['nodeId']) ?? newNodeId();

  return BidNode(
    fields: fields,
    interjections: sortInterjections(asList(node['interjections']).map(InterjectionBid.fromJson).toList()),
    nextBids: groupInterjected(asList(node['nextBids']).map(_normalizeNode).toList()),
  );
}

const _colorOrder = {'Clubs': 0, 'Diamonds': 1, 'Hearts': 2, 'Spades': 3, 'NoTrump': 4, 'NoColor': 5};

int colorOrder(String? color) => _colorOrder[color] ?? 5;

/// Kolejność licytacji: wysokość, potem ♣ < ♦ < ♥ < ♠ < NT, kontra po każdej odzywce.
int compareInterjections(InterjectionBid? left, InterjectionBid? right) => _interjectionRank(left).compareTo(_interjectionRank(right));

int _interjectionRank(InterjectionBid? bid) =>
    bid == null ? colorOrder(null) : (bid.type == 'Double' ? 1 << 30 : (bid.value ?? 0) * 10 + colorOrder(bid.color));

List<InterjectionBid> sortInterjections(List<InterjectionBid> interjections) => stableSorted(interjections, compareInterjections);

bool sameInterjection(InterjectionBid left, InterjectionBid right) =>
    left.type == right.type && left.color == right.color && (left.value ?? 0) == (right.value ?? 0);

String formatInterjection(InterjectionBid bid) => bid.type == 'Double' ? 'X' : '${bid.value ?? ''}${colorMark(bid.color)}';

/// Odzywki z wtrąceniem na początek listy - drzewko rysuje nad nimi folder, który jest tylko nagłówkiem nad ich ciągiem.
List<BidNode> groupInterjected(List<BidNode> children) {
  final interjected = children.where((node) => node.hasInterjection).toList();
  if (interjected.isEmpty || interjected.length == children.length) {
    return children;
  }
  return [...interjected, ...children.where((node) => !node.hasInterjection)];
}

/// Głęboka kopia z nowymi identyfikatorami - wklejone poddrzewa nigdy nie dzielą tożsamości ze źródłem.
BidNode cloneNode(BidNode node) =>
    BidNode(fields: {...node.fields, 'nodeId': newNodeId()}, interjections: [...node.interjections], nextBids: node.nextBids.map(cloneNode).toList());

String bidCode(String? type, String? color) {
  if (type == 'Pass') {
    return 'Pass';
  }
  if (type == 'Double') {
    return 'X';
  }
  if (type == 'Redouble') {
    return 'XX';
  }
  return colorMark(color);
}

String colorMark(String? color) => switch (color) {
  'Clubs' => '♣',
  'Diamonds' => '♦',
  'Hearts' => '♥',
  'Spades' => '♠',
  'NoTrump' => 'NT',
  _ => '',
};

/// Etykieta odzywki w formacie, w jakim zapisuje ją serwer w ścieżkach walidacji: `1♣`, `X`, `Pass`.
String formatBid(BidNode node) {
  final label = '${node.value ?? ''}${bidCode(node.type, node.color)}'.trim();
  return label.isEmpty ? '<bid>' : label;
}

int _compareByRank(int? leftValue, String? leftColor, int? rightValue, String? rightColor) {
  final byValue = (leftValue ?? 0).compareTo(rightValue ?? 0);
  return byValue != 0 ? byValue : colorOrder(leftColor).compareTo(colorOrder(rightColor));
}

/// Kolejność komendy „Sortuj": wysokość, potem ♣ < ♦ < ♥ < ♠ < NT - ta sama co `BidNode.CompareTo` na serwerze.
int compareBids(BidNode left, BidNode right) => _compareByRank(left.value, left.color, right.value, right.color);

int compareWithInterjection(BidNode left, BidNode right) {
  final byBid = compareBids(left, right);
  return byBid != 0 ? byBid : compareInterjections(left.interjections.firstOrNull, right.interjections.firstOrNull);
}

int compareByInterjection(BidNode left, BidNode right) {
  final byInterjection = compareInterjections(left.interjections.firstOrNull, right.interjections.firstOrNull);
  return byInterjection != 0 ? byInterjection : compareBids(left, right);
}

/// Stabilne sortowanie - `List.sort` w Dart nie obiecuje stabilności, a kolejność równych odzywek ma zostać jak była.
List<T> stableSorted<T>(List<T> items, int Function(T left, T right) compare) {
  final indexed = [for (var index = 0; index < items.length; index++) (index, items[index])];
  indexed.sort((left, right) {
    final result = compare(left.$2, right.$2);
    return result != 0 ? result : left.$1.compareTo(right.$1);
  });
  return [for (final entry in indexed) entry.$2];
}

const bidTypeLabels = {'Pass': 'Pas', 'Submit': 'Odzywka', 'Double': 'Kontra', 'Redouble': 'Rekontra'};

const bidColorLabels = {'NoColor': '-', 'Clubs': 'Trefle', 'Diamonds': 'Kara', 'Hearts': 'Kiery', 'Spades': 'Piki', 'NoTrump': 'Bez atu'};

/// Czy z jednej odzywki wolno przejść do drugiej: ta sama wartość i ten sam gracz. Sama siebie wskazać nie może.
bool canContinueTo(BidNode source, BidNode candidate) {
  if (source.type == 'Double') {
    return candidate.nodeId != source.nodeId && source.openerBid == candidate.openerBid;
  }
  return candidate.nodeId != source.nodeId && (source.value ?? 0) == (candidate.value ?? 0) && source.openerBid == candidate.openerBid;
}

// --- drzewo ---

/// Indeks folderu wtrąceń: rysowanego przez drzewko, ale niebędącego niczyim dzieckiem.
const interjectionFolder = -1;

NodePath folderPathUnder(NodePath container) => NodePath(container.rootIndex, [...container.path, interjectionFolder]);

bool isFolderPath(NodePath? target) => target != null && target.path.isNotEmpty && target.path.last == interjectionFolder;

List<BidNode> childrenAt(EditableSystem system, NodePath container) => container.path.isEmpty
    ? (container.rootIndex >= 0 && container.rootIndex < system.roots.length ? system.roots[container.rootIndex].bids : const [])
    : (getNode(system, container)?.nextBids ?? const []);

/// Długość początkowego ciągu odzywek z wtrąceniem - dokładnie tyle trzyma folder.
int interjectedCount(List<BidNode> children) {
  var count = 0;
  while (count < children.length && children[count].hasInterjection) {
    count++;
  }
  return count;
}

bool holdsInterjected(NodePath container, NodePath? selection, int count) {
  if (selection == null || selection.rootIndex != container.rootIndex || selection.path.length <= container.path.length) {
    return false;
  }
  for (var index = 0; index < container.path.length; index++) {
    if (container.path[index] != selection.path[index]) {
      return false;
    }
  }
  final next = selection.path[container.path.length];
  return next >= 0 && next < count;
}

BidNode? getNode(EditableSystem system, NodePath? target) {
  if (target == null || target.path.isEmpty || target.rootIndex < 0 || target.rootIndex >= system.roots.length) {
    return null;
  }
  var nodes = system.roots[target.rootIndex].bids;
  BidNode? node;
  for (final index in target.path) {
    if (index < 0 || index >= nodes.length) {
      return null;
    }
    node = nodes[index];
    nodes = node.nextBids;
  }
  return node;
}

/// Odzywki powiedziane przed wskazaną, od korzenia do jej rodzica.
List<BidNode> ancestorNodes(EditableSystem system, NodePath? target) {
  final ancestors = <BidNode>[];
  if (target == null || target.rootIndex < 0 || target.rootIndex >= system.roots.length) {
    return ancestors;
  }
  var nodes = system.roots[target.rootIndex].bids;
  for (final index in target.path.take(target.path.isEmpty ? 0 : target.path.length - 1)) {
    if (index < 0 || index >= nodes.length) {
      return ancestors;
    }
    ancestors.add(nodes[index]);
    nodes = nodes[index].nextBids;
  }
  return ancestors;
}

/// Odzywki od korzenia do `container` włącznie - one decydują, czy wtrącenie jest legalne.
List<BidNode> chainTo(EditableSystem system, NodePath container) {
  final chain = <BidNode>[];
  if (container.rootIndex < 0 || container.rootIndex >= system.roots.length) {
    return chain;
  }
  var nodes = system.roots[container.rootIndex].bids;
  for (final index in container.path) {
    if (index < 0 || index >= nodes.length) {
      break;
    }
    chain.add(nodes[index]);
    nodes = nodes[index].nextBids;
  }
  return chain;
}

List<BidNode> _replaceAt(List<BidNode> nodes, List<int> path, BidNode? Function(BidNode node) updater) {
  final index = path.first;
  if (index < 0 || index >= nodes.length) {
    return nodes;
  }
  final node = nodes[index];
  if (path.length == 1) {
    final updated = updater(node);
    return updated == null ? [...nodes.sublist(0, index), ...nodes.sublist(index + 1)] : [...nodes.sublist(0, index), updated, ...nodes.sublist(index + 1)];
  }
  return [...nodes.sublist(0, index), node.copyWith(nextBids: _replaceAt(node.nextBids, path.sublist(1), updater)), ...nodes.sublist(index + 1)];
}

/// `null` od aktualizatora usuwa odzywkę.
EditableSystem updateNodeAt(EditableSystem system, NodePath target, BidNode? Function(BidNode node) updater) =>
    target.path.isEmpty ? system : _withRootBids(system, target.rootIndex, (bids) => _replaceAt(bids, target.path, updater));

/// `target` wskazuje pojemnik, którego dzieci są przepisywane: pusta ścieżka to lista odzywek korzenia.
EditableSystem updateChildrenAt(EditableSystem system, NodePath target, List<BidNode> Function(List<BidNode> children) updater) => target.path.isEmpty
    ? _withRootBids(system, target.rootIndex, updater)
    : _withRootBids(system, target.rootIndex, (bids) => _replaceAt(bids, target.path, (node) => node.copyWith(nextBids: updater(node.nextBids))));

EditableSystem _withRootBids(EditableSystem system, int rootIndex, List<BidNode> Function(List<BidNode> bids) updater) {
  if (rootIndex < 0 || rootIndex >= system.roots.length) {
    return system;
  }
  final roots = [...system.roots];
  roots[rootIndex] = roots[rootIndex].withBids(updater(roots[rootIndex].bids));
  return system.withRoots(roots);
}

NodePath parentPath(NodePath target) => NodePath(target.rootIndex, target.path.isEmpty ? const [] : target.path.sublist(0, target.path.length - 1));

NodePath childPath(NodePath target, int index) => NodePath(target.rootIndex, [...target.path, index]);

/// Prawda, gdy `candidate` leży ściśle pod `container` w tym samym korzeniu.
bool containsPath(NodePath container, NodePath? candidate) {
  if (candidate == null || container.rootIndex != candidate.rootIndex || container.path.length >= candidate.path.length) {
    return false;
  }
  for (var index = 0; index < container.path.length; index++) {
    if (container.path[index] != candidate.path[index]) {
      return false;
    }
  }
  return true;
}

/// Ścieżka z walidacji (`Otwarcia > 1♣ > 1♥`) z powrotem jako adres w drzewie - cała albo wcale.
NodePath? resolveIssuePath(EditableSystem system, String? issuePath) {
  final segments = (issuePath ?? '').split('>').map((segment) => segment.trim()).where((segment) => segment.isNotEmpty).toList();
  if (segments.length < 2) {
    return null;
  }
  final rootName = segments.first;
  final rootIndex = system.roots.indexWhere((root) => (root.name ?? '').trim() == rootName || (rootName == '<root>' && (root.name ?? '').trim().isEmpty));
  if (rootIndex < 0) {
    return null;
  }
  final path = _matchLabels(system.roots[rootIndex].bids, segments.sublist(1));
  return path == null ? null : NodePath(rootIndex, path);
}

List<int>? _matchLabels(List<BidNode> nodes, List<String> labels) {
  if (labels.isEmpty) {
    return [];
  }
  for (var index = 0; index < nodes.length; index++) {
    if (formatBid(nodes[index]) != labels.first) {
      continue;
    }
    final found = _matchLabels(nodes[index].nextBids, labels.sublist(1));
    if (found != null) {
      return [index, ...found];
    }
  }
  return null;
}

NodePath? findNodeById(EditableSystem system, String? nodeId) {
  if (nodeId == null || nodeId.isEmpty) {
    return null;
  }

  List<int>? search(List<BidNode> nodes, List<int> path) {
    for (var index = 0; index < nodes.length; index++) {
      final candidate = [...path, index];
      if (nodes[index].nodeId == nodeId) {
        return candidate;
      }
      final found = search(nodes[index].nextBids, candidate);
      if (found != null) {
        return found;
      }
    }
    return null;
  }

  for (var rootIndex = 0; rootIndex < system.roots.length; rootIndex++) {
    final path = search(system.roots[rootIndex].bids, []);
    if (path != null) {
      return NodePath(rootIndex, path);
    }
  }
  return null;
}

int countBids(EditableSystem system) {
  int count(List<BidNode> nodes) => nodes.fold(0, (total, node) => total + 1 + count(node.nextBids));
  return system.roots.fold(0, (total, root) => total + count(root.bids));
}
