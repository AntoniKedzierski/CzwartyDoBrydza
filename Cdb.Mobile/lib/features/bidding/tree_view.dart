import 'package:material_ui/material_ui.dart';

import '../../ui/box.dart';
import '../../ui/bridge.dart';
import '../../ui/controls.dart';
import '../../ui/icons.dart';
import '../../ui/suits.dart';
import '../../ui/theme.dart';
import 'model.dart';

/// Jeden widoczny wiersz drzewa: korzeń, odzywka albo folder wtrąceń.
class _VisibleRow {
  const _VisibleRow({
    required this.key,
    required this.target,
    required this.depth,
    required this.kind,
    this.node,
    this.label,
    this.count = 0,
    this.leaf = false,
    this.disabled = false,
  });

  final String key;
  final NodePath target;
  final int depth;
  final _RowKind kind;
  final BidNode? node;
  final String? label;
  final int count;
  final bool leaf;

  /// Wyłączona gałąź - wyłączona odzywka wyłącza też wszystko pod sobą.
  final bool disabled;
}

enum _RowKind { root, bid, folder }

const rowHeight = 48.0;

/// Drzewo odzywek systemu. Rysowane jako płaska lista widocznych wierszy, więc system z tysiącami odzywek przewija się płynnie
/// także na telefonie. Folder „Wtrącenia" nie jest odzywką: to nagłówek nad początkowym ciągiem odzywek z wtrąceniem.
class BidTreeView extends StatefulWidget {
  const BidTreeView({super.key, required this.system, required this.selection, required this.revealKey, required this.onSelect, this.onEdit, this.fade});

  final EditableSystem system;
  final NodePath? selection;

  /// Podbijany, żeby przewinąć do zaznaczonej odzywki na żądanie, nawet gdy samo zaznaczenie się nie ruszyło.
  final int revealKey;
  final ValueChanged<NodePath> onSelect;

  /// Otwiera odzywkę do edycji - przytrzymaniem albo ikonką przy zaznaczonym wierszu. Podany tylko tam, gdzie edytor nie stoi
  /// obok drzewa.
  final ValueChanged<NodePath>? onEdit;

  /// Odzywki, których w tym drzewie nie da się wybrać - przygaszone.
  final bool Function(BidNode node)? fade;

  @override
  State<BidTreeView> createState() => _BidTreeViewState();
}

class _BidTreeViewState extends State<BidTreeView> {
  final Set<String> _expanded = {};
  final _scroll = ScrollController();
  List<_VisibleRow> _rows = const [];

  @override
  void initState() {
    super.initState();
    // Korzenie są rozwinięte od początku.
    for (var index = 0; index < widget.system.roots.length; index++) {
      _expanded.add(_rootKey(index));
    }
    _openTowards(widget.selection);
    WidgetsBinding.instance.addPostFrameCallback((_) => _reveal());
  }

  @override
  void didUpdateWidget(BidTreeView oldWidget) {
    super.didUpdateWidget(oldWidget);
    final moved = oldWidget.selection != widget.selection;
    if (moved) {
      _openTowards(widget.selection);
    }
    if (moved || oldWidget.revealKey != widget.revealKey) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _reveal());
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  static String _rootKey(int index) => 'root:$index';

  static String _folderKey(String containerKey) => 'folder:$containerKey';

  /// Gałąź na drodze do zaznaczenia jest otwarta z definicji - i zostaje otwarta, kiedy zaznaczenie z niej wyjdzie w górę.
  void _openTowards(NodePath? selection) {
    if (selection == null || selection.rootIndex < 0 || selection.rootIndex >= widget.system.roots.length) {
      return;
    }
    var containerKey = _rootKey(selection.rootIndex);
    _expanded.add(containerKey);
    var nodes = widget.system.roots[selection.rootIndex].bids;
    for (var depth = 0; depth < selection.path.length; depth++) {
      final index = selection.path[depth];
      final last = depth == selection.path.length - 1;
      if (index == interjectionFolder) {
        break;
      }
      if (index < interjectedCount(nodes)) {
        _expanded.add(_folderKey(containerKey));
      }
      if (index < 0 || index >= nodes.length || last) {
        break;
      }
      final node = nodes[index];
      containerKey = node.nodeId ?? '$containerKey/$index';
      _expanded.add(containerKey);
      nodes = node.nextBids;
    }
  }

