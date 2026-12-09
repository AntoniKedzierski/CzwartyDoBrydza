import '../../core/models.dart';
import 'model.dart';
import 'rules.dart';

const _suitLadder = ['Clubs', 'Diamonds', 'Hearts', 'Spades', 'NoTrump'];

/// Stan edytora systemu: drzewo, zaznaczenie, schowek, wynik walidacji, niezapisane zmiany. Każda komenda zwraca nowy stan -
/// ten sam reduktor co w kliencie webowym, przeniesiony 1:1.
class BrowserState {
  const BrowserState({required this.system, this.systemId, this.selection, this.clipboard, this.issues, this.dirty = false});

  final EditableSystem system;

  /// Id zapisanego systemu albo null dla takiego, którego nigdy nie zapisano - od niego zależy, czy zapis tworzy, czy nadpisuje.
  final String? systemId;
  final NodePath? selection;

  /// Zawsze lista: kopiowanie jednej odzywki i całego zestawu dzieci wkleja się tą samą drogą.
  final List<BidNode>? clipboard;
  final List<ValidationIssue>? issues;
  final bool dirty;

  static BrowserState initial() => BrowserState(system: createEmptySystem());

  BrowserState copyWith({
    EditableSystem? system,
    Object? systemId = _keep,
    Object? selection = _keep,
    Object? clipboard = _keep,
    Object? issues = _keep,
    bool? dirty,
  }) => BrowserState(
    system: system ?? this.system,
    systemId: identical(systemId, _keep) ? this.systemId : systemId as String?,
    selection: identical(selection, _keep) ? this.selection : selection as NodePath?,
    clipboard: identical(clipboard, _keep) ? this.clipboard : clipboard as List<BidNode>?,
    issues: identical(issues, _keep) ? this.issues : issues as List<ValidationIssue>?,
    dirty: dirty ?? this.dirty,
  );

  BrowserState loadSystem(EditableSystem system, String? systemId) => BrowserState(system: system, systemId: systemId, clipboard: clipboard);

  BrowserState select(NodePath? target) => copyWith(selection: target);

  BrowserState replaceSystem(EditableSystem system) => copyWith(system: system, dirty: true);

  BrowserState setIssues(List<ValidationIssue>? issues) => copyWith(issues: issues);

  BrowserState markSaved(String systemId) => copyWith(systemId: systemId, dirty: false);

  BrowserState addBid() {
    final target = selection;
    if (target == null) {
      return this;
    }
    // Folder oznacza odzywki z wtrąceniem pojemnika, w którym stoi, więc dodanie pod nim dokłada jeszcze jedną z nich.
    if (isFolderPath(target)) {
      return _addInterjected(parentPath(target));
    }

    final parent = getNode(system, target);
    final siblings = parent == null ? (target.rootIndex < system.roots.length ? system.roots[target.rootIndex].bids : const <BidNode>[]) : parent.nextBids;
    final (color, value) = _bidAfter(siblings.isEmpty ? parent : siblings.last);
    // Dziecko zawsze mówi za drugiego gracza niż rodzic; odzywki na poziomie korzenia należą do otwierającego.
    final child = createBidNode(color, value, parent == null ? true : !parent.openerBid);

    return copyWith(system: updateChildrenAt(system, target, (children) => [...children, child]), selection: childPath(target, siblings.length), dirty: true);
  }

  /// Odzywka obok zaznaczonej, na tym samym poziomie i po tej samej stronie granicy folderu.
  BrowserState addSibling() {
    final target = selection;
    final selected = getNode(system, target);
    if (target == null || selected == null) {
      return this;
    }
    final (color, value) = _bidAfter(selected);
    final sibling = createBidNode(color, value, selected.openerBid);
    return _insertAfter(target, sibling.copyWith(interjections: selected.interjections));
  }

  BrowserState _addInterjected(NodePath container) {
    final parent = getNode(system, container);
    final children = childrenAt(system, container);
    final count = interjectedCount(children);
    final (color, value) = _bidAfter(count > 0 ? children[count - 1] : parent);
    final created = createBidNode(color, value, parent == null ? true : !parent.openerBid);
    final interjection = interjectionOptions(
      chainTo(system, container),
      InterjectedCall.of(created),
    ).where((option) => option.available && option.bid != null).firstOrNull?.bid;
    final node = created.copyWith(interjections: interjection == null ? const [] : [interjection]);

    return copyWith(system: updateChildrenAt(system, container, (current) => _place(current, node)), selection: childPath(container, count), dirty: true);
  }

  BrowserState duplicate() {
    final target = selection;
    final selected = getNode(system, target);
    if (target == null || selected == null) {
      return this;
    }
    return _insertAfter(target, cloneNode(selected));
  }

  BrowserState _insertAfter(NodePath selection, BidNode node) {
    final container = parentPath(selection);
    final index = selection.path.last;
    return copyWith(
      system: updateChildrenAt(system, container, (children) => [...children.sublist(0, index + 1), node, ...children.sublist(index + 1)]),
      selection: childPath(container, index + 1),
      dirty: true,
    );
  }

  BrowserState cut() {
    final node = getNode(system, selection);
    return node == null ? this : copyWith(clipboard: [cloneNode(node)]).deleteBid();
  }

