import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../ui/box.dart';
import '../ui/icons.dart';
import '../ui/theme.dart';

/// Jeden widok shella: zakładka, treść i ewentualna komenda, która na czas tego widoku staje w nagłówku.
class ShellView {
  const ShellView({required this.icon, required this.label, required this.body, this.action});

  final AppIcon icon;
  final String label;
  final Widget body;
  final Widget? action;
}

/// Shell: nagłówek i pasek zakładek, a między nimi widoki, które przesuwa się palcem albo wybiera z paska. Jest jedną trasą
/// nawigatora, więc wszystko, co otwiera się z widoku, przykrywa go w całości.
class Shell extends StatefulWidget {
  const Shell({super.key, required this.views, required this.leading, required this.trailing, this.initial = 0});

  final List<ShellView> views;
  final Widget leading;
  final Widget trailing;
  final int initial;

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  /// Od tej wysokości na dole stoją przyciski systemu, a nie pasek gestów - na nie zakładki nie mogą wejść.
  static const _systemButtons = 48.0;

  late final _pages = PageController(initialPage: widget.initial);
  late int _index = widget.initial;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context).height;
    final inset = MediaQuery.viewPaddingOf(context).bottom;
    final gap = screen * ScreenParts.tabsGap;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.s4, vertical: Space.s2),
              child: Row(
                children: [
                  Expanded(
                    child: Align(alignment: Alignment.centerLeft, child: widget.leading),
                  ),
                  ?widget.views[_index].action,
                  widget.trailing,
                ],
              ),
            ),
            Expanded(
              child: PageView(
                controller: _pages,
                onPageChanged: (index) => setState(() => _index = index),
                children: [for (final view in widget.views) view.body],
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(Space.s1, gap, Space.s1, inset < _systemButtons ? gap : max(gap, inset)),
              child: SizedBox(
                height: screen * ScreenParts.tabs,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final (index, view) in widget.views.indexed)
                      Expanded(
                        child: _Tab(view: view, selected: index == _index, onTap: () => _pages.jumpToPage(index)),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Tab extends StatelessWidget {
  const _Tab({required this.view, required this.selected, required this.onTap});

  final ShellView view;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    label: view.label,
    onTap: onTap,
    excludeSemantics: true,
    child: Box(
      framed: false,
      selected: selected,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(Space.s1),
        // Na niskim ekranie ikonka i słowo maleją razem z paskiem.
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(children: [AppIconView(view.icon), Text(view.label, maxLines: 1)]),
        ),
      ),
    ),
  );
}