  List<_VisibleRow> _flatten() {
    final rows = <_VisibleRow>[];
    // Wzajemnie rekurencyjne: lista dzieci rysuje odzywki, a odzywka - swoją listę dzieci.
    late void Function(BidNode node, NodePath target, String containerKey, int depth, bool disabled) bid;

    void children(List<BidNode> nodes, NodePath container, String containerKey, int depth, bool disabled) {
      final count = interjectedCount(nodes);
      if (count > 0) {
        final folderKey = _folderKey(containerKey);
        rows.add(_VisibleRow(key: folderKey, target: folderPathUnder(container), depth: depth, kind: _RowKind.folder, count: count, disabled: disabled));
        if (_expanded.contains(folderKey)) {
          for (var index = 0; index < count; index++) {
            bid(nodes[index], childPath(container, index), containerKey, depth + 1, disabled);
          }
        }
      }
      for (var index = count; index < nodes.length; index++) {
        bid(nodes[index], childPath(container, index), containerKey, depth, disabled);
      }
    }

    void walk(BidNode node, NodePath target, String key, int depth, bool disabled) {
      final off = disabled || node.isDisabled;
      rows.add(_VisibleRow(key: key, target: target, depth: depth, kind: _RowKind.bid, node: node, leaf: node.nextBids.isEmpty, disabled: off));
      if (node.nextBids.isNotEmpty && _expanded.contains(key)) {
        children(node.nextBids, target, key, depth + 1, off);
      }
    }

    bid = (node, target, containerKey, depth, disabled) => walk(node, target, node.nodeId ?? '$containerKey/${target.path.last}', depth, disabled);

    for (var rootIndex = 0; rootIndex < widget.system.roots.length; rootIndex++) {
      final root = widget.system.roots[rootIndex];
      final key = _rootKey(rootIndex);
      final target = NodePath(rootIndex, const []);
      rows.add(_VisibleRow(key: key, target: target, depth: 0, kind: _RowKind.root, label: root.name ?? '', leaf: root.bids.isEmpty));
      if (_expanded.contains(key)) {
        children(root.bids, target, key, 1, false);
      }
    }
    return rows;
  }

  void _reveal() {
    if (!mounted || !_scroll.hasClients) {
      return;
    }
    final index = _rows.indexWhere((row) => row.target == widget.selection);
    if (index < 0) {
      return;
    }
    final position = _scroll.position;
    final top = index * rowHeight;
    if (top < position.pixels || top + rowHeight > position.pixels + position.viewportDimension) {
      _scroll.jumpTo((top - position.viewportDimension / 3).clamp(0.0, position.maxScrollExtent));
    }
  }

  void _toggle(_VisibleRow row) {
    if (row.leaf && row.kind != _RowKind.folder) {
      return;
    }
    final open = _expanded.contains(row.key);
    // Zwinięcie gałęzi, która trzyma zaznaczenie, przenosi zaznaczenie na samą gałąź.
    final selection = widget.selection;
    if (open && selection != null && _holds(row, selection)) {
      widget.onSelect(row.target);
    }
    setState(() => open ? _expanded.remove(row.key) : _expanded.add(row.key));
  }

  bool _holds(_VisibleRow row, NodePath selection) {
    if (row.kind == _RowKind.folder) {
      final container = parentPath(row.target);
      return holdsInterjected(container, selection, row.count);
    }
    return containsPath(row.target, selection);
  }

  @override
  Widget build(BuildContext context) {
    _rows = _flatten();
    return Scrollbar(
      controller: _scroll,
      child: ListView.builder(
        controller: _scroll,
        itemExtent: rowHeight,
        itemCount: _rows.length,
        padding: const EdgeInsets.only(bottom: Space.s6),
        itemBuilder: (context, index) => _TreeRow(
          row: _rows[index],
          expanded: _expanded.contains(_rows[index].key),
          selected: _rows[index].target == widget.selection,
          faded: _rows[index].node != null && (widget.fade?.call(_rows[index].node!) ?? false),
          onTap: () => widget.onSelect(_rows[index].target),
          onToggle: () => _toggle(_rows[index]),
          onEdit: widget.onEdit == null || _rows[index].kind != _RowKind.bid ? null : () => widget.onEdit!(_rows[index].target),
        ),
      ),
    );
  }
}

class _TreeRow extends StatelessWidget {
  const _TreeRow({
    required this.row,
    required this.expanded,
    required this.selected,
    required this.faded,
    required this.onTap,
    required this.onToggle,
    this.onEdit,
  });

  final _VisibleRow row;
  final bool expanded;
  final bool selected;
  final bool faded;
  final VoidCallback onTap;
  final VoidCallback onToggle;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final toggleable = row.kind == _RowKind.folder || !row.leaf;
    final node = row.node;