  BrowserState deleteBid() {
    final target = selection;
    // Folder nie jest odzywką i nie da się go usunąć; znika sam, kiedy nic pod rodzicem nie ma wtrącenia.
    if (target == null || target.path.isEmpty || isFolderPath(target)) {
      return this;
    }
    final container = parentPath(target);
    final index = target.path.last;
    final next = updateNodeAt(system, target, (_) => null);
    final remaining = childrenAt(next, container);
    final landed = remaining.isEmpty ? container : childPath(container, index.clamp(0, remaining.length - 1));
    return copyWith(system: next, selection: landed, dirty: true);
  }

  BrowserState moveUp() => _moveBy(-1);

  BrowserState moveDown() => _moveBy(1);

  BrowserState _moveBy(int offset) {
    final target = selection;
    if (target == null || target.path.isEmpty || isFolderPath(target)) {
      return this;
    }
    final container = parentPath(target);
    final index = target.path.last;
    final children = childrenAt(system, container);
    final count = interjectedCount(children);
    // Przynależność do folderu wynika z wtrącenia, więc strzałka przestawia w grupie, ale nigdy przez granicę.
    final (first, last) = index < count ? (0, count - 1) : (count, children.length - 1);
    final moved = index + offset;
    if (moved < first || moved > last) {
      return this;
    }
    final reordered = [...children];
    final node = reordered.removeAt(index);
    reordered.insert(moved, node);
    return copyWith(system: updateChildrenAt(system, container, (_) => reordered), selection: childPath(container, moved), dirty: true);
  }

  /// `patch` może nieść klucz `interjections` z listą [InterjectionBid] - zmienia on położenie odzywki względem folderu.
  BrowserState updateNode(Json patch) {
    final target = selection;
    if (target == null || target.path.isEmpty || isFolderPath(target)) {
      return this;
    }

    final before = getNode(system, target);
    final interjections = patch['interjections'] as List<InterjectionBid>?;
    final fields = {...patch}..remove('interjections');
    final next = updateNodeAt(system, target, (node) => node.copyWith(patch: fields.isEmpty ? null : fields, interjections: interjections));

    if (before == null || interjections == null || before.hasInterjection == interjections.isNotEmpty) {
      return copyWith(system: next, dirty: true);
    }

    // Wtrącenie wnosi odzywkę do folderu; utrata wtrącenia przenosi ją na koniec zwykłych odzywek pod folderem.
    final container = parentPath(target);
    final index = target.path.last;
    final siblings = childrenAt(next, container);
    final moved = siblings[index];
    final rest = [...siblings.sublist(0, index), ...siblings.sublist(index + 1)];
    final at = moved.hasInterjection ? interjectedCount(rest) : rest.length;

    return copyWith(
      system: updateChildrenAt(next, container, (_) => [...rest.sublist(0, at), moved, ...rest.sublist(at)]),
      selection: childPath(container, at),
      dirty: true,
    );
  }

  List<BidNode> _selectedChildren() => selection == null || isFolderPath(selection) ? const [] : childrenAt(system, selection!);

  BrowserState copy() {
    final node = getNode(system, selection);
    return node == null ? this : copyWith(clipboard: [cloneNode(node)]);
  }

  BrowserState copyChildren() {
    final children = _selectedChildren();
    return children.isEmpty ? this : copyWith(clipboard: children.map(cloneNode).toList());
  }

  BrowserState cutChildren() {
    final target = selection;
    if (target == null || isFolderPath(target)) {
      return this;
    }
    final children = childrenAt(system, target);
    if (children.isEmpty) {
      return this;
    }
    return copyWith(clipboard: children.map(cloneNode).toList(), system: updateChildrenAt(system, target, (_) => []), dirty: true);
  }

  BrowserState paste() {
    final target = selection;
    final pasted = clipboard;
    if (target == null || pasted == null) {
      return this;
    }
    // Każda odzywka jest układana, a nie doklejana: ta z wtrąceniem musi trafić do folderu, a nie za niego.
    return copyWith(
      system: updateChildrenAt(system, target, (children) => pasted.fold(children, (current, node) => _place(current, cloneNode(node)))),
      dirty: true,
    );
  }

  /// `byInterjection` zmienia tylko folder: według wtrącenia, na które odzywki odpowiadają, zamiast według samych odzywek.
  BrowserState sort({bool byInterjection = false}) {
    final target = selection ?? const NodePath(0, []);
    final container = isFolderPath(target) ? parentPath(target) : target;
    final folderOrder = byInterjection ? compareByInterjection : compareWithInterjection;

    final next = updateChildrenAt(system, container, (children) {
      final count = interjectedCount(children);
      return [...stableSorted(children.sublist(0, count), folderOrder), ...stableSorted(children.sublist(count), compareBids)];
    });

    return copyWith(system: next, dirty: true);
  }
}

const _keep = Object();

List<BidNode> _place(List<BidNode> children, BidNode node) {
  final at = node.hasInterjection ? interjectedCount(children) : children.length;
  return [...children.sublist(0, at), node, ...children.sublist(at)];
}

/// Następna odzywka po poprzedniej na drabince ♣ → ♦ → ♥ → ♠ → NT, a po NT ♣ o poziom wyżej; wszystko inne zaczyna pustą.
(String?, int?) _bidAfter(BidNode? previous) {
  final index = previous?.type == 'Submit' ? _suitLadder.indexOf(previous?.color ?? 'NoColor') : -1;
  if (index < 0) {
    return (null, null);
  }
  final level = previous?.value ?? 1;
  return index == _suitLadder.length - 1 ? ('Clubs', level + 1) : (_suitLadder[index + 1], level);
}