    final Widget label = switch (row.kind) {
      _RowKind.root => SuitedText(row.label ?? '', style: AppText.heading),
      _RowKind.folder => Row(spacing: Space.s2, children: [const Text('Wtrącenia'), CountBadge(row.count)]),
      _RowKind.bid => BidLabel(node: node!),
    };

    return Semantics(
      selected: selected,
      button: true,
      child: Box(
        framed: false,
        selected: selected,
        crossed: faded || row.disabled,
        onTap: onTap,
        onDoubleTap: toggleable ? onToggle : null,
        onLongPress: onEdit,
        child: Row(
          children: [
            SizedBox(width: 4.0 + row.depth * 14.0),
            if (toggleable)
              Box(
                framed: false,
                onTap: onToggle,
                child: SizedBox(
                  width: 36,
                  height: rowHeight,
                  child: Center(child: Disclosure(open: expanded)),
                ),
              )
            else
              const SizedBox(width: 36, height: rowHeight),
            Expanded(child: label),
            if (selected && onEdit != null) AppButton(label: 'Edytuj odzywkę', icon: AppIcon.pencil, iconOnly: true, size: ButtonSize.small, onPressed: onEdit),
            const SizedBox(width: Space.s2),
          ],
        ),
      ),
    );
  }
}

/// Wtrącenia przeciwnika rysowane jak odzywki, po przecinku: `1♠, 2♣, 2♦`.
List<InlineSpan> interjectionSpans(List<InterjectionBid> interjections, double fontSize, {int? limit}) {
  final shown = limit == null ? interjections : interjections.take(limit).toList();
  final hidden = interjections.length - shown.length;
  return [
    for (var index = 0; index < shown.length; index++) ...[
      if (index > 0) const TextSpan(text: ', '),
      ...bidSpans(type: shown[index].type, color: shown[index].color, value: shown[index].value, fontSize: fontSize),
    ],
    if (hidden > 0) TextSpan(text: ' +$hidden'),
  ];
}

/// Wiersz odzywki w drzewie: odzywka, wtrącenie, znaczenie, konwencja i znaczki.
class BidLabel extends StatelessWidget {
  const BidLabel({super.key, required this.node});

  final BidNode node;

  @override
  Widget build(BuildContext context) {
    const size = AppText.small;
    final convention = node.convention;

    return Row(
      children: [
        Expanded(
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  style: AppText.strong,
                  children: [
                    ...bidSpans(type: node.type, color: node.color, value: node.value, fontSize: size),
                    const TextSpan(text: ': '),
                  ],
                ),
                if (node.interjections.isNotEmpty)
                  TextSpan(
                    children: [
                      const TextSpan(text: '(po. '),
                      ...interjectionSpans(node.interjections, size),
                      const TextSpan(text: ') '),
                    ],
                  ),
                TextSpan(children: labelSpans(node.condition ?? '', size)),
                if (convention != null && convention.isNotEmpty) TextSpan(children: labelSpans('  ⟨ $convention ⟩', size)),
              ],
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(width: Space.s1),
        BidBadges(node: node),
      ],
    );
  }
}

class BidBadges extends StatelessWidget {
  const BidBadges({super.key, required this.node});

  final BidNode node;

  @override
  Widget build(BuildContext context) {
    Widget badge(AppIcon icon, String title) => Tooltip(
      message: title,
      child: Padding(padding: const EdgeInsets.only(left: 3), child: AppIconView(icon, size: 14)),
    );

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Ten sam znak zwrócony w stronę tego, kto się odzywa.
        RotatedBox(quarterTurns: node.openerBid ? 0 : 2, child: badge(AppIcon.play, node.openerBid ? 'Otwierający' : 'Odpowiadający')),
        if (node.flag('automaticResponse')) badge(AppIcon.bot, 'Odzywka automatyczna'),
        if (node.flag('gameForcing')) badge(AppIcon.arrowRight, 'Forsująca do końcówki'),
        if (node.flag('oneRoundForcing')) badge(AppIcon.repeat, 'Forsująca na jedno kółko'),
        if (node.flag('signOff')) badge(AppIcon.close, 'Odzywka wyprzęgająca'),
        if (node.flag('isPreferred'))
          const Tooltip(
            message: 'Odzywka preferowana',
            child: Padding(
              padding: EdgeInsets.only(left: 3),
              child: Text('!', style: AppText.strong),
            ),
          ),
      ],
    );
  }
}
